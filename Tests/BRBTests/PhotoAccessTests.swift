import AppKit
import XCTest
@testable import BRB

/// macOS ties the camera permission to one exact build, because BRB is signed
/// ad hoc. After an update the option is still on, but the permission is gone.
///
/// The permission is replaced here, so nothing asks for or uses the camera.
@MainActor
final class PhotoAccessTests: XCTestCase {
    private let needsAccess = "Photos need camera access…"
    private let option = "Take a photo with the camera"
    private var delegate: AppDelegate!
    private var allowed = false
    private var requests = 0

    override func setUp() async throws {
        _ = NSApplication.shared
        allowed = false
        requests = 0
        delegate = AppDelegate()
        delegate.cameraAllowed = { [unowned self] in allowed }
        delegate.requestCamera = { [unowned self] answer in
            requests += 1
            allowed = true
            answer(true)
        }
        Settings.shared.capturePhoto = true
    }

    override func tearDown() async throws {
        UserDefaults.standard.removeObject(forKey: "capturePhoto")
    }

    private func menuItem(_ title: String) -> NSMenuItem? {
        let menu = NSMenu()
        delegate.menuNeedsUpdate(menu)
        return menu.item(withTitle: title)
    }

    private func click(_ title: String) throws {
        let item = try XCTUnwrap(menuItem(title))
        delegate.perform(try XCTUnwrap(item.action), with: item)
    }

    func testMenuSaysWhenPhotosCannotBeTaken() {
        XCTAssertNotNil(menuItem(needsAccess))
        allowed = true
        XCTAssertNil(menuItem(needsAccess))
    }

    func testMenuDoesNotMentionAccessWhenPhotosAreOff() {
        Settings.shared.capturePhoto = false
        XCTAssertNil(menuItem(needsAccess))
    }

    func testClickingAsksForAccessAndKeepsPhotosOn() throws {
        try click(needsAccess)
        XCTAssertEqual(requests, 1)
        XCTAssertTrue(Settings.shared.capturePhoto)
        XCTAssertNil(menuItem(needsAccess))
    }

    func testAllowingAccessDoesNotTurnPhotosBackOn() throws {
        var allow: (@MainActor @Sendable (Bool) -> Void)?
        delegate.requestCamera = { allow = $0 }
        try click(needsAccess)
        try click(option)
        try XCTUnwrap(allow)(true)
        XCTAssertFalse(Settings.shared.capturePhoto)
    }

    func testTurningPhotosOnAsksForAccess() throws {
        Settings.shared.capturePhoto = false
        try click(option)
        XCTAssertEqual(requests, 1)
        XCTAssertTrue(Settings.shared.capturePhoto)
    }

    func testPhotosCanBeTurnedOffWithoutAccess() throws {
        try click(option)
        XCTAssertFalse(Settings.shared.capturePhoto)
        XCTAssertEqual(requests, 0)
    }

    func testAsksAgainOnlyIfPhotosAreOnWithoutAccess() {
        delegate.askForCameraAgain()
        XCTAssertEqual(requests, 1)
        delegate.askForCameraAgain()
        XCTAssertEqual(requests, 1)
        allowed = false
        Settings.shared.capturePhoto = false
        delegate.askForCameraAgain()
        XCTAssertEqual(requests, 1)
    }

    /// The README's menu picture uses sample settings with photos on.
    func testScreenshotDoesNotShowThisMacsPermission() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        // The sample settings would otherwise stay in place for later tests.
        let arguments = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        defer {
            UserDefaults.standard.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
            try? FileManager.default.removeItem(at: folder)
        }
        var titles: [String] = []
        ScreenshotRenderer.render(to: folder) { menu in
            delegate.menuNeedsUpdate(menu)
            titles = menu.items.map(\.title)
        }
        XCTAssertTrue(titles.contains(option))
        XCTAssertFalse(titles.contains(needsAccess))
    }
}
