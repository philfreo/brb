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

    override func setUp() async throws {
        _ = NSApplication.shared
        dialogs = []
        terminations = 0
        alarm.authenticate = { [unowned self] _, answer in dialogs.append(answer) }
        alarm.state = .armed
        delegate = AppDelegate()
        delegate.terminate = { [unowned self] in terminations += 1 }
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
        delegate.quit()
        XCTAssertEqual(terminations, 1)
    }

    func testQuitsRightAwayWhenDisarmed() {
        alarm.state = .disarmed
        XCTAssertEqual(delegate.applicationShouldTerminate(NSApp), .terminateNow)
        XCTAssertEqual(dialogs.count, 0)
    }
}
