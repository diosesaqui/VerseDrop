import Foundation

/// Every UserDefaults key the app uses, in one place.
enum AppKeys {
    static let onboardingCompleted = "onboarding.completed"
    static let haptics = "settings.haptics"
    static let reminderOn = "settings.reminderOn"
    static let reminderHour = "settings.reminderHour"
    static let reminderMinute = "settings.reminderMinute"
    static let reminderOffered = "reminders.offered"
    static let trackingAsked = "tracking.asked"
    static let removeAdsCached = "store.removeAds"
    static let streak = "state.streak"
    static let hints = "state.hints"
    static let ads = "state.ads"
    static let practiceLevel = "practice.level"
    static let practicePuzzle = "practice.puzzle"
    static let lastDailyDay = "daily.lastDay"

    static func dailyPuzzle(day: Int) -> String { "daily.puzzle.\(day)" }
    static func packProgress(theme: String) -> String { "pack.progress.\(theme)" }
}

/// Codable values stored as JSON in UserDefaults.
enum Persist {
    static func load<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    static func save<T: Encodable>(_ value: T, key: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    static func remove(key: String) {
        UserDefaults.standard.removeObject(forKey: key)
    }
}
