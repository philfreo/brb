import AppKit
import XCTest
@testable import BRB

/// Uses stand-in windows that never appear, so no alarm screen is shown.
@MainActor
final class AlarmOverlayTests: XCTestCase {
    private final class FakeWindow: NSWindow {
        var log: (String) -> Void = { _ in }
        override func orderFrontRegardless() { log("front") }
        override func makeKey() { log("key") }
    }

    private let overlay = AlarmOverlay()
    private var events: [String] = []

    override func setUp() async throws {
        _ = NSApplication.shared
        events = []
        overlay.activate = { [unowned self] in events.append("activate") }
    }

    private func window(_ name: String) -> NSWindow {
        let window = FakeWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.log = { [unowned self] in events.append("\(name) \($0)") }
        return window
    }

    /// The system dialog takes the focus with it when it closes, and macOS
    /// pauses the embedded Touch ID until BRB is active with that window key.
    func testTouchIDCanListenAgainAfterTheDialogCloses() {
        let windows = [window("main"), window("second")]
        overlay.raiseAgain(windows)
        XCTAssertEqual(events, ["main front", "second front", "activate", "main key"])
        let alarmLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.screenSaverWindow)))
        XCTAssertEqual(windows.map(\.level), [alarmLevel, alarmLevel])
    }

    /// Cancelling a quit while armed but not sounding: there's no alarm screen.
    func testDoesNotTakeTheFocusWithoutAnAlarmScreen() {
        overlay.raiseAgain()
        XCTAssertEqual(events, [])
    }
}
