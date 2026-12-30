import AppKit
import LocalAuthenticationEmbeddedUI
import SwiftUI

/// Full-screen flashing warning on every display while the alarm sounds.
@MainActor
final class AlarmOverlay {
    private var windows: [NSWindow] = []
    private(set) var model = AlarmOverlayModel()
    private static let alarmLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.screenSaverWindow)))

    var isVisible: Bool { !windows.isEmpty }

    /// Replaced in tests, to show nothing.
    var screens: () -> [NSScreen] = { NSScreen.screens }
    var notices = OwnerNotices.shared

    /// Shows the alarm screen for a new alarm and alerts the owner's phone.
    /// Each alarm gets its own model, so a late reply to an earlier alarm's
    /// phone alert can't change what a later alarm says.
    func beginAlarm(reason: String, onPassword: @escaping () -> Void) {
        let model = AlarmOverlayModel()
        self.model = model
        show(reason: reason, onPassword: onPassword)
        guard !Settings.shared.phoneAlertURL.isEmpty else { return }
        let time = Date().formatted(date: .abbreviated, time: .shortened)
        PhoneAlert.send(title: "Mac alarm triggered", message: reason) { [notices] failure in
            model.ownerAlerted = failure == nil
            guard let failure else { return }
            notices.post(title: "Phone alert failed",
                         message: "Alarm on \(time): \(reason)\n\nThe alert may not have reached your phone. \(failure.message)")
        }
    }

    /// `onPassword` is the "Use password…" button. The Touch ID area is filled
    /// in separately with `setTouchIDView`.
    func show(reason: String, onPassword: @escaping () -> Void) {
        hide()
        // The first screen is the one with the menu bar. One LAContext can only
        // drive one embedded Touch ID view, so it lives on that screen only.
        for (index, screen) in screens().enumerated() {
            let window = OverlayWindow(
                contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false
            )
            window.setFrame(screen.frame, display: true)
            window.level = Self.alarmLevel
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            window.isReleasedWhenClosed = false
            window.backgroundColor = .black
            window.contentView = NSHostingView(rootView: AlarmView(
                reason: reason, isPrimary: index == 0, model: model, onPassword: onPassword
            ))
            window.orderFrontRegardless()
            windows.append(window)
        }
        NSApp.activate(ignoringOtherApps: true)
        windows.first?.makeKey()
    }

    /// Shows Touch ID inside the alarm screen (nil hides it, e.g. when the Mac
    /// has no usable Touch ID and the system dialog is used instead).
    func setTouchIDView(_ view: NSView?) {
        model.touchIDView = view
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

/// The deterrent lines on the alarm screen. Each one is only shown when it's
/// true (except Find My, which BRB can't check; the README tells users
/// to turn on Find My Mac).
struct AlarmWarnings {
    enum Photo { case none, iCloud, local }
    var photo: Photo

    @MainActor static var current: AlarmWarnings {
        let photoOn = Settings.shared.capturePhoto && PhotoCapture.isAuthorized
        return AlarmWarnings(photo: !photoOn ? .none : (PhotoCapture.usesICloud ? .iCloud : .local))
    }

    static let all = AlarmWarnings(photo: .iCloud)
}

@MainActor
final class AlarmOverlayModel: ObservableObject {
    @Published var touchIDView: NSView?
    /// The phone alert was accepted, so the alarm screen can say so.
    @Published var ownerAlerted = false
}

/// Hosts whichever embedded Touch ID view is current, centred.
private struct TouchIDHost: NSViewRepresentable {
    let view: NSView

    func makeNSView(context: Context) -> NSView {
        let container = NSView()
        place(view, in: container)
        return container
    }

    func updateNSView(_ container: NSView, context: Context) {
        guard view.superview !== container else { return }
        container.subviews.forEach { $0.removeFromSuperview() }
        place(view, in: container)
    }

    private func place(_ view: NSView, in container: NSView) {
        view.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(view)
        NSLayoutConstraint.activate([
            view.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            view.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            view.widthAnchor.constraint(lessThanOrEqualTo: container.widthAnchor),
            view.heightAnchor.constraint(lessThanOrEqualTo: container.heightAnchor),
        ])
    }
}

struct AlarmView: View {
    let reason: String
    let isPrimary: Bool
    @ObservedObject var model: AlarmOverlayModel
    let onPassword: () -> Void
    var warnings = AlarmWarnings.current
    /// Off when rendering a still image (docs screenshots).
    var animate = true
    @State private var flash = false

    var body: some View {
        ZStack {
            (flash || !animate ? Color.red : Color(red: 0.35, green: 0, blue: 0))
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
                VStack(alignment: .leading, spacing: 14) {
                    warning("location.fill", "Location tracked with Find My")
                    switch warnings.photo {
                    case .iCloud: warning("camera.fill", "Your photo was taken and uploaded to iCloud")
                    case .local: warning("camera.fill", "Your photo was taken")
                    case .none: EmptyView()
                    }
                    if model.ownerAlerted {
                        warning("iphone.radiowaves.left.and.right", "The owner has been alerted")
                    }
                }
                .padding(.top, 8)
                Text("Put it back and walk away.")
                    .font(.system(size: 28, weight: .heavy))
                disarmControls
                    .padding(.top, 20)
            }
            .foregroundColor(.white)
            .padding(60)
        }
        .onAppear {
            guard animate else { return }
            withAnimation(.easeInOut(duration: 0.35).repeatForever(autoreverses: true)) {
                flash = true
            }
        }
    }

    private func warning(_ symbol: String, _ text: String) -> some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: symbol).frame(width: 52)
        }
        .font(.system(size: 27, weight: .bold))
    }

    @ViewBuilder private var disarmControls: some View {
        VStack(spacing: 14) {
            if let touchID = model.touchIDView {
                if isPrimary {
                    TouchIDHost(view: touchID)
                        .frame(width: 120, height: 120)
                    Text("Touch ID to disarm")
                        .font(.system(size: 22, weight: .semibold))
                } else {
                    Label("Touch ID on the main display", systemImage: "touchid")
                        .font(.system(size: 22, weight: .semibold))
                }
            }
            Button(action: onPassword) {
                Text(model.touchIDView == nil ? "Disarm with Touch ID or password" : "Use password…")
                    .font(.system(size: model.touchIDView == nil ? 22 : 17, weight: .semibold))
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent)
            .tint(.black)
            .controlSize(.large)
        }
    }
}
