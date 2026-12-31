import AppKit
import XCTest
@testable import BRB

@MainActor
final class OwnerNoticesTests: XCTestCase {
    private var notices: OwnerNotices!
    private static var wasModal = false

    override func setUp() async throws {
        _ = NSApplication.shared
        notices = OwnerNotices()
        Self.wasModal = false
        // Common-mode timers still run in a modal session, so this ends one
        // instead of letting the tests hang.
        RunLoop.main.add(Timer(timeInterval: 0.5, repeats: false) { _ in
            MainActor.assumeIsolated {
                guard NSApp.modalWindow != nil else { return }
                Self.wasModal = true
                NSApp.abortModal()
            }
        }, forMode: .common)
    }

    override func tearDown() async throws { clickOK() }

    private func clickOK() { notices.open.forEach { $0.buttons[0].performClick(nil) } }

    /// Arming on screen lock, the Touch ID prompt and disarming all arrive on
    /// the main queue. A modal session would hold them up, and would also
    /// block the alarm screen's buttons.
    func testOpenNoticeBlocksNothing() async throws {
        notices.post(title: "Test", message: "Test")
        try await Task.sleep(nanoseconds: 700_000_000)
        // Getting here with the notice still open shows the main queue runs.
        let window = try XCTUnwrap(notices.open.first?.window)
        XCTAssertTrue(window.isVisible)
        XCTAssertFalse(Self.wasModal)
        // Below the alarm screen, also while that makes room for the password dialog.
        XCTAssertEqual(window.level, .normal)
        clickOK()
        XCTAssertFalse(window.isVisible)
        XCTAssertEqual(notices.open.count, 0)
    }

    func testNoticesWaitUntilDisarmed() {
        notices.isDisarmed = false
        notices.post(title: "Test", message: "Test")
        XCTAssertEqual(notices.open.count, 0)
        XCTAssertEqual(notices.waiting.count, 1)
        notices.isDisarmed = true
        XCTAssertEqual(notices.open.count, 1)
        XCTAssertEqual(notices.waiting.count, 0)
    }
}
