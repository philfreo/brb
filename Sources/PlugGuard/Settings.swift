import Foundation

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
    /// Sound the alarm when the lid is closed.
    var triggerOnLidClose: Bool {
        get { bool("triggerOnLidClose", false) }
        set { d.set(newValue, forKey: "triggerOnLidClose") }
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
    /// Optional ntfy.sh (or self-hosted ntfy) topic URL for phone alerts.
    var phoneAlertURL: String {
        get { d.string(forKey: "phoneAlertURL") ?? "" }
        set { d.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "phoneAlertURL") }
    }
}
