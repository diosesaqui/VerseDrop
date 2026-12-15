import Foundation
import UserNotifications

/// Optional daily reminder. Permission is only asked after the first daily
/// solve (from the solved screen) or from Settings, never at launch.
/// Notifications never contain verse text.
enum Reminders {
    static let identifier = "versedrop.daily.reminder"

    static func requestPermission() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        } catch {
            return false
        }
    }

    static func schedule(hour: Int, minute: Int) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])

        let content = UNMutableNotificationContent()
        content.title = "Today's Verse Drop is ready"
        content.body = "A new verse is waiting. Keep your streak going."
        content.sound = .default

        var components = DateComponents()
        components.hour = hour
        components.minute = minute
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        center.add(request) { error in
            #if DEBUG
            if let error { print("[reminders] could not schedule: \(error)") }
            #endif
        }
    }

    static func cancel() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
    }
}
