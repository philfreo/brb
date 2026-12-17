import Foundation
import IOKit

/// Watches the lid (clamshell) state.
@MainActor
final class LidMonitor {
    private var timer: Timer?
    private var wasClosed = false
    private var onClose: (() -> Void)?

    /// `true` if the lid is closed, `false` if open, `nil` if the Mac has no lid.
    static func isLidClosed() -> Bool? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        guard let value = IORegistryEntryCreateCFProperty(
            service, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0
        )?.takeRetainedValue() else { return nil }
        return value as? Bool
    }

    /// Calls `onClose` when the lid goes from open to closed.
    func start(onClose: @escaping () -> Void) {
        stop()
        self.onClose = onClose
        wasClosed = Self.isLidClosed() ?? false
        timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let closed = Self.isLidClosed() ?? false
                if closed && !self.wasClosed { self.onClose?() }
                self.wasClosed = closed
            }
        }
        RunLoop.main.add(timer!, forMode: .common)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        onClose = nil
    }
}
