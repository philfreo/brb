import Foundation

/// What happens when the lid closes while armed.
enum LidMode: String, CaseIterable {
    /// Keep the Mac awake with the lid closed and keep watching the charger.
    case stayAwake
    /// Closing the lid sounds the alarm.
    case alarm
    /// Let the Mac sleep; an unplug during sleep is caught on wake.
    case sleep
}

/// User preferences, persisted in UserDefaults.
/// Only state is UserDefaults, which is thread-safe.
final class Settings: @unchecked Sendable {
    static let shared = Settings()
    private let d = UserDefaults.standard

    private func bool(_ key: String, _ def: Bool) -> Bool { d.object(forKey: key) as? Bool ?? def }

    /// Sound the alarm when the power adapter is disconnected.
    var triggerOnUnplug: Bool {
        get { bool("triggerOnUnplug", true) }
        set { d.set(newValue, forKey: "triggerOnUnplug") }
    }
    /// What to do when the lid closes while armed. Migrates the old
    /// "Lid is closed" trigger checkbox: on became `.alarm`.
    var lidMode: LidMode {
        get {
            if let raw = d.string(forKey: "lidMode"), let mode = LidMode(rawValue: raw) { return mode }
            return bool("triggerOnLidClose", false) ? .alarm : .stayAwake
        }
        set { d.set(newValue.rawValue, forKey: "lidMode") }
    }
    /// Force output volume to 100% and unmute while the alarm sounds.
    var maxVolume: Bool {
        get { bool("maxVolume", true) }
        set { d.set(newValue, forKey: "maxVolume") }
    }
    /// Route the siren to the built-in speakers (not headphones / Bluetooth).
    var useBuiltInSpeakers: Bool {
        get { bool("useBuiltInSpeakers", true) }
        set { d.set(newValue, forKey: "useBuiltInSpeakers") }
    }
    /// Take a photo with the camera when the alarm triggers.
    var capturePhoto: Bool {
        get { bool("capturePhoto", false) }
        set { d.set(newValue, forKey: "capturePhoto") }
    }
    /// Disarm when the owner unlocks the Mac (or switches back to this user),
    /// since unlocking already proves it's them.
    var disarmOnUnlock: Bool {
        get { bool("disarmOnUnlock", true) }
        set { d.set(newValue, forKey: "disarmOnUnlock") }
    }
    /// Wi-Fi networks (SSIDs) where locking the screen arms PlugGuard.
    var autoArmNetworks: [String] {
        get { d.stringArray(forKey: "autoArmNetworks") ?? [] }
        set { d.set(newValue, forKey: "autoArmNetworks") }
    }
    /// Networks the owner said "Not here" to; never asked about again.
    var ignoredNetworks: [String] {
        get { d.stringArray(forKey: "ignoredNetworks") ?? [] }
        set { d.set(newValue, forKey: "ignoredNetworks") }
    }
    /// Ask whether to auto-arm when joining a network not yet listed or ignored.
    var askOnNewNetwork: Bool {
        get { bool("askOnNewNetwork", true) }
        set { d.set(newValue, forKey: "askOnNewNetwork") }
    }
    /// Optional ntfy.sh (or self-hosted ntfy) topic URL for phone alerts.
    var phoneAlertURL: String {
        get { d.string(forKey: "phoneAlertURL") ?? "" }
        set { d.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "phoneAlertURL") }
    }
}
