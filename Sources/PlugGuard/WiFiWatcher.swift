import CoreLocation
import CoreWLAN
import Foundation

/// Tracks the current Wi-Fi network name (SSID).
///
/// macOS only reveals the SSID to apps with Location permission, so nothing
/// here asks for it until the owner turns on a Wi-Fi feature from the menu.
/// PlugGuard never reads or stores an actual location.
@MainActor
final class WiFiWatcher: NSObject, CWEventDelegate, CLLocationManagerDelegate {
    static let shared = WiFiWatcher()

    private let client = CWWiFiClient.shared()
    private let location = CLLocationManager()
    private var pollTimer: Timer?
    private var started = false

    /// The current network name, or nil if not on Wi-Fi or not allowed to see it.
    private(set) var ssid: String?
    /// Called on the main actor whenever the network name changes.
    var onChange: ((String?) -> Void)?
    /// Called when Location permission changes.
    var onAuthorizationChange: (() -> Void)?

    override init() {
        super.init()
        location.delegate = self
    }

    var authorization: CLAuthorizationStatus { location.authorizationStatus }
    var isAuthorized: Bool {
        authorization == .authorizedAlways || authorization == .authorized
    }

    /// Asks for Location permission (shows the system prompt the first time).
    func requestAuthorization() {
        location.requestWhenInUseAuthorization()
    }

    /// Starts watching for network changes. Safe to call more than once.
    func start() {
        guard !started else { refresh(); return }
        started = true
        client.delegate = self
        do {
            try client.startMonitoringEvent(with: .ssidDidChange)
            try client.startMonitoringEvent(with: .linkDidChange)
        } catch {
            NSLog("PlugGuard: couldn't watch Wi-Fi changes: \(error)")
        }
        // Belt and braces: the change events aren't always delivered.
        pollTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        refresh()
    }

    /// Re-reads the network name and reports it if it changed.
    func refresh() {
        let current = client.interface()?.ssid()
        guard current != ssid else { return }
        ssid = current
        onChange?(current)
    }

    // MARK: CWEventDelegate

    nonisolated func ssidDidChangeForWiFiInterface(withName interfaceName: String) {
        Task { @MainActor in self.refresh() }
    }

    nonisolated func linkDidChangeForWiFiInterface(withName interfaceName: String) {
        Task { @MainActor in self.refresh() }
    }

    // MARK: CLLocationManagerDelegate

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            if self.isAuthorized { self.start() }
            self.onAuthorizationChange?()
        }
    }
}
