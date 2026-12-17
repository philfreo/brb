import AppKit
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let alarm = AlarmController.shared
    private let settings = Settings.shared

    func applicationDidFinishLaunching(_ notification: Notification) {
        SleepGuard.restoreAfterCrashIfNeeded()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        alarm.onStateChange = { [weak self] _ in self?.updateIcon() }
        updateIcon()
        if ProcessInfo.processInfo.environment["PLUGGUARD_PREVIEW_OVERLAY"] == "1" {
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
            tip = "PlugGuard: disarmed"
        case .armed:
            symbol = "lock.fill"
            tip = "PlugGuard: armed"
        case .triggered:
            symbol = "exclamationmark.triangle.fill"
            tip = "PlugGuard: ALARM"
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
        menu.addItem(disabled(PowerMonitor.isOnACPower() ? "Power: charger connected" : "Power: on battery"))
        menu.addItem(.separator())

        switch alarm.state {
        case .disarmed:
            menu.addItem(item("Arm", #selector(arm), key: "a"))
        case .armed, .triggered:
            menu.addItem(item("Disarm…", #selector(disarm), key: "d"))
        }
        menu.addItem(.separator())

        menu.addItem(header("Sound the alarm when"))
        menu.addItem(toggle("Charger is unplugged", settings.triggerOnUnplug, #selector(toggleUnplug), enabled: !locked))
        menu.addItem(toggle("Lid is closed", settings.triggerOnLidClose, #selector(toggleLid), enabled: !locked))
        menu.addItem(.separator())

        menu.addItem(header("Disarm"))
        menu.addItem(toggle("Disarm when I unlock my Mac", settings.disarmOnUnlock, #selector(toggleDisarmOnUnlock)))
        menu.addItem(.separator())

        menu.addItem(header("When it sounds"))
        menu.addItem(toggle("Max volume, even if muted", settings.maxVolume, #selector(toggleMaxVolume), enabled: !locked))
        menu.addItem(toggle("Play through built-in speakers", settings.useBuiltInSpeakers, #selector(toggleSpeakers), enabled: !locked && settings.maxVolume))
        menu.addItem(toggle("Take a photo with the camera", settings.capturePhoto, #selector(togglePhoto), enabled: !locked))
        let phoneTitle = PhoneAlert.isConfigured ? "Phone alerts (ntfy): on…" : "Phone alerts (ntfy)…"
        menu.addItem(item(phoneTitle, #selector(configurePhone), enabled: !locked))
        menu.addItem(.separator())

        menu.addItem(item("Test siren (2 seconds)", #selector(testSiren), enabled: !locked))
        menu.addItem(item(PhotoCapture.usesICloud ? "Open photos folder (iCloud Drive)" : "Open photos folder", #selector(openPhotos)))
        let helperTitle = SleepGuard.isHelperInstalled ? "Remove lid helper (asks for password)…" : "Install lid helper (no password when arming)…"
        menu.addItem(item(helperTitle, #selector(toggleHelper), enabled: !locked))
        menu.addItem(toggle("Launch at login", SMAppService.mainApp.status == .enabled, #selector(toggleLoginItem)))
        menu.addItem(.separator())
        menu.addItem(item("Quit PlugGuard", #selector(quit), key: "q"))
    }

    private func statusLine() -> String {
        switch alarm.state {
        case .disarmed: return "Disarmed"
        case .armed:
            var watching: [String] = []
            if settings.triggerOnUnplug { watching.append("charger") }
            if settings.triggerOnLidClose { watching.append("lid") }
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
        if let error = alarm.arm() {
            showAlert("Can't arm yet", error)
        }
    }

    @objc private func disarm() { alarm.requestDisarm() }

    @objc private func toggleUnplug() { settings.triggerOnUnplug.toggle() }
    @objc private func toggleDisarmOnUnlock() { settings.disarmOnUnlock.toggle() }
    @objc private func toggleLid() { settings.triggerOnLidClose.toggle() }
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
                                "Allow PlugGuard in System Settings > Privacy & Security > Camera to take photos.")
            }
        }
    }

    @objc private func configurePhone() {
        let alert = NSAlert()
        alert.messageText = "Phone alerts with ntfy"
        alert.informativeText = """
        Install the free ntfy app on your phone, subscribe to a long, hard-to-guess topic, \
        and paste its URL here (for example https://ntfy.sh/your-secret-topic). \
        Leave empty to turn phone alerts off.
        """
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
        field.stringValue = settings.phoneAlertURL
        field.placeholderString = "https://ntfy.sh/your-secret-topic"
        alert.accessoryView = field
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Send test")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        alert.window.initialFirstResponder = field
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            settings.phoneAlertURL = field.stringValue
        case .alertSecondButtonReturn:
            settings.phoneAlertURL = field.stringValue
            PhoneAlert.send(title: "PlugGuard test", message: "Phone alerts from your Mac are working.")
        default:
            break
        }
    }

    @objc private func testSiren() { alarm.testSiren() }

    @objc private func openPhotos() {
        try? FileManager.default.createDirectory(at: PhotoCapture.folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(PhotoCapture.folder)
    }

    @objc private func toggleHelper() {
        if SleepGuard.isHelperInstalled {
            SleepGuard.uninstallHelper()
        } else if SleepGuard.installHelper() {
            showAlert("Lid helper installed",
                      "Arming with \"Lid is closed\" no longer asks for your password. It only allows PlugGuard to turn lid-close sleep off and on.")
        }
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

    @objc private func quit() { NSApp.terminate(nil) }

    private func showAlert(_ title: String, _ message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
