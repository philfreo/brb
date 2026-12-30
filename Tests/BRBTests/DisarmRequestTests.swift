import AppKit
import XCTest
@testable import BRB

/// Quitting while armed waits for an answer from `requestDisarm`. Without one,
/// the app never finishes quitting and holds up a logout.
///
/// The state is set directly instead of calling `arm()`, so nothing here can
/// set off a real alarm.
@MainActor
final class DisarmRequestTests: XCTestCase {
    private var alarm: AlarmController!
    /// Answers each system dialog, in the order they were opened.
    private var dialogs: [@MainActor @Sendable (Bool) -> Void] = []
    private var quitAnswers: [Bool] = []

    override func setUp() async throws {
        _ = NSApplication.shared
        dialogs = []
        quitAnswers = []
        alarm = AlarmController()
        alarm.authenticate = { [unowned self] _, answer in dialogs.append(answer) }
        alarm.state = .armed
    }

    private func quit() {
        alarm.requestDisarm { [unowned self] ok in quitAnswers.append(ok) }
    }

    func testQuitIsAnsweredWhenADialogWasAlreadyOpen() {
        alarm.requestDisarm()
        quit()
        XCTAssertEqual(dialogs.count, 1)
        XCTAssertEqual(quitAnswers, [])
        dialogs[0](true)
        XCTAssertEqual(quitAnswers, [true])
        XCTAssertEqual(alarm.state, .disarmed)
    }

    func testCancelledDialogCancelsTheQuitAndALaterOneWorks() {
        alarm.requestDisarm()
        quit()
        dialogs[0](false)
        XCTAssertEqual(quitAnswers, [false])
        XCTAssertEqual(alarm.state, .armed)
        quit()
        XCTAssertEqual(dialogs.count, 2)
        dialogs.last?(true)
        XCTAssertEqual(quitAnswers, [false, true])
    }

    func testUnlockingAnswersTheQuitOnce() {
        for lateAnswer in [true, false] {
            dialogs = []
            quitAnswers = []
            alarm.state = .armed
            quit()
            alarm.ownerReturned()
            XCTAssertEqual(quitAnswers, [true])
            XCTAssertEqual(alarm.state, .disarmed)
            dialogs[0](lateAnswer)
            XCTAssertEqual(quitAnswers, [true])
        }
    }

    /// Unlocking can't close the system dialog, so it may still be up when BRB
    /// is armed again.
    func testCancellingAnOldDialogDoesNotAnswerANewQuit() {
        alarm.requestDisarm()
        alarm.ownerReturned()
        alarm.state = .armed
        quit()
        XCTAssertEqual(dialogs.count, 2)
        dialogs[0](false)
        XCTAssertEqual(quitAnswers, [])
        // The new dialog is still up, so this must not open a third one.
        alarm.requestDisarm()
        XCTAssertEqual(dialogs.count, 2)
        dialogs[1](true)
        XCTAssertEqual(quitAnswers, [true])
    }

    /// It's a real login, so it counts whichever dialog it was given in.
    func testLoggingInToAnOldDialogDisarms() {
        alarm.requestDisarm()
        alarm.ownerReturned()
        alarm.state = .armed
        quit()
        dialogs[0](true)
        XCTAssertEqual(alarm.state, .disarmed)
        XCTAssertEqual(quitAnswers, [true])
        dialogs[1](false)
        XCTAssertEqual(quitAnswers, [true])
    }

    /// Answering "yes" ends the app, so everything must be cleaned up first.
    func testQuitIsAnsweredAfterDisarming() {
        var stateWhenAnswered: AlarmState?
        alarm.requestDisarm()
        alarm.requestDisarm { [unowned self] _ in stateWhenAnswered = alarm.state }
        dialogs[0](true)
        XCTAssertEqual(stateWhenAnswered, .disarmed)
    }
}
