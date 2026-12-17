import Foundation
import UserNotifications

/// Local notifications (Wi-Fi auto-arm reminders and questions).
@MainActor
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notifier()

    static let newNetworkCategory = "newNetwork"
    static let autoArmHereAction = "autoArmHere"
    static let notHereAction = "notHere"

    /// Called with (action identifier, SSID) when a notification button is clicked.
    var onAction: ((String, String) -> Void)?

    private var center: UNUserNotificationCenter { .current() }

    /// Call at launch so button clicks are delivered even if they launch the app.
    func setUp() {
        center.delegate = self
        let autoArm = UNNotificationAction(identifier: Self.autoArmHereAction, title: "Auto-arm here")
        let notHere = UNNotificationAction(identifier: Self.notHereAction, title: "Not here")
        center.setNotificationCategories([
            UNNotificationCategory(identifier: Self.newNetworkCategory, actions: [autoArm, notHere], intentIdentifiers: []),
        ])
    }

    /// Shows the system permission prompt the first time.
    func requestPermission() {
        center.requestAuthorization(options: [.alert, .sound]) { granted, error in
            if let error { NSLog("PlugGuard: notification permission error: \(error)") }
            if !granted { NSLog("PlugGuard: notifications not allowed") }
        }
    }

    func post(id: String, title: String, body: String, category: String? = nil, ssid: String? = nil) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        if let category { content.categoryIdentifier = category }
        if let ssid { content.userInfo = ["ssid": ssid] }
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil)) { error in
            if let error { NSLog("PlugGuard: couldn't post notification: \(error)") }
        }
    }

    // MARK: UNUserNotificationCenterDelegate

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        // Show banners even though PlugGuard counts as the active app.
        completionHandler([.banner, .sound])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let action = response.actionIdentifier
        let ssid = response.notification.request.content.userInfo["ssid"] as? String
        if let ssid {
            Task { @MainActor in self.onAction?(action, ssid) }
        }
        completionHandler()
    }
}
