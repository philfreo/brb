import AppKit
import XCTest
@testable import BRB

/// Uses the shared alarm, because the app delegate does. Its state is set
/// directly, so nothing here can set off a real alarm.
@MainActor
final class QuitTests: XCTestCase {
    private let alarm = AlarmController.shared
    private var delegate: AppDelegate!
    private var dialogs: [@MainActor @Sendable (Bool) -> Void] = []
    private var terminations = 0
    private var replies: [Bool] = []

    override func setUp() async throws {
        _ = NSApplication.shared
        dialogs = []
        terminations = 0
        replies = []
        alarm.authenticate = { [unowned self] _, answer in dialogs.append(answer) }
        alarm.state = .armed
        delegate = AppDelegate()
        delegate.terminate = { [unowned self] in terminations += 1 }
        delegate.replyToQuit = { [unowned self] ok in replies.append(ok) }
    }

    override func tearDown() async throws {
        dialogs.last?(false)
        alarm.state = .disarmed
        alarm.authenticate = Authenticator.authenticate
    }

    /// AppKit quits at once, without asking again, if `terminate` is called
    /// while it waits for the password.
    func testQuittingAgainDoesNotSkipThePassword() {
        delegate.quit()
        XCTAssertEqual(terminations, 1)
        XCTAssertEqual(delegate.applicationShouldTerminate(NSApp), .terminateLater)
        delegate.quit()
        XCTAssertEqual(terminations, 1)
    }

    func testQuittingWorksAgainAfterCancelling() {
        XCTAssertEqual(delegate.applicationShouldTerminate(NSApp), .terminateLater)
        dialogs[0](false)
        XCTAssertEqual(replies, [false])
        delegate.quit()
        XCTAssertEqual(terminations, 1)
    }

    func testQuitsAfterThePassword() {
        XCTAssertEqual(delegate.applicationShouldTerminate(NSApp), .terminateLater)
        XCTAssertEqual(replies, [])
        dialogs[0](true)
        XCTAssertEqual(replies, [true])
        XCTAssertEqual(alarm.state, .disarmed)
    }

    func testMenuUsesTheGuardedQuit() {
        let menu = NSMenu()
        delegate.menuNeedsUpdate(menu)
        XCTAssertEqual(menu.items.last?.action, #selector(AppDelegate.quit))
        XCTAssertTrue(menu.items.last?.target === delegate)
    }

    func testQuitsRightAwayWhenDisarmed() {
        alarm.state = .disarmed
        XCTAssertEqual(delegate.applicationShouldTerminate(NSApp), .terminateNow)
        XCTAssertEqual(dialogs.count, 0)
    }
}
