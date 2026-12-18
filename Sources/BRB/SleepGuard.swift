import AppKit
import IOKit.pwr_mgt

/// Keeps the Mac awake while armed.
///
/// Idle sleep is blocked with a power assertion (no privileges needed).
/// Closing the lid always sleeps a MacBook, which would silence the alarm, so
/// for the lid trigger we run `pmset -a disablesleep 1` while armed and set it
/// back to 0 on disarm. That needs root: either a one-time sudoers rule that
/// allows exactly those two commands (installed from the menu), or an admin
/// password prompt each time.
@MainActor
enum SleepGuard {
    private static var assertion: IOPMAssertionID = 0
    private static let flagKey = "lidSleepDisabledByBRB"
    /// Set by the app's old name, PlugGuard; still honored after the rename.
    private static let legacyFlagKey = "lidSleepDisabledByPlugGuard"
    private static let sudoersPath = "/etc/sudoers.d/brb"
    /// Installed by the app's old name, PlugGuard; it allows the same commands.
    private static let legacySudoersPath = "/etc/sudoers.d/plugguard"

    static func preventIdleSleep() {
        guard assertion == 0 else { return }
        IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "BRB alarm is armed" as CFString,
            &assertion
        )
    }

    static func allowIdleSleep() {
        guard assertion != 0 else { return }
        IOPMAssertionRelease(assertion)
        assertion = 0
    }

    static var isHelperInstalled: Bool {
        FileManager.default.fileExists(atPath: sudoersPath)
            || FileManager.default.fileExists(atPath: legacySudoersPath)
    }

    /// Returns true if lid-close sleep is now disabled.
    static func preventLidSleep() -> Bool {
        guard setDisableSleep(true) else { return false }
        UserDefaults.standard.set(true, forKey: flagKey)
        return true
    }

    static func restoreLidSleep() {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: flagKey) || defaults.bool(forKey: legacyFlagKey) else { return }
        if setDisableSleep(false) {
            defaults.set(false, forKey: flagKey)
            defaults.removeObject(forKey: legacyFlagKey)
        }
    }

    /// Call at launch: if we crashed or were killed while armed, undo it.
    static func restoreAfterCrashIfNeeded() { restoreLidSleep() }

    private static func setDisableSleep(_ on: Bool) -> Bool {
        let value = on ? "1" : "0"
        if runSudo(["/usr/bin/pmset", "-a", "disablesleep", value]) { return true }
        return runAsAdmin("/usr/bin/pmset -a disablesleep \(value)")
    }

    /// Installs a sudoers rule so arming with the lid trigger needs no password.
    @discardableResult
    static func installHelper() -> Bool {
        let rule = "%admin ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 1, /usr/bin/pmset -a disablesleep 0"
        let script = """
        TMP=$(/usr/bin/mktemp) && \
        /usr/bin/printf '%s\\n' '\(rule)' > "$TMP" && \
        /usr/sbin/visudo -cf "$TMP" && \
        /usr/bin/install -m 0440 -o root -g wheel "$TMP" \(sudoersPath); \
        rc=$?; /bin/rm -f "$TMP"; exit $rc
        """
        return runAsAdmin(script)
    }

    @discardableResult
    static func uninstallHelper() -> Bool {
        runAsAdmin("/bin/rm -f \(sudoersPath) \(legacySudoersPath)")
    }

    private static func runSudo(_ args: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
        process.arguments = ["-n"] + args
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }

    private static func runAsAdmin(_ shell: String) -> Bool {
        let escaped = shell
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let source = "do shell script \"\(escaped)\" with administrator privileges"
        var error: NSDictionary?
        NSApp.activate(ignoringOtherApps: true)
        NSAppleScript(source: source)?.executeAndReturnError(&error)
        if let error { NSLog("BRB: admin command failed: \(error)") }
        return error == nil
    }
}
