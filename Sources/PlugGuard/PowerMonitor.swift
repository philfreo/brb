import Foundation
import IOKit.ps

/// Watches the power source (AC adapter vs battery).
@MainActor
final class PowerMonitor {
    private var source: CFRunLoopSource?
    private var timer: Timer?
    private var handler: ((Bool) -> Void)?
    private var lastOnAC = true

    static func isOnACPower() -> Bool {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let type = IOPSGetProvidingPowerSourceType(snapshot)?.takeUnretainedValue()
        else { return true } // Desktop Macs report nothing: treat as AC.
        return (type as String) == "AC Power"
    }

    /// Calls `handler(isOnAC)` whenever the power source changes.
    func start(_ handler: @escaping (Bool) -> Void) {
        stop()
        self.handler = handler
        lastOnAC = Self.isOnACPower()

        let context = Unmanaged.passUnretained(self).toOpaque()
        if let src = IOPSNotificationCreateRunLoopSource({ ctx in
            guard let ctx else { return }
            let monitor = Unmanaged<PowerMonitor>.fromOpaque(ctx).takeUnretainedValue()
            MainActor.assumeIsolated { monitor.check() }
        }, context)?.takeRetainedValue() {
            source = src
            CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
        }
        // Belt and braces: also poll, in case a notification is missed.
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
    }

    func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        source = nil
        timer?.invalidate()
        timer = nil
        handler = nil
    }

    private func check() {
        let onAC = Self.isOnACPower()
        guard onAC != lastOnAC else { return }
        lastOnAC = onAC
        handler?(onAC)
    }
}
