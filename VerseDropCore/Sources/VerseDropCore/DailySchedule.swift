import Foundation

/// Picks the Daily Drop. Everyone on the same local date gets the same verse
/// and the same shuffle, with no server needed.
public struct DailySchedule: Sendable {
    /// Day 1 is January 1, 2027.
    public static let launchDate = DateComponents(year: 2027, month: 1, day: 1)
    /// Daily verses have at most this many tiles.
    public static let maxTiles = 12

    public let refs: [VerseRef]

    public init(refs: [VerseRef]) {
        precondition(!refs.isEmpty, "the daily schedule needs at least one verse")
        self.refs = refs
    }

    /// Loads the schedule bundled with the package.
    public static func bundled() throws -> DailySchedule {
        guard let url = Bundle.module.url(forResource: "daily", withExtension: "json") else {
            throw BibleError.missingResource("daily.json")
        }
        let refs = try JSONDecoder().decode([VerseRef].self, from: Data(contentsOf: url))
        return DailySchedule(refs: refs)
    }

    /// The puzzle number for a date in the player's own calendar. Dates before
    /// launch count as day 1, so test builds always have a puzzle.
    public static func dayNumber(for date: Date, calendar: Calendar = .current) -> Int {
        guard let launch = calendar.date(from: launchDate) else { return 1 }
        let from = calendar.startOfDay(for: launch)
        let to = calendar.startOfDay(for: date)
        let days = calendar.dateComponents([.day], from: from, to: to).day ?? 0
        return max(1, days + 1)
    }

    public func ref(forDay day: Int) -> VerseRef {
        let index = (max(1, day) - 1) % refs.count
        return refs[index]
    }

    /// The same seed for every player on that day.
    public static func seed(forDay day: Int) -> UInt64 {
        SeededRandom.seed(1, day)
    }

    /// Builds the day's puzzle from the bundled Bible.
    public func puzzle(forDay day: Int, bible: Bible) -> (ref: VerseRef, puzzle: Puzzle)? {
        let verse = self.ref(forDay: day)
        guard let text = bible.text(verse) else { return nil }
        let tiles = Tokenizer.tiles(for: text, maxTiles: Self.maxTiles)
        return (verse, Puzzle(solution: tiles, seed: Self.seed(forDay: day)))
    }
}
