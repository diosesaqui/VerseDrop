import Foundation

public enum PracticeRules {
    /// 5 tiles at level 1, one more every 4 levels, 14 from level 37 on.
    public static func tileTarget(level: Int) -> Int {
        min(14, 5 + (max(1, level) - 1) / 4)
    }

    /// Tile count divided by 3, rounded up, plus 1.
    public static func par(tiles: Int) -> Int {
        (tiles + 2) / 3 + 1
    }

    /// 3 stars at or under par, 2 within two drops of par, else 1.
    public static func stars(drops: Int, par: Int) -> Int {
        if drops <= par { return 3 }
        if drops <= par + 2 { return 2 }
        return 1
    }

    /// A verse fits a tile target when it has at least that many words, and
    /// no more than three words a tile, so tiles stay readable.
    public static func fits(wordCount: Int, tiles: Int) -> Bool {
        wordCount >= tiles && wordCount <= tiles * 3
    }

    public static func seed(level: Int, ref: VerseRef) -> UInt64 {
        SeededRandom.seed(2, level, ref.book, ref.chapter, ref.verse)
    }
}

/// Endless practice levels from the bundled Bible. Works offline and gives
/// every player the same level N.
public final class PracticeSource: @unchecked Sendable {
    /// Psalms, Proverbs, Isaiah, the Gospels, Acts and the letters.
    public static let poolBooks: [Int] = [19, 20, 23] + Array(40...65)

    private let bible: Bible
    private let curated: [VerseRef]
    private var tierCache: [Int: [VerseRef]] = [:]
    private var poolCache: [VerseRef]?
    private let lock = NSLock()

    /// - Parameter curated: popular verses tried first (the daily list works well).
    public init(bible: Bible, curated: [VerseRef]) {
        self.bible = bible
        self.curated = curated.filter { bible.isPlayable($0) }
    }

    private func pool() -> [VerseRef] {
        if let poolCache { return poolCache }
        let curatedKeys = Set(curated.map(\.key))
        let general = bible.playableRefs(inBooks: Self.poolBooks)
            .filter { !curatedKeys.contains($0.key) }
            .seededShuffle(seed: SeededRandom.seed(3))
        let result = curated.seededShuffle(seed: SeededRandom.seed(4)) + general
        poolCache = result
        return result
    }

    private func tier(_ tiles: Int) -> [VerseRef] {
        if let cached = tierCache[tiles] { return cached }
        let list = pool().filter { PracticeRules.fits(wordCount: bible.wordCount($0), tiles: tiles) }
        tierCache[tiles] = list
        return list
    }

    /// The verse for a practice level.
    public func ref(forLevel level: Int) -> VerseRef {
        lock.lock()
        defer { lock.unlock() }
        let level = max(1, level)
        let tiles = PracticeRules.tileTarget(level: level)
        let list = tier(tiles)
        guard !list.isEmpty else { return curated.first ?? VerseRef(book: 43, chapter: 3, verse: 16) }
        let firstLevelOfTier = (tiles - 5) * 4 + 1
        let indexInTier = level - firstLevelOfTier
        // Offset each tier so verses that fit several tiers don't repeat back to back.
        let offset = (tiles - 5) * 37
        return list[(indexInTier + offset) % list.count]
    }

    public func puzzle(forLevel level: Int) -> (ref: VerseRef, puzzle: Puzzle)? {
        let verse = self.ref(forLevel: level)
        return Self.puzzle(ref: verse, level: level, bible: bible)
    }

    /// A practice puzzle for any verse, sized for the level.
    public static func puzzle(ref: VerseRef, level: Int, bible: Bible) -> (ref: VerseRef, puzzle: Puzzle)? {
        guard bible.isPlayable(ref), let text = bible.text(ref) else { return nil }
        let tiles = Tokenizer.tiles(for: text, maxTiles: PracticeRules.tileTarget(level: level))
        return (ref, Puzzle(solution: tiles, seed: PracticeRules.seed(level: level, ref: ref)))
    }
}
