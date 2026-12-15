import Foundation

public struct HintState: Codable, Equatable, Sendable {
    public var day: Int = 0
    public var freeUsed: Int = 0
    public var rewardedUsed: Int = 0
    public init() {}
}

public enum HintAvailability: Equatable, Sendable {
    case free(remaining: Int)
    case rewarded(remaining: Int)
    case none
}

public enum HintRules {
    public static let freePerDay = 2
    public static let freePerDayWithRemoveAds = 3
    public static let rewardedPerDay = 5

    public static func availability(_ state: HintState, today: Int, removeAds: Bool) -> HintAvailability {
        let current = rolled(state, today: today)
        let free = (removeAds ? freePerDayWithRemoveAds : freePerDay) - current.freeUsed
        if free > 0 { return .free(remaining: free) }
        let rewarded = rewardedPerDay - current.rewardedUsed
        if rewarded > 0 { return .rewarded(remaining: rewarded) }
        return .none
    }

    public static func useFree(_ state: inout HintState, today: Int) {
        state = rolled(state, today: today)
        state.freeUsed += 1
    }

    public static func useRewarded(_ state: inout HintState, today: Int) {
        state = rolled(state, today: today)
        state.rewardedUsed += 1
    }

    private static func rolled(_ state: HintState, today: Int) -> HintState {
        guard state.day != today else { return state }
        var fresh = HintState()
        fresh.day = today
        return fresh
    }
}
