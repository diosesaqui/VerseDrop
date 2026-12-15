import Foundation
#if canImport(PostHog)
import PostHog
#endif

/// The only event names the app sends. Properties never include verse text.
enum AnalyticsEvent: String {
    case onboardingCompleted = "onboarding_completed"
    case dailyStarted = "daily_started"
    case dailySolved = "daily_solved"
    case practiceLevelStarted = "practice_level_started"
    case practiceLevelSolved = "practice_level_solved"
    case hintUsed = "hint_used"
    case shareTapped = "share_tapped"
    case streakUpdated = "streak_updated"
    case adShown = "ad_shown"
    case adRewardEarned = "ad_reward_earned"
    case attAnswered = "att_answered"
    case removeAdsViewed = "remove_ads_viewed"
    case removeAdsPurchased = "remove_ads_purchased"
    case purchaseRestored = "purchase_restored"
    case packLoaded = "pack_loaded"
}

/// Thin wrapper over PostHog. With no API key in Info.plist it does nothing
/// (and prints events in DEBUG builds).
enum Analytics {
    private static var isEnabled = false

    static func configure() {
        let raw = Bundle.main.object(forInfoDictionaryKey: "POSTHOG_API_KEY") as? String ?? ""
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, !key.hasPrefix("$(") else {
            #if DEBUG
            print("[analytics] POSTHOG_API_KEY is empty; analytics is off")
            #endif
            return
        }
        #if canImport(PostHog)
        // SDK: verify on build
        let config = PostHogConfig(apiKey: key, host: "https://us.i.posthog.com")
        config.captureApplicationLifecycleEvents = true
        config.captureScreenViews = false
        PostHogSDK.shared.setup(config)
        isEnabled = true
        #endif
    }

    static func track(_ event: AnalyticsEvent, _ properties: [String: Any] = [:]) {
        guard isEnabled else {
            #if DEBUG
            print("[analytics] \(event.rawValue) \(properties)")
            #endif
            return
        }
        #if canImport(PostHog)
        // SDK: verify on build
        PostHogSDK.shared.capture(event.rawValue, properties: properties.isEmpty ? nil : properties)
        #endif
    }
}
