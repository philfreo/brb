import AppKit
import LocalAuthentication
import LocalAuthenticationEmbeddedUI
import SwiftUI

/// Renders the alarm screen to a PNG without showing it or sounding anything,
/// for the README screenshots. Run with PLUGGUARD_RENDER_SCREENSHOTS=<folder>.
@MainActor
enum ScreenshotRenderer {
    static func render(to folder: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let model = AlarmOverlayModel()
        model.touchIDView = touchIDPlaceholder()
        let view = AlarmView(
            reason: "The charger was unplugged.", isPrimary: true, model: model,
            onPassword: {}, warnings: .all, animate: false
        )
        write(view, size: NSSize(width: 1440, height: 900), to: folder.appendingPathComponent("alarm-screen.png"))
    }

    /// The real Touch ID view doesn't draw offscreen, so stand in the same
    /// fingerprint symbol macOS shows inside it.
    private static func touchIDPlaceholder() -> NSView {
        let config = NSImage.SymbolConfiguration(pointSize: 64, weight: .regular)
            .applying(.init(paletteColors: [.white]))
        let image = NSImage(systemSymbolName: "touchid", accessibilityDescription: "Touch ID")?
            .withSymbolConfiguration(config)
        let view = NSImageView(image: image ?? NSImage())
        view.frame = NSRect(x: 0, y: 0, width: 90, height: 90)
        return view
    }

    private static func write<V: View>(_ view: V, size: NSSize, to url: URL) {
        let host = NSHostingView(rootView: view.environment(\.colorScheme, .dark))
        host.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
        NSLog("PlugGuard: wrote \(url.path)")
    }
}
