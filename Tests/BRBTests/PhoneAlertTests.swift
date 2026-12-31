import AppKit
import XCTest
@testable import BRB

@MainActor
final class PhoneAlertTests: XCTestCase {
    /// Sets the saved address in memory only, as ScreenshotRenderer does.
    private func save(_ address: String) {
        UserDefaults.standard.setVolatileDomain(["phoneAlertURL": address], forName: UserDefaults.argumentDomain)
        addTeardownBlock { UserDefaults.standard.setVolatileDomain([:], forName: UserDefaults.argumentDomain) }
    }

    private func serve(_ replies: [String: StubServer.Reply]) throws -> StubServer {
        let server = try StubServer(replies)
        addTeardownBlock { server.stop() }
        return server
    }

    private func send(to address: String, timeout: TimeInterval = 10) async -> PhoneAlert.Failure? {
        save(address)
        return await withCheckedContinuation { done in
            PhoneAlert.send(title: "Test", message: "Test", timeout: timeout) { done.resume(returning: $0) }
        }
    }

    private func sendPhoto(to address: String) async -> PhoneAlert.Failure? {
        save(address)
        return await withCheckedContinuation { done in
            PhoneAlert.sendPhoto(Data([1, 2, 3]), filename: "photo.jpg") { done.resume(returning: $0) }
        }
    }

    // MARK: The address

    private func parsed(_ text: String) -> String? {
        try? PhoneAlert.address(from: text).get().absoluteString
    }

    func testAcceptsFullAddressesUnchanged() {
        for address in [
            "https://ntfy.sh/my-topic", "https://ntfy.example.com:8443/my-topic", "https://ntfy.sh/my-topic?auth=abc",
            "https://user:pass@ntfy.example.com/my-topic",
            // macOS allows plain http to these.
            "http://127.0.0.1:8080/my-topic", "http://192.168.1.5/my-topic", "http://nas.local:8080/my-topic",
            "http://nas/my-topic", "http://[fd00::1]:8080/my-topic",
        ] {
            XCTAssertEqual(parsed(address), address)
        }
    }

    func testAddsMissingScheme() {
        XCTAssertEqual(parsed("ntfy.sh/my-topic"), "https://ntfy.sh/my-topic")
        XCTAssertEqual(parsed(" ntfy.example.com:8443/my-topic\n"), "https://ntfy.example.com:8443/my-topic")
    }

    func testAcceptsSchemeInAnyCase() {
        XCTAssertNotNil(parsed("Https://ntfy.sh/my-topic"))
    }

    /// macOS blocks plain http to public names, so https is the only way it can work.
    func testUpgradesHTTPToHTTPSForPublicNames() {
        XCTAssertEqual(parsed("http://ntfy.sh/my-topic"), "https://ntfy.sh/my-topic")
        XCTAssertNil(parsed("http://ntfy.example.com:8080/my-topic"))
    }

    func testRefusesAddressesThatCannotWork() {
        for address in [
            "", "my-topic", "https://ntfy.sh", "https://ntfy.sh/", "ntfy.sh", "https:///my-topic",
            "https:/ntfy.sh/my-topic", "https//ntfy.sh/my-topic", "ntfy://ntfy.sh/my-topic", "ftp://ntfy.sh/my-topic",
            "https://ntfy.sh/my topic", "https://https://ntfy.sh/my-topic", "http://https://ntfy.sh/my-topic",
            "https://HTTPS://ntfy.sh/my-topic", "https://http://ntfy.sh/my-topic",
            "https://ntfy.sh/my-topic?title=My\tMac", "https://ntfy.sh/my-topic?title=My\nMac", "https://nt fy.sh/my-topic",
            "https://ntfy.sh:84301/my-topic", "https://ntfy.sh:0/my-topic", "https://ntfy.sh:99999999999999999999/my-topic",
            // No scheme on a local server: it could be http or https.
            "nas.local:8080/my-topic", "192.168.1.5/my-topic", "localhost:8080/my-topic",
        ] {
            XCTAssertNil(parsed(address), address)
        }
    }

