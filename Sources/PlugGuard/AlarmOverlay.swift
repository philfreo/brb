import AppKit
import SwiftUI

/// Full-screen flashing warning on every display while the alarm sounds.
@MainActor
final class AlarmOverlay {
    private var windows: [NSWindow] = []
    private static let alarmLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.screenSaverWindow)))

    var isVisible: Bool { !windows.isEmpty }

    func show(reason: String, onDisarm: @escaping () -> Void) {
        hide()
        for screen in NSScreen.screens {
            let window = OverlayWindow(
                contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false
            )
            window.setFrame(screen.frame, display: true)
            window.level = Self.alarmLevel
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            window.isReleasedWhenClosed = false
            window.backgroundColor = .black
            window.contentView = NSHostingView(rootView: AlarmView(reason: reason, onDisarm: onDisarm))
            window.orderFrontRegardless()
            windows.append(window)
        }
        NSApp.activate(ignoringOtherApps: true)
        windows.first?.makeKey()
    }

    /// Drop below the system's Touch ID / password dialog while it is up.
    func lowerForAuthentication() {
        windows.forEach { $0.level = .normal }
    }

    func raiseAgain() {
        windows.forEach {
            $0.level = Self.alarmLevel
            $0.orderFrontRegardless()
        }
    }

    func hide() {
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
    }
}

private final class OverlayWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

private struct AlarmView: View {
    let reason: String
    let onDisarm: () -> Void
    @State private var flash = false

    var body: some View {
        ZStack {
            (flash ? Color.red : Color(red: 0.35, green: 0, blue: 0))
                .ignoresSafeArea()
            VStack(spacing: 28) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 120))
                Text("This Mac is protected by an alarm")
                    .font(.system(size: 52, weight: .heavy))
                    .multilineTextAlignment(.center)
                Text(reason)
                    .font(.system(size: 28, weight: .medium))
                    .opacity(0.9)
                Text("Plug it back in and return it to its owner.")
                    .font(.system(size: 22))
                    .opacity(0.8)
                Button(action: onDisarm) {
                    Label("Disarm with Touch ID or password", systemImage: "touchid")
                        .font(.system(size: 22, weight: .semibold))
                        .padding(.horizontal, 24)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.borderedProminent)
                .tint(.black)
                .controlSize(.large)
                .padding(.top, 20)
            }
            .foregroundColor(.white)
            .padding(60)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.35).repeatForever(autoreverses: true)) {
                flash = true
            }
        }
    }
}
