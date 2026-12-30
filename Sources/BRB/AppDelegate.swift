import AppKit
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let alarm = AlarmController.shared
    private let settings = Settings.shared
    /// The outcome of "Send test", until it has been shown.
    private var phoneTestResult: (title: String, message: String)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Migration.runIfNeeded()
        SleepGuard.restoreAfterCrashIfNeeded()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        alarm.onStateChange = { [weak self] _ in
            self?.updateIcon()
            Task { self?.showPhoneTestResult() }
        }
        updateIcon()
        AutoArm.shared.start()
        if let folder = ProcessInfo.processInfo.environment["BRB_RENDER_SCREENSHOTS"] {
            ScreenshotRenderer.render(to: URL(fileURLWithPath: folder)) { [weak self] menu in
                self?.menuNeedsUpdate(menu)
            }
            NSApp.terminate(nil)
            return
        }
        if ProcessInfo.processInfo.environment["BRB_PREVIEW_OVERLAY"] == "1" {
            alarm.showPreview()
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard alarm.state != .disarmed else { return .terminateNow }
        alarm.requestDisarm { ok in
            NSApp.reply(toApplicationShouldTerminate: ok)
        }
        return .terminateLater
    }

    // MARK: Status item

    private func updateIcon() {
        guard let button = statusItem.button else { return }
        let symbol: String
        let tip: String
        switch alarm.state {
        case .disarmed:
            symbol = "lock.open"
            tip = "BRB: disarmed"
        case .armed:
            symbol = "lock.fill"
            tip = "BRB: armed"
        case .triggered:
            symbol = "exclamationmark.triangle.fill"
            tip = "BRB: ALARM"
        }
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: tip)
        button.image?.isTemplate = true
        button.toolTip = tip
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let locked = alarm.state != .disarmed

        menu.addItem(disabled(statusLine()))
        let onAC = ScreenshotRenderer.fake?.onAC ?? PowerMonitor.isOnACPower()
        menu.addItem(disabled(onAC ? "Power: charger connected" : "Power: on battery"))
        menu.addItem(.separator())

        switch alarm.state {
        case .disarmed:
            menu.addItem(item("Arm", #selector(arm), key: "a"))
        case .armed, .triggered:
            menu.addItem(item(alarm.canDisarmWithoutAuth ? "Disarm" : "Disarm…", #selector(disarm), key: "d"))
        }
        menu.addItem(.separator())

        menu.addItem(header("Sound the alarm when"))
        menu.addItem(toggle("Charger is unplugged", settings.triggerOnUnplug, #selector(toggleUnplug), enabled: !locked))
        menu.addItem(.separator())

        menu.addItem(header("When the lid closes"))
        let lidOptions: [(LidMode, String)] = [
            (.stayAwake, "Stay awake, keep watching the charger"),
            (.alarm, "Sound the alarm"),
            (.sleep, "Let the Mac sleep (unplugs caught on wake)"),
        ]
        for (mode, title) in lidOptions {
            let option = toggle(title, settings.lidMode == mode, #selector(pickLidMode(_:)), enabled: !locked)
            option.representedObject = mode.rawValue
            menu.addItem(option)
        }
        if settings.lidMode != .sleep {
            if ScreenshotRenderer.fake?.helperInstalled ?? SleepGuard.isHelperInstalled {
                let done = NSMenuItem(title: "Admin setup done ✓", action: nil, keyEquivalent: "")
                let sub = NSMenu()
                sub.addItem(item("Remove admin setup (asks for password)…", #selector(removeHelper), enabled: !locked))
                done.submenu = sub
                menu.addItem(done)
            } else {
                menu.addItem(item("Needs one-time admin setup…", #selector(installHelper), enabled: !locked))
            }
        }
        menu.addItem(.separator())

        addAutoArmSection(to: menu)
        menu.addItem(.separator())

        menu.addItem(header("Disarm"))
        menu.addItem(toggle("Disarm when I unlock my Mac", settings.disarmOnUnlock, #selector(toggleDisarmOnUnlock)))
        menu.addItem(.separator())

        menu.addItem(header("When it sounds"))
        menu.addItem(toggle("Max volume, even if muted", settings.maxVolume, #selector(toggleMaxVolume), enabled: !locked))
        menu.addItem(toggle("Play through built-in speakers", settings.useBuiltInSpeakers, #selector(toggleSpeakers), enabled: !locked && settings.maxVolume))
        menu.addItem(toggle("Take a photo with the camera", settings.capturePhoto, #selector(togglePhoto), enabled: !locked))
        let phoneTitle = settings.phoneAlertURL.isEmpty ? "Phone alerts (ntfy)…"
            : PhoneAlert.isConfigured ? "Phone alerts (ntfy): on…" : "Phone alerts (ntfy): fix address…"
        menu.addItem(item(phoneTitle, #selector(configurePhone), enabled: !locked))
        menu.addItem(.separator())

        menu.addItem(item("Test siren (2 seconds)", #selector(testSiren), enabled: !locked))
        menu.addItem(item(PhotoCapture.usesICloud ? "Open photos folder (iCloud Drive)" : "Open photos folder", #selector(openPhotos)))
        menu.addItem(toggle("Launch at login", SMAppService.mainApp.status == .enabled, #selector(toggleLoginItem)))
        menu.addItem(item("Open BRB on GitHub", #selector(openGitHub)))
        menu.addItem(.separator())
        menu.addItem(item("Quit BRB", #selector(quit), key: "q"))
    }

    private func statusLine() -> String {
        switch alarm.state {
        case .disarmed: return "Disarmed"
        case .armed:
            var watching: [String] = []
            if settings.triggerOnUnplug { watching.append("charger") }
            if settings.lidMode == .alarm { watching.append("lid") }
            return "Armed: watching " + watching.joined(separator: " and ")
        case .triggered(let reason): return "ALARM: " + reason
        }
    }

    private func item(_ title: String, _ action: Selector, key: String = "", enabled: Bool = true) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: enabled ? action : nil, keyEquivalent: key)
        item.target = self
        item.isEnabled = enabled
        return item
    }

    private func toggle(_ title: String, _ on: Bool, _ action: Selector, enabled: Bool = true) -> NSMenuItem {
        let item = item(title, action, enabled: enabled)
        item.state = on ? .on : .off
        return item
    }

    private func disabled(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func header(_ title: String) -> NSMenuItem {
        if #available(macOS 14.0, *) { return NSMenuItem.sectionHeader(title: title) }
        return disabled(title)
    }

    // MARK: Actions

    @objc private func arm() {
        if settings.lidMode != .sleep && !SleepGuard.isHelperInstalled {
            offerHelperInstall()
        }
        if let error = alarm.arm() {
            showAlert("Can't arm yet", error)
        }
    }

    @objc private func disarm() { alarm.disarmFromMenu() }

    @objc private func toggleUnplug() { settings.triggerOnUnplug.toggle() }
    @objc private func toggleDisarmOnUnlock() { settings.disarmOnUnlock.toggle() }
    @objc private func pickLidMode(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let mode = LidMode(rawValue: raw) else { return }
        settings.lidMode = mode
        if mode != .sleep && !SleepGuard.isHelperInstalled {
            offerHelperInstall()
        }
    }

    /// Keeping the Mac awake with the lid closed runs `pmset`, which needs
    /// admin rights. Installing the helper once means arming (including
    /// automatic arming while the screen is locked) never needs a password.
    private func offerHelperInstall() {
        let alert = NSAlert()
        alert.messageText = "One-time admin setup"
        alert.informativeText = "To stay awake (or sound the alarm) when the lid closes, BRB turns lid-close sleep off while armed and back on when disarmed. That needs your admin password. Do it once now, and arming never asks again. Without it, BRB asks for the password each time you arm, and Wi-Fi auto-arm lets the Mac sleep when the lid closes."
        alert.addButton(withTitle: "Set Up Now")
        alert.addButton(withTitle: "Not Now")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            installHelper()
        }
    }

    @objc private func installHelper() {
        if SleepGuard.installHelper() {
            showAlert("Admin setup done",
                      "Arming no longer asks for your password. BRB can only turn lid-close sleep off and on.")
        }
    }

    @objc private func removeHelper() { SleepGuard.uninstallHelper() }

    // MARK: Wi-Fi auto-arm

    private func addAutoArmSection(to menu: NSMenu) {
        let wifi = WiFiWatcher.shared
        let autoArm = AutoArm.shared
        menu.addItem(header("Auto-arm when I lock my screen"))
        let fake = ScreenshotRenderer.fake
        switch fake != nil ? .authorizedAlways : wifi.authorization {
        case .notDetermined:
            // Asks for Location + notifications, then saves the network.
            menu.addItem(item("Auto-arm on this Wi-Fi network…", #selector(addCurrentNetwork)))
        case .denied, .restricted:
            menu.addItem(disabled("Allow Location for BRB in System Settings to use Wi-Fi auto-arm"))
            menu.addItem(item("Open Location Services Settings…", #selector(openLocationSettings)))
        default:
            if fake == nil { wifi.refresh() }
            if let ssid = fake?.ssid ?? wifi.ssid {
                menu.addItem(toggle("Auto-arm on \u{201C}\(ssid)\u{201D}", autoArm.isAutoArmNetwork(ssid), #selector(toggleAutoArmCurrent)))
            } else {
                menu.addItem(disabled("Not on Wi-Fi"))
            }
        }
        if !settings.autoArmNetworks.isEmpty {
            let saved = NSMenuItem(title: "Saved networks", action: nil, keyEquivalent: "")
            let sub = NSMenu()
            for network in settings.autoArmNetworks {
                let remove = item("Remove \u{201C}\(network)\u{201D}", #selector(removeAutoArmNetwork(_:)))
                remove.representedObject = network
                sub.addItem(remove)
            }
            saved.submenu = sub
            menu.addItem(saved)
        }
    }

    @objc private func addCurrentNetwork() { AutoArm.shared.addCurrentNetwork() }

    @objc private func openLocationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func toggleAutoArmCurrent() {
        guard let ssid = WiFiWatcher.shared.ssid else { return }
        let autoArm = AutoArm.shared
        let turningOn = !autoArm.isAutoArmNetwork(ssid)
        autoArm.setAutoArm(turningOn, for: ssid)
        if turningOn { autoArm.enable() }
    }

    @objc private func removeAutoArmNetwork(_ sender: NSMenuItem) {
        guard let network = sender.representedObject as? String else { return }
        AutoArm.shared.setAutoArm(false, for: network)
    }

    @objc private func toggleMaxVolume() { settings.maxVolume.toggle() }
    @objc private func toggleSpeakers() { settings.useBuiltInSpeakers.toggle() }

    @objc private func togglePhoto() {
        if settings.capturePhoto {
            settings.capturePhoto = false
            return
        }
        PhotoCapture.requestAccess { [weak self] ok in
            if ok {
                self?.settings.capturePhoto = true
            } else {
                self?.showAlert("Camera access is off",
                                "Allow BRB in System Settings > Privacy & Security > Camera to take photos.")
            }
        }
    }

    @objc private func configurePhone() { editPhoneAddress(settings.phoneAlertURL) }

    private func editPhoneAddress(_ address: String) {
        let alert = NSAlert()
        alert.messageText = "Phone alerts with ntfy"
        alert.informativeText = """
        Install the free ntfy app on your phone, subscribe to a long, hard-to-guess topic, \
        and paste its URL here (for example https://ntfy.sh/your-secret-topic). \
        Use Send test to check that it works. Leave empty to turn phone alerts off.
        """
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
        field.stringValue = address
        field.placeholderString = "https://ntfy.sh/your-secret-topic"
        alert.accessoryView = field
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Send test")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        alert.window.initialFirstResponder = field
        let choice = alert.runModal()
        let sendTest = choice == .alertSecondButtonReturn
        guard sendTest || choice == .alertFirstButtonReturn else { return }
        if !sendTest && field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            settings.phoneAlertURL = ""
            return
        }
        switch PhoneAlert.address(from: field.stringValue) {
        case .failure(let failure):
            showAlert("Check the topic address", failure.message)
            editPhoneAddress(field.stringValue)
        case .success(let url):
            settings.phoneAlertURL = url.absoluteString
            if sendTest { sendPhoneTest() }
        }
    }

    private func sendPhoneTest() {
        PhoneAlert.send(title: "BRB test", message: "Phone alerts from your Mac are working.", timeout: 15) { [weak self] failure in
            self?.phoneTestResult = failure.map { ("Test alert failed", $0.message) }
                ?? ("Test alert sent", "If it doesn't appear on your phone, check that the ntfy app is subscribed to the same topic.")
            self?.showPhoneTestResult()
        }
    }

    /// Waits until BRB is disarmed: a dialog would block the alarm screen's buttons.
    private func showPhoneTestResult() {
        guard alarm.state == .disarmed, let result = phoneTestResult else { return }
        phoneTestResult = nil
        showAlert(result.title, result.message)
    }

    @objc private func testSiren() { alarm.testSiren() }

    @objc private func openPhotos() {
        try? FileManager.default.createDirectory(at: PhotoCapture.folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(PhotoCapture.folder)
    }

    @objc private func toggleLoginItem() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            showAlert("Couldn't change login item", error.localizedDescription)
        }
    }

    @objc private func openGitHub() {
        if let url = URL(string: "https://github.com/philfreo/brb") { NSWorkspace.shared.open(url) }
    }

    @objc private func quit() { NSApp.terminate(nil) }

    private func showAlert(_ title: String, _ message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
