import XCTest
@testable import BRB

@MainActor
final class PhoneAlertTests: XCTestCase {
    /// Sets the saved address in memory only, as ScreenshotRenderer does.
    private func save(_ address: String) {
        UserDefaults.standard.setVolatileDomain(["phoneAlertURL": address], forName: UserDefaults.argumentDomain)
        addTeardownBlock { UserDefaults.standard.removeVolatileDomain(forName: UserDefaults.argumentDomain) }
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
            "https://ntfy.sh/my topic",
            // No scheme on a local server: it could be http or https.
            "nas.local:8080/my-topic", "192.168.1.5/my-topic", "localhost:8080/my-topic",
        ] {
            XCTAssertNil(parsed(address), address)
        }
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
        let failure = await send(to: server.url("/topic"), timeout: 1)
        XCTAssertNotNil(failure)
    }

    /// The topic works like a password, and failures are logged and shown.
    func testFailureDoesNotContainTheTopic() async throws {
        let server = try serve([:])
        server.stop()
        let failure = await send(to: server.url("/secret-topic"))
        XCTAssertEqual(failure?.message.contains("secret-topic"), false)
    }

    // MARK: The alarm screen

    private func alarmScreenSaysAlerted(_ reply: StubServer.Reply) async throws -> Bool {
        let server = try serve(["/topic": reply])
        save(server.url("/topic"))
        let model = AlarmOverlayModel()
        XCTAssertFalse(model.ownerAlerted)
        await withCheckedContinuation { done in model.alertOwner(reason: "Test") { done.resume() } }
        return model.ownerAlerted
    }

    func testAlarmScreenSaysAlertedOnlyAfterSuccess() async throws {
        let accepted = try await alarmScreenSaysAlerted(.status(200))
        let rejected = try await alarmScreenSaysAlerted(.status(500))
        XCTAssertTrue(accepted)
        XCTAssertFalse(rejected)
    }

    func testLateReplyDoesNotAffectTheNextAlarm() async throws {
        let server = try serve(["/topic": .status(200, delay: 0.5)])
        save(server.url("/topic"))
        let overlay = AlarmOverlay()
        overlay.beginAlarm()
        await withCheckedContinuation { done in
            overlay.model.alertOwner(reason: "First alarm") { done.resume() }
            overlay.beginAlarm()
        }
        XCTAssertFalse(overlay.model.ownerAlerted)
    }
}
