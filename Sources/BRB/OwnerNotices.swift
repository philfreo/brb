import AppKit

/// Messages that turn up on their own, such as the outcome of a phone alert.
/// They wait until BRB is disarmed, and then open without a modal session,
/// which would hold up arming and block the alarm screen's buttons.
@MainActor
final class OwnerNotices: NSObject {
    static let shared = OwnerNotices()

    private(set) var waiting: [(title: String, message: String)] = []
    private(set) var open: [NSAlert] = []

    var isDisarmed = true {
        didSet { showWaiting() }
    }

    func post(title: String, message: String) {
        waiting.append((title, message))
        showWaiting()
    }

    private func showWaiting() {
        guard isDisarmed else { return }
        for notice in waiting {
            let alert = NSAlert()
            alert.messageText = notice.title
            alert.informativeText = notice.message
            let button = alert.addButton(withTitle: "OK")
            button.target = self
            button.action = #selector(close(_:))
            alert.layout()
            alert.window.hidesOnDeactivate = false
            alert.window.center()
            open.append(alert)
            NSApp.activate(ignoringOtherApps: true)
            // Shows it even if macOS doesn't let BRB become active.
            alert.window.orderFrontRegardless()
            alert.window.makeKey()
        }
        waiting.removeAll()
    }

    @objc private func close(_ button: NSButton) {
        button.window?.orderOut(nil)
        open.removeAll { $0.window === button.window }
    }
}
