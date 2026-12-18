import Foundation
import UserNotifications

/// Local notifications (Wi-Fi auto-arm reminders and arming problems).
@MainActor
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notifier()

    private var center: UNUserNotificationCenter { .current() }

    /// Call at launch so banners show while BRB is the active app.
    func setUp() {
        center.delegate = self
    }

    /// Shows the system permission prompt the first time.
    func requestPermission() {
        center.requestAuthorization(options: [.alert, .sound]) { granted, error in
            if let error { NSLog("BRB: notification permission error: \(error)") }
            if !granted { NSLog("BRB: notifications not allowed") }
        }
    }

    func post(id: String, title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil)) { error in
            if let error { NSLog("BRB: couldn't post notification: \(error)") }
        }
    }

    // MARK: UNUserNotificationCenterDelegate

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        // Show banners even though BRB counts as the active app.
        completionHandler([.banner, .sound])
    }
}