    func testEncodesTheQueryOnce() {
        for (typed, encoded) in [
            ("My Mac", "My%20Mac"), ("My Café", "My%20Caf%C3%A9"), ("100% sure", "100%25%20sure"),
            ("My%20Mac%21", "My%20Mac%21"),
        ] {
            XCTAssertEqual(parsed("https://ntfy.sh/my-topic?title=" + typed), "https://ntfy.sh/my-topic?title=" + encoded)
        }
    }

    /// Apple says ATS stopped allowing IP addresses in macOS 14, but macOS 13
    /// allows them and macOS 27 allows private ones, so warn instead of refusing.
    func testWarnsThatHTTPToAnIPAddressMayBeBlocked() {
        for address in ["http://203.0.113.5/t", "HTTP://203.0.113.5/t", "http://192.168.1.5:8080/t", "http://[2001:db8::1]/t"] {
            save(address)
            XCTAssertTrue(PhoneAlert.isConfigured, address)
            XCTAssertNotNil(PhoneAlert.warning, address)
        }
        for address in ["", "https://203.0.113.5/t", "http://nas.local/t", "http://nas/t", "https://ntfy.sh/t"] {
            save(address)
            XCTAssertNil(PhoneAlert.warning, address)
        }
    }

    func testSavingKeepsTheOldAddressUnlessTheNewOneIsValid() {
        let key = "phoneAlertURL"
        let before = UserDefaults.standard.object(forKey: key)
        addTeardownBlock { UserDefaults.standard.set(before, forKey: key) }
        XCTAssertNil(PhoneAlert.save("ntfy.sh/my-topic", allowEmpty: false))
        XCTAssertEqual(Settings.shared.phoneAlertURL, "https://ntfy.sh/my-topic")
        XCTAssertNotNil(PhoneAlert.save("my-topic", allowEmpty: true))
        // "Send test" with an empty field has nothing to test.
        XCTAssertNotNil(PhoneAlert.save(" ", allowEmpty: false))
        XCTAssertEqual(Settings.shared.phoneAlertURL, "https://ntfy.sh/my-topic")
        XCTAssertNil(PhoneAlert.save(" ", allowEmpty: true))
        XCTAssertEqual(Settings.shared.phoneAlertURL, "")
    }

    func testAddressSavedWithoutSchemeByAnEarlierVersionWorks() {
        save("ntfy.sh/my-topic")
        XCTAssertTrue(PhoneAlert.isConfigured)
    }

    // MARK: The response

    func testSuccess() async throws {
        let server = try serve(["/topic": .status(200)])
        let alert = await send(to: server.url("/topic"))
        let photo = await sendPhoto(to: server.url("/topic"))
        XCTAssertNil(alert)
        XCTAssertNil(photo)
        XCTAssertEqual(server.requests, ["POST /topic", "PUT /topic"])
    }

    func testAlertRejectedByServerFails() async throws {
        let server = try serve(["/topic": .status(429)])
        let failure = await send(to: server.url("/topic"))
        XCTAssertEqual(failure?.message.contains("429"), true)
    }

    func testPhotoRejectedByServerFails() async throws {
        let server = try serve(["/topic": .status(413)])
        let failure = await sendPhoto(to: server.url("/topic"))
        XCTAssertEqual(failure?.message.contains("413"), true)
    }

    /// A 302 (to a login page, say) turns the POST into a GET, which answers
    /// 200 without delivering anything.
    func testRedirectThatDropsTheAlertFails() async throws {
        let server = try serve(["/topic": .status(302, location: "/login"), "/login": .status(200)])
        let failure = await send(to: server.url("/topic"))
        XCTAssertNotNil(failure)
        XCTAssertEqual(server.requests, ["POST /topic"])
    }

    func testRedirectThatKeepsTheAlertWorks() async throws {
        let server = try serve(["/topic": .status(308, location: "/moved"), "/moved": .status(200)])
        let failure = await send(to: server.url("/topic"))
        XCTAssertNil(failure)
        XCTAssertEqual(server.requests, ["POST /topic", "POST /moved"])
    }

