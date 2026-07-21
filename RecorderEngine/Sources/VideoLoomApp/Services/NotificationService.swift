import Foundation
import UserNotifications

/// Local "recording saved" notifications. Best-effort: if the user hasn't
/// granted notification permission it simply no-ops.
@MainActor
enum NotificationService {

    /// Ask once (quietly) at launch.
    static func requestAuthorization() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    /// Post a "saved" notification for a finished recording.
    static func recordingSaved(_ url: URL) {
        let name = url.lastPathComponent
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized else { return }
            let content = UNMutableNotificationContent()
            content.title = L.recordingSaved
            content.body = name
            content.sound = .default
            let request = UNNotificationRequest(
                identifier: UUID().uuidString, content: content, trigger: nil
            )
            UNUserNotificationCenter.current().add(request)
        }
    }
}
