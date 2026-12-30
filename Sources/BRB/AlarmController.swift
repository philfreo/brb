import AppKit
import LocalAuthentication
import LocalAuthenticationEmbeddedUI

enum AlarmState: Equatable {
    case disarmed
    case armed
    case triggered(reason: String)
}

/// The alarm's state machine: arm -> (trigger) -> disarm with authentication.
@MainActor
final class AlarmController {
    static let shared = AlarmController()

    /// Set only by this class and the tests.
    var state: AlarmState = .disarmed {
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
    private var unlockObserver: NSObjectProtocol?
    private var lidSleepDisabled = false
    /// The lid mode in effect for this arming (may be downgraded at arm time).
    private var activeLidMode: LidMode = .sleep
    private var testTimer: Timer?
    /// The system Touch ID / password dialog is up.
    private var authInProgress = false
    /// Counts system dialogs, to tell the newest from one left over after unlocking.
    private var authCount = 0
    /// Waiting to hear whether the alarm was disarmed (e.g. to finish quitting).
    private var disarmCompletions: [(Bool) -> Void] = []
    /// Shows the system Touch ID / password dialog. Tests replace it.
    var authenticate = Authenticator.authenticate
    private var autoPromptWork: DispatchWorkItem?
    /// The Touch ID prompt embedded in the alarm screen, while it's listening.
    private var biometricContext: LAContext?

    /// Arms the alarm. Returns an error message if it can't be armed.
    /// `interactive` is false when arming on its own (Wi-Fi auto-arm on screen
    /// lock), where no admin password prompt can be shown.
    func arm(interactive: Bool = true) -> String? {
        guard state == .disarmed else { return nil }
        var lidMode = settings.lidMode
        guard settings.triggerOnUnplug || lidMode == .alarm else {
            return "Turn on \"Charger is unplugged\" or set the lid to sound the alarm first."
        }
        if settings.triggerOnUnplug && !PowerMonitor.isOnACPower() {
            return "Plug in the charger before arming."
        }
        if lidMode == .alarm && LidMonitor.isLidClosed() == true {
            return "Open the lid before arming with \"Lid closed: sound the alarm\"."
        }
        if lidMode != .sleep {
            // Keeping the Mac awake with the lid closed needs root (pmset).
            if !interactive && !SleepGuard.isHelperInstalled {
                NSLog("BRB: lid helper not installed, so auto-arm lets the Mac sleep when the lid closes")
                if lidMode == .stayAwake { lidMode = .sleep }
            } else {
                guard SleepGuard.preventLidSleep() else {
                    return lidMode == .alarm
                        ? "BRB couldn't stop the Mac from sleeping when the lid closes, so closing the lid can't sound the alarm. Allow the admin prompt, or pick another lid option."
                        : "BRB couldn't keep the Mac awake with the lid closed. Allow the admin prompt, or pick \"Lid closed: let the Mac sleep\"."
                }
                lidSleepDisabled = true
            }
        }
        activeLidMode = lidMode

        SleepGuard.preventIdleSleep()
        if settings.triggerOnUnplug {
            power.start { [weak self] onAC in
                if !onAC { self?.trigger("The charger was unplugged.") }
            }
        }
        if lidMode == .alarm {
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
        // Start listening for Touch ID on its own, no click needed.
        scheduleAutoPrompt(after: 0.3)
        PhoneAlert.send(title: "Mac alarm triggered", message: reason)
        if settings.capturePhoto {
            camera.capture { url, jpeg in
                PhoneAlert.sendPhoto(jpeg, filename: url.lastPathComponent)
            }
        }
    }

    /// Shows the alarm screen without the siren, volume, photo or phone alert,
    /// to check its layout (launch with BRB_PREVIEW_OVERLAY=1).
    func showPreview() {
        guard state == .disarmed else { return }
        let reason = "Preview: no siren is playing."
        state = .triggered(reason: reason)
        overlay.show(reason: reason) { [weak self] in self?.requestDisarm() }
        scheduleAutoPrompt(after: 0.3)
    }

    /// True when the screen is locked (or the session isn't on the console).
    static var isScreenLocked: Bool {
        guard let info = CGSessionCopyCurrentDictionary() as? [String: Any] else { return true }
        return (info["CGSSessionScreenIsLocked"] as? Bool) ?? false
    }

    /// Armed but not sounding, and the Mac is unlocked: whoever is at it has
    /// already logged in, so the menu can disarm without asking again.
    var canDisarmWithoutAuth: Bool { state == .armed && !Self.isScreenLocked }

    /// Disarms from the menu: right away if `canDisarmWithoutAuth`, otherwise
    /// with Touch ID / password.
    func disarmFromMenu() {
        if canDisarmWithoutAuth {
            disarmNow()
        } else {
            requestDisarm()
        }
    }

    /// Asks for Touch ID / password with the system dialog, then disarms.
    /// Used by the "Use password…" button, the menu and quit-while-armed.
    /// `completion` is always called, exactly once: quitting waits for it.
    func requestDisarm(completion: ((Bool) -> Void)? = nil) {
        guard state != .disarmed else { completion?(true); return }
        if let completion { disarmCompletions.append(completion) }
        // The dialog is already up; its result answers this request too.
        guard !authInProgress else { return }
        autoPromptWork?.cancel()
        stopBiometrics()
        authInProgress = true
        authCount += 1
        let id = authCount
        overlay.lowerForAuthentication()
        NSApp.activate(ignoringOtherApps: true)
        authenticate("disarm the alarm") { [weak self] ok in
            guard let self else { return }
            // An old dialog was cancelled while a newer one is up: keep waiting.
            guard ok || id == self.authCount else { return }
            self.authInProgress = false
            if ok {
                self.disarmNow()
            } else {
                self.overlay.raiseAgain()
                // Cancelled or failed: go back to listening for Touch ID, or ask
                // again shortly without it. The siren keeps going.
                self.scheduleAutoPrompt(after: Self.biometricsUsable ? 0.3 : 3)
                self.finishDisarmRequests(false)
            }
        }
    }

    private func finishDisarmRequests(_ ok: Bool) {
        let completions = disarmCompletions
        disarmCompletions = []
        completions.forEach { $0(ok) }
    }

    /// After `delay`, if the alarm is still sounding and nothing is prompting,
    /// listens for Touch ID in the alarm screen, or shows the system dialog
    /// when Touch ID can't be used.
    private func scheduleAutoPrompt(after delay: TimeInterval) {
        autoPromptWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, case .triggered = self.state,
                      !self.authInProgress, self.biometricContext == nil else { return }
                if !self.startBiometrics() { self.requestDisarm() }
            }
        }
        autoPromptWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private static var biometricsUsable: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
    }

