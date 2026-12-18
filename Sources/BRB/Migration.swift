import Foundation

/// BRB used to be called PlugGuard. Carries the old app's settings and
/// photos over once, so upgrading loses nothing.
enum Migration {
    private static let flag = "migratedFromPlugGuard"
    private static let oldDomain = "com.philfreo.PlugGuard"

    static func runIfNeeded() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: flag) else { return }
        if let old = UserDefaults.standard.persistentDomain(forName: oldDomain) {
            for (key, value) in old where defaults.object(forKey: key) == nil {
                defaults.set(value, forKey: key)
            }
            NSLog("BRB: copied \(old.count) settings from PlugGuard")
        }
        movePhotos()
        defaults.set(true, forKey: flag)
    }

    /// Renames an old "PlugGuard" photos folder to "BRB" (in iCloud Drive or
    /// Pictures), unless a "BRB" folder already exists there.
    private static func movePhotos() {
        let fm = FileManager.default
        var bases: [URL] = []
        if let iCloud = PhotoCapture.iCloudDrive { bases.append(iCloud) }
        bases.append(fm.urls(for: .picturesDirectory, in: .userDomainMask)[0])
        for base in bases {
            let old = base.appendingPathComponent("PlugGuard", isDirectory: true)
            let new = base.appendingPathComponent("BRB", isDirectory: true)
            guard fm.fileExists(atPath: old.path), !fm.fileExists(atPath: new.path) else { continue }
            do {
                try fm.moveItem(at: old, to: new)
                NSLog("BRB: moved photos from \(old.path) to \(new.path)")
            } catch {
                NSLog("BRB: couldn't move old photos folder: \(error)")
            }
        }
    }
}
