import AppKit

enum AlarmState: Equatable {
    case disarmed
    case armed
    case triggered(reason: String)
}

/// The alarm's state machine: arm -> (trigger) -> disarm with authentication.
@MainActor
final class AlarmController {
    static let shared = AlarmController()

    private(set) var state: AlarmState = .disarmed {
        didSet { onStateChange?(state) }
    }
    var onStateChange: ((AlarmState) -> Void)?

    private let settings = Settings.shared
    private let power = PowerMonitor()
    private let lid = LidMonitor()
    private let siren = SirenPlayer()
    private let volume = VolumeEnforcer()
    private let overlay = AlarmOverlay()
    private let camera = PhotoCapture()
    private var workspaceObservers: [NSObjectProtocol] = []
    private var lidSleepDisabled = false
    private var testTimer: Timer?
    private var authInProgress = false
    private var autoPromptWork: DispatchWorkItem?

    /// Arms the alarm. Returns an error message if it can't be armed.
    func arm() -> String? {
        guard state == .disarmed else { return nil }
        guard settings.triggerOnUnplug || settings.triggerOnLidClose else {
            return "Turn on at least one trigger (charger unplugged or lid closed) first."
        }
        if settings.triggerOnUnplug && !PowerMonitor.isOnACPower() {
            return "Plug in the charger before arming."
        }
        if settings.triggerOnLidClose {
            if LidMonitor.isLidClosed() == true {
                return "Open the lid before arming the lid-closed trigger."
            }
            guard SleepGuard.preventLidSleep() else {
                return "PlugGuard couldn't stop the Mac from sleeping when the lid closes, so the lid trigger can't sound the alarm. Allow the admin prompt, or turn off \"Lid closed\"."
            }
            lidSleepDisabled = true
        }

        SleepGuard.preventIdleSleep()
        if settings.triggerOnUnplug {
            power.start { [weak self] onAC in
                if !onAC { self?.trigger("The charger was unplugged.") }
            }
        }
        if settings.triggerOnLidClose {
            lid.start { [weak self] in self?.trigger("The lid was closed.") }
        }
        observeSleepAndWake()
        state = .armed
        return nil
    }

    func trigger(_ reason: String) {
        guard state == .armed else { return }
        state = .triggered(reason: reason)
        stopTest()
        if settings.maxVolume {
            volume.start(forceBuiltInSpeakers: settings.useBuiltInSpeakers)
        }
        siren.start()
        overlay.show(reason: reason) { [weak self] in self?.requestDisarm() }
        // Bring up Touch ID / password on its own, no click needed.
        scheduleAutoPrompt(after: 0.6)
        PhoneAlert.send(title: "Mac alarm triggered", message: reason)
        if settings.capturePhoto {
            camera.capture { url, jpeg in
                PhoneAlert.sendPhoto(jpeg, filename: url.lastPathComponent)
            }
        }
    }

    /// Asks for Touch ID / password, then disarms.
    func requestDisarm(completion: ((Bool) -> Void)? = nil) {
        guard state != .disarmed else { completion?(true); return }
        // A prompt is already up; ignore duplicate taps.
        guard !authInProgress else { return }
        authInProgress = true
        overlay.lowerForAuthentication()
        NSApp.activate(ignoringOtherApps: true)
        Authenticator.authenticate(reason: "disarm the alarm") { [weak self] ok in
            guard let self else { return }
            self.authInProgress = false
            if ok {
                self.disarmNow()
            } else {
                self.overlay.raiseAgain()
                // Cancelled or failed: ask again shortly. The siren keeps going.
                self.scheduleAutoPrompt(after: 3)
            }
            completion?(ok)
        }
    }

    /// Shows the Touch ID / password prompt after `delay`, if the alarm is
    /// still sounding and no prompt is already up.
    private func scheduleAutoPrompt(after delay: TimeInterval) {
        autoPromptWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, case .triggered = self.state, !self.authInProgress else { return }
                self.requestDisarm()
            }
        }
        autoPromptWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func disarmNow() {
        autoPromptWork?.cancel()
        autoPromptWork = nil
        power.stop()
        lid.stop()
        siren.stop()
        volume.stop()
        overlay.hide()
        SleepGuard.allowIdleSleep()
        if lidSleepDisabled {
            SleepGuard.restoreLidSleep()
            lidSleepDisabled = false
        }
        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers.forEach { center.removeObserver($0) }
        workspaceObservers.removeAll()
        state = .disarmed
    }

    /// Plays the siren briefly at the current volume, without arming.
    func testSiren(seconds: TimeInterval = 2) {
        guard state == .disarmed, testTimer == nil else { return }
        siren.start()
        testTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.stopTest() }
        }
    }

    private func stopTest() {
        guard testTimer != nil else { return }
        testTimer?.invalidate()
        testTimer = nil
        if state == .disarmed || state == .armed { siren.stop() }
    }

    private func observeSleepAndWake() {
        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers.append(center.addObserver(
            forName: NSWorkspace.willSleepNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.state == .armed, self.settings.triggerOnLidClose else { return }
                self.trigger("The Mac was put to sleep.")
            }
        })
        workspaceObservers.append(center.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                switch self.state {
                case .armed:
                    // The charger may have been pulled while asleep.
                    if self.settings.triggerOnUnplug && !PowerMonitor.isOnACPower() {
                        self.trigger("The charger was unplugged while the Mac was asleep.")
                    }
                case .triggered(let reason):
                    self.siren.restartIfNeeded()
                    if !self.overlay.isVisible {
                        self.overlay.show(reason: reason) { [weak self] in self?.requestDisarm() }
                    }
                    self.scheduleAutoPrompt(after: 1)
                case .disarmed:
                    break
                }
            }
        })
    }
}
