import Foundation

public struct AdState: Codable, Equatable, Sendable {
    public var practiceLevelsCompleted: Int = 0
    public var levelsSinceLastAd: Int = 0
    public var lastAdAt: Date?
    public init() {}
}

/// Every ad rule in one place. The Daily Drop never shows ads, so nothing
/// here is called from the daily puzzle.
public enum AdPolicy {
    /// No interstitials during a player's first practice levels.
    public static let freeLevels = 5
    public static let levelsBetweenInterstitials = 3
    public static let minimumGap: TimeInterval = 180

    public static func recordPracticeLevelCompleted(_ state: inout AdState) {
        state.practiceLevelsCompleted += 1
        state.levelsSinceLastAd += 1
    }

    public static func shouldShowInterstitial(_ state: AdState, now: Date, removeAds: Bool) -> Bool {
        guard !removeAds,
              state.practiceLevelsCompleted > freeLevels,
              state.levelsSinceLastAd >= levelsBetweenInterstitials
        else { return false }
        if let last = state.lastAdAt, now.timeIntervalSince(last) < minimumGap { return false }
        return true
    }

    public static func recordInterstitialShown(_ state: inout AdState, now: Date) {
        state.levelsSinceLastAd = 0
        state.lastAdAt = now
    }

    /// A rewarded ad resets the interstitial timer, so players who chose an ad
    /// aren't shown another one right after.
    public static func recordRewardedShown(_ state: inout AdState, now: Date) {
        state.lastAdAt = now
    }

    /// Ask for tracking permission just before the first ad could load.
    public static func shouldAskForTracking(_ state: AdState, removeAds: Bool) -> Bool {
        !removeAds && state.practiceLevelsCompleted >= freeLevels
    }
}
