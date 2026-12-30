import AppKit
import LocalAuthentication
import LocalAuthenticationEmbeddedUI
import SwiftUI

/// Renders the README screenshots without showing anything on screen, sounding
/// anything or changing the owner's settings. Run with
/// BRB_RENDER_SCREENSHOTS=<folder>.
@MainActor
enum ScreenshotRenderer {
    /// Made-up state the menu shows while rendering.
    struct Fake {
        var onAC = true
        var helperInstalled = true
        var ssid = "Starbucks"
    }

    /// Non-nil only while rendering.
    static private(set) var fake: Fake?

    static func render(to folder: URL, buildMenu: (NSMenu) -> Void) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        renderAlarmScreen(to: folder.appendingPathComponent("alarm-screen.png"))
        renderMenu(to: folder.appendingPathComponent("menu.png"), buildMenu: buildMenu)
    }

    // MARK: Alarm screen

    private static func renderAlarmScreen(to url: URL) {
        let model = AlarmOverlayModel()
        model.touchIDView = touchIDPlaceholder()
        model.ownerAlerted = true
        let view = AlarmView(
            reason: "The charger was unplugged.", isPrimary: true, model: model,
            onPassword: {}, warnings: .all, animate: false
        )
        write(view.environment(\.colorScheme, .dark), size: NSSize(width: 1440, height: 900), to: url)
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

    // MARK: Menu

    /// Builds the real menu with the app's own code, using sample settings
    /// held only in memory (the argument domain wins over saved settings and
    /// is never written to disk), then draws it like a light-mode macOS menu.
    private static func renderMenu(to url: URL, buildMenu: (NSMenu) -> Void) {
        UserDefaults.standard.setVolatileDomain([
            "triggerOnUnplug": true,
            "lidMode": LidMode.stayAwake.rawValue,
            "disarmOnUnlock": true,
            "maxVolume": true,
            "useBuiltInSpeakers": true,
            "capturePhoto": true,
            "phoneAlertURL": "",
            "autoArmNetworks": [Fake().ssid],
        ], forName: UserDefaults.argumentDomain)
        fake = Fake()
        let menu = NSMenu()
        buildMenu(menu)
        fake = nil
        UserDefaults.standard.removeVolatileDomain(forName: UserDefaults.argumentDomain)

        let rows = menu.items.map(MenuRow.init)
        let view = MenuReplica(rows: rows).padding(30)
        write(view.environment(\.colorScheme, .light), size: nil, to: url)
    }

    // MARK: Writing

    private static func write<V: View>(_ view: V, size: NSSize?, to url: URL) {
        let host = NSHostingView(rootView: view)
        host.frame = NSRect(origin: .zero, size: size ?? host.fittingSize)
        let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.backgroundColor = .clear
        window.isOpaque = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
        NSLog("BRB: wrote \(url.path)")
    }
}

/// One menu item, read from a real NSMenuItem.
private struct MenuRow: Identifiable {
    enum Kind { case separator, header, item }
    let id = UUID()
    let kind: Kind
    let title: String
    let checked: Bool
    let enabled: Bool
    let shortcut: String
    let hasSubmenu: Bool

    @MainActor init(_ item: NSMenuItem) {
        if item.isSeparatorItem {
            kind = .separator
        } else if #available(macOS 14.0, *), item.isSectionHeader {
            kind = .header
        } else {
            kind = .item
        }
        title = item.title
        checked = item.state == .on
        enabled = item.isEnabled && (item.action != nil || item.submenu != nil)
        hasSubmenu = item.submenu != nil
        shortcut = item.keyEquivalent.isEmpty ? "" : "⌘" + item.keyEquivalent.uppercased()
    }
}

/// A drawing of a standard light-mode macOS menu.
private struct MenuReplica: View {
    let rows: [MenuRow]
    private let width: CGFloat = 330

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(rows) { row in
                switch row.kind {
                case .separator:
                    Rectangle()
                        .fill(Color.black.opacity(0.1))
                        .frame(height: 1)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                case .header:
                    Text(row.title)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(Color.black.opacity(0.45))
                        .padding(.leading, 26)
                        .padding(.top, 4)
                        .frame(height: 22, alignment: .leading)
                case .item:
                    HStack(spacing: 0) {
                        Text(row.checked ? "✓" : "")
                            .font(.system(size: 13, weight: .semibold))
                            .frame(width: 26)
                        Text(row.title)
                            .font(.system(size: 13))
                        Spacer(minLength: 16)
                        if !row.shortcut.isEmpty {
                            Text(row.shortcut)
                                .font(.system(size: 13))
                                .foregroundColor(Color.black.opacity(0.35))
                        }
                        if row.hasSubmenu {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(Color.black.opacity(0.5))
                        }
                    }
                    .padding(.trailing, 14)
                    .foregroundColor(row.enabled ? Color.black.opacity(0.85) : Color.black.opacity(0.3))
                    .frame(height: 22)
                }
            }
        }
        .padding(.vertical, 5)
        .frame(width: width, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(white: 0.965))
                .shadow(color: .black.opacity(0.22), radius: 14, y: 6)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.black.opacity(0.12), lineWidth: 0.5)
        )
    }
}
