import AppKit

/// Arms PlugGuard when the screen locks on a chosen Wi-Fi network, and
/// reminds the owner when they join one.
@MainActor
final class AutoArm {
    static let shared = AutoArm()

    private let settings = Settings.shared
    private let wifi = WiFiWatcher.shared
    private let notifier = Notifier.shared
    private var lockObserver: NSObjectProtocol?
    /// The owner asked to add the current network before Location was allowed;
    /// add it once the name can be read.
    private var addCurrentWhenAllowed = false

    /// Call at launch. Starts watching only if Location was already allowed,
    /// so no permission prompt appears at launch.
    func start() {
        notifier.setUp()
        wifi.onChange = { [weak self] ssid in self?.networkChanged(to: ssid) }
        wifi.onAuthorizationChange = { [weak self] in self?.authorizationChanged() }
        lockObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("com.apple.screenIsLocked"), object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.screenLocked() }
        }
        if wifi.isAuthorized { wifi.start() }
    }

    /// The owner turned on a Wi-Fi feature: ask for Location and notification
    /// permission if needed, then start watching.
    func enable() {
        notifier.requestPermission()
        if wifi.isAuthorized {
            wifi.start()
        } else {
            wifi.requestAuthorization()
        }
    }

    /// Saves the current network, asking for permissions first if needed.
    func addCurrentNetwork() {
        enable()
        if wifi.isAuthorized {
            wifi.refresh()
            if let ssid = wifi.ssid { setAutoArm(true, for: ssid) }
        } else {
            addCurrentWhenAllowed = true
        }
    }

    private func authorizationChanged() {
        guard addCurrentWhenAllowed, wifi.isAuthorized else { return }
        addCurrentWhenAllowed = false
        wifi.refresh()
        if let ssid = wifi.ssid {
            setAutoArm(true, for: ssid)
            notifier.post(id: "network", title: "Auto-arm is on for \(ssid)",
                          body: "Lock your screen to arm PlugGuard.")
        }
    }

    func isAutoArmNetwork(_ ssid: String) -> Bool { settings.autoArmNetworks.contains(ssid) }

    func setAutoArm(_ on: Bool, for ssid: String) {
        var list = settings.autoArmNetworks.filter { $0 != ssid }
        if on { list.append(ssid) }
        settings.autoArmNetworks = list
    }

    private func networkChanged(to ssid: String?) {
        guard let ssid, isAutoArmNetwork(ssid) else { return }
        notifier.post(
            id: "network", title: "Auto-arm is on for \(ssid)",
            body: "Lock your screen to arm PlugGuard."
        )
    }

    private func screenLocked() {
        let alarm = AlarmController.shared
        guard alarm.state == .disarmed else { return }
        wifi.refresh()
        guard let ssid = wifi.ssid, isAutoArmNetwork(ssid) else { return }
        if let error = alarm.arm(interactive: false) {
            notifier.post(id: "autoArm", title: "PlugGuard didn't arm", body: error)
        } else {
            NSLog("PlugGuard: auto-armed on \(ssid)")
        }
    }
}