    /// Binds a fresh LAContext to a Touch ID view in the alarm screen and
    /// starts listening. Returns false if Touch ID can't be used right now
    /// (no sensor, lid closed with an external display, locked out).
    private func startBiometrics() -> Bool {
        stopBiometrics()
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            overlay.setTouchIDView(nil)
            return false
        }
        // The view must be bound before evaluating, so the prompt shows inside
        // it instead of as a floating system sheet.
        overlay.setTouchIDView(LAAuthenticationView(context: context, controlSize: .large))
        biometricContext = context
        let id = ObjectIdentifier(context)
        context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "disarm the alarm") { [weak self] ok, error in
            let code = (error as? LAError)?.code
            Task { @MainActor in self?.biometricsFinished(id, ok: ok, code: code) }
        }
        return true
    }

    private func biometricsFinished(_ id: ObjectIdentifier, ok: Bool, code: LAError.Code?) {
        // Ignore contexts we already replaced or invalidated.
        guard let context = biometricContext, ObjectIdentifier(context) == id else { return }
        biometricContext = nil
        guard case .triggered = state else { return }
        if ok {
            disarmNow()
            return
        }
        switch code {
        case .biometryLockout, .biometryNotAvailable, .biometryNotEnrolled, .userFallback:
            // Touch ID is out; use the system dialog (password) instead.
            overlay.setTouchIDView(nil)
            requestDisarm()
        default:
            // Wrong finger, timeout or cancel: listen again. The siren keeps going.
            scheduleAutoPrompt(after: 1.5)
        }
    }

    private func stopBiometrics() {
        guard let context = biometricContext else { return }
        biometricContext = nil
        context.invalidate()
    }

    private func disarmNow() {
        autoPromptWork?.cancel()
        autoPromptWork = nil
        stopBiometrics()
        overlay.setTouchIDView(nil)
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
        if let unlockObserver {
            DistributedNotificationCenter.default().removeObserver(unlockObserver)
            self.unlockObserver = nil
        }
        state = .disarmed
        // Last, because this can end the app.
        finishDisarmRequests(true)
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

    /// The owner unlocked the Mac or switched back to this user account, which
    /// already proves it's them: disarm without asking again.
    func ownerReturned() {
        guard settings.disarmOnUnlock, state != .disarmed else { return }
        NSLog("BRB: disarmed because the Mac was unlocked")
        if authInProgress {
            // A system Touch ID / password dialog may still be up. It can't be
            // dismissed from here, but its result is ignored once disarmed.
            authInProgress = false
        }
        disarmNow()
    }

    private func observeSleepAndWake() {
        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers.append(center.addObserver(
            forName: NSWorkspace.sessionDidBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.ownerReturned() }
        })
        unlockObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.ownerReturned() }
        }
        workspaceObservers.append(center.addObserver(
            forName: NSWorkspace.willSleepNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.state == .armed, self.activeLidMode == .alarm else { return }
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
                    self.stopBiometrics()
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