    func testServerThatNeverAnswersFails() async throws {
        let server = try serve(["/topic": .hang])
        let start = Date()
        let failure = await send(to: server.url("/topic"), timeout: 1)
        XCTAssertNotNil(failure)
        XCTAssertLessThan(Date().timeIntervalSince(start), 10)
    }

    /// The topic works like a password, and failures are logged and shown.
    func testFailureDoesNotContainTheTopic() async throws {
        let server = try serve([:])
        server.stop()
        let failure = await send(to: server.url("/secret-topic"))
        XCTAssertEqual(failure?.message.contains("secret-topic"), false)
    }

    // MARK: The alarm

    private var timesShown = 0

    /// An overlay that starts alarms for real, but on no screens, and keeps
    /// its notices waiting instead of showing them.
    private func hiddenOverlay() -> AlarmOverlay {
        _ = NSApplication.shared
        let overlay = AlarmOverlay()
        overlay.screens = { [weak self] in
            self?.timesShown += 1
            return []
        }
        overlay.notices = OwnerNotices()
        overlay.notices.isDisarmed = false
        return overlay
    }

    private func wait(_ seconds: TimeInterval = 5, until done: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(seconds)
        while !done() && Date() < deadline { try await Task.sleep(nanoseconds: 10_000_000) }
    }

    func testAlarmScreenSaysAlertedOnceTheServerAccepts() async throws {
        let server = try serve(["/topic": .status(200, delay: 0.3)])
        save(server.url("/topic"))
        let overlay = hiddenOverlay()
        overlay.beginAlarm(reason: "Test") {}
        XCTAssertEqual(timesShown, 1)
        XCTAssertFalse(overlay.model.ownerAlerted)
        try await wait { overlay.model.ownerAlerted }
        XCTAssertTrue(overlay.model.ownerAlerted)
        XCTAssertEqual(overlay.notices.waiting.count, 0)
    }

    func testOwnerIsToldAfterwardsThatTheAlertFailed() async throws {
        let server = try serve(["/topic": .status(500)])
        save(server.url("/topic"))
        let overlay = hiddenOverlay()
        // Two readings, in case the minute changes in between.
        let before = Date().formatted(date: .abbreviated, time: .shortened)
        overlay.beginAlarm(reason: "Test") {}
        let after = Date().formatted(date: .abbreviated, time: .shortened)
        try await wait(2) { !overlay.notices.waiting.isEmpty }
        XCTAssertFalse(overlay.model.ownerAlerted)
        let message = try XCTUnwrap(overlay.notices.waiting.first?.message)
        XCTAssertTrue(message.contains("500"))
        XCTAssertTrue(message.contains(before) || message.contains(after), message)
    }

    func testNothingIsReportedWithoutPhoneAlerts() async throws {
        save("")
        let overlay = hiddenOverlay()
        overlay.beginAlarm(reason: "Test") {}
        try await wait(0.3) { !overlay.notices.waiting.isEmpty }
        XCTAssertFalse(overlay.model.ownerAlerted)
        XCTAssertEqual(overlay.notices.waiting.count, 0)
    }

    func testLateReplyDoesNotAffectTheNextAlarm() async throws {
        let server = try serve(["/first": .status(200, delay: 0.3), "/second": .hang])
        let overlay = hiddenOverlay()
        save(server.url("/first"))
        overlay.beginAlarm(reason: "First") {}
        let first = overlay.model
        save(server.url("/second"))
        overlay.beginAlarm(reason: "Second") {}
        try await wait { first.ownerAlerted }
        XCTAssertTrue(first.ownerAlerted)
        XCTAssertFalse(overlay.model.ownerAlerted)
    }

    func testLateFailureNamesTheAlarmItBelongsTo() async throws {
        let server = try serve(["/first": .status(500, delay: 0.3), "/second": .hang])
        let overlay = hiddenOverlay()
        save(server.url("/first"))
        overlay.beginAlarm(reason: "First") {}
        save(server.url("/second"))
        overlay.beginAlarm(reason: "Second") {}
        try await wait(2) { !overlay.notices.waiting.isEmpty }
        XCTAssertEqual(overlay.notices.waiting.count, 1)
        XCTAssertEqual(overlay.notices.waiting.first?.message.contains("First"), true)
    }
}
