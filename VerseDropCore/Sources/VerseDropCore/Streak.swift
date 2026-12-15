import Foundation

/// Daily streak with freezes and a rewarded-ad repair. Days are Daily Drop
/// day numbers, so the logic never touches dates or time zones.
public struct StreakState: Codable, Equatable, Sendable {
    public var current: Int = 0
    public var best: Int = 0
    public var lastSolvedDay: Int?
    public var freezes: Int = 1
    public var lastRepairDay: Int?
    /// Set when the streak broke by one day and can still be repaired today.
    public var repairableStreak: Int?
    public var repairableOnDay: Int?

    public init() {}
}

public enum StreakEvent: Equatable, Sendable {
    case none
    case freezesUsed(Int)
    /// The streak ended. `repairable` is true when one ad (or Remove Ads) can bring it back today.
    case broken(previous: Int, repairable: Bool)
}

public enum StreakRules {
    public static let maxFreezes = 2
    public static let freezeEvery = 7
    public static let repairCooldownDays = 7

    /// Call when the app opens or the day changes.
    @discardableResult
    public static func refresh(_ state: inout StreakState, today: Int) -> StreakEvent {
        if let day = state.repairableOnDay, day != today {
            state.repairableStreak = nil
            state.repairableOnDay = nil
        }
        guard let last = state.lastSolvedDay, state.current > 0 else { return .none }
        let missed = today - last - 1
        guard missed > 0 else { return .none }
        if missed <= state.freezes {
            state.freezes -= missed
            state.lastSolvedDay = today - 1
            return .freezesUsed(missed)
        }
        let uncovered = missed - state.freezes
        let previous = state.current
        state.freezes = 0
        state.current = 0
        let repairable = uncovered == 1 && repairAllowed(state, today: today)
        if repairable {
            state.repairableStreak = previous
            state.repairableOnDay = today
        }
        return .broken(previous: previous, repairable: repairable)
    }

    public static func repairAllowed(_ state: StreakState, today: Int) -> Bool {
        guard let last = state.lastRepairDay else { return true }
        return today - last >= repairCooldownDays
    }

    public static func canRepair(_ state: StreakState, today: Int) -> Bool {
        state.repairableOnDay == today && state.repairableStreak != nil
    }

    /// Brings back a streak that broke by one day.
    public static func repair(_ state: inout StreakState, today: Int) {
        guard canRepair(state, today: today), let previous = state.repairableStreak else { return }
        state.current = previous
        state.lastSolvedDay = today - 1
        state.lastRepairDay = today
        state.repairableStreak = nil
        state.repairableOnDay = nil
    }

    /// Call when the Daily Drop is solved.
    public static func recordSolve(_ state: inout StreakState, day: Int) {
        guard state.lastSolvedDay != day else { return }
        if let last = state.lastSolvedDay, last == day - 1, state.current > 0 {
            state.current += 1
        } else {
            state.current = 1
        }
        state.lastSolvedDay = day
        state.best = max(state.best, state.current)
        state.repairableStreak = nil
        state.repairableOnDay = nil
        if state.current % freezeEvery == 0 {
            state.freezes = min(maxFreezes, state.freezes + 1)
        }
    }
}
