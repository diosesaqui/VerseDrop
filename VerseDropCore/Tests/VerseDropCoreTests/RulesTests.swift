import XCTest
@testable import VerseDropCore

final class PracticeTests: XCTestCase {
    func testTileTargetsGrow() {
        XCTAssertEqual(PracticeRules.tileTarget(level: 1), 5)
        XCTAssertEqual(PracticeRules.tileTarget(level: 4), 5)
        XCTAssertEqual(PracticeRules.tileTarget(level: 5), 6)
        XCTAssertEqual(PracticeRules.tileTarget(level: 37), 14)
        XCTAssertEqual(PracticeRules.tileTarget(level: 500), 14)
    }

    func testParAndStars() {
        XCTAssertEqual(PracticeRules.par(tiles: 5), 3)
        XCTAssertEqual(PracticeRules.par(tiles: 6), 3)
        XCTAssertEqual(PracticeRules.par(tiles: 14), 6)
        XCTAssertEqual(PracticeRules.stars(drops: 3, par: 3), 3)
        XCTAssertEqual(PracticeRules.stars(drops: 5, par: 3), 2)
        XCTAssertEqual(PracticeRules.stars(drops: 6, par: 3), 1)
    }

    func testLevelsArePlayableSizedAndStable() {
        let bible = BibleTests.bible
        let curated = try! DailySchedule.bundled().refs
        let source = PracticeSource(bible: bible, curated: curated)
        let again = PracticeSource(bible: bible, curated: curated)
        for level in 1...80 {
            guard let practice = source.puzzle(forLevel: level) else { return XCTFail("level \(level)") }
            XCTAssertTrue(bible.isPlayable(practice.ref))
            XCTAssertEqual(practice.puzzle.slotCount, PracticeRules.tileTarget(level: level), "level \(level)")
            XCTAssertEqual(again.ref(forLevel: level), practice.ref, "every player gets the same level")
        }
    }

    func testLevelsInOneTierDontRepeat() {
        let source = PracticeSource(bible: BibleTests.bible, curated: try! DailySchedule.bundled().refs)
        let refs = (37...200).map { source.ref(forLevel: $0) }
        XCTAssertEqual(Set(refs.map(\.key)).count, refs.count)
    }
}

final class StreakTests: XCTestCase {
    func testConsecutiveDaysBuildAStreak() {
        var state = StreakState()
        for day in 1...3 {
            XCTAssertEqual(StreakRules.refresh(&state, today: day), .none)
            StreakRules.recordSolve(&state, day: day)
        }
        XCTAssertEqual(state.current, 3)
        XCTAssertEqual(state.best, 3)
        StreakRules.recordSolve(&state, day: 3)
        XCTAssertEqual(state.current, 3, "solving twice in a day counts once")
    }

    func testFreezeCoversAMissedDay() {
        var state = StreakState()
        StreakRules.recordSolve(&state, day: 1)
        StreakRules.recordSolve(&state, day: 2)
        XCTAssertEqual(StreakRules.refresh(&state, today: 4), .freezesUsed(1))
        XCTAssertEqual(state.freezes, 0)
        StreakRules.recordSolve(&state, day: 4)
        XCTAssertEqual(state.current, 3)
    }

    func testFreezesAreEarnedAndCapped() {
        var state = StreakState()
        for day in 1...21 { StreakRules.recordSolve(&state, day: day) }
        XCTAssertEqual(state.freezes, StreakRules.maxFreezes)
    }

    func testOneUncoveredDayCanBeRepaired() {
        var state = StreakState()
        state.freezes = 0
        for day in 1...5 { StreakRules.recordSolve(&state, day: day) }
        XCTAssertEqual(StreakRules.refresh(&state, today: 7), .broken(previous: 5, repairable: true))
        XCTAssertEqual(state.current, 0)
        XCTAssertTrue(StreakRules.canRepair(state, today: 7))
        StreakRules.repair(&state, today: 7)
        StreakRules.recordSolve(&state, day: 7)
        XCTAssertEqual(state.current, 6)
    }

    func testRepairOnlyOnceAWeek() {
        var state = StreakState()
        state.freezes = 0
        for day in 1...5 { StreakRules.recordSolve(&state, day: day) }
        StreakRules.refresh(&state, today: 7)
        StreakRules.repair(&state, today: 7)
        StreakRules.recordSolve(&state, day: 7)
        StreakRules.recordSolve(&state, day: 8)
        state.freezes = 0
        XCTAssertEqual(StreakRules.refresh(&state, today: 10), .broken(previous: 7, repairable: false))
        XCTAssertFalse(StreakRules.canRepair(state, today: 10))
    }

    func testLongGapResetsWithoutRepair() {
        var state = StreakState()
        StreakRules.recordSolve(&state, day: 1)
        XCTAssertEqual(StreakRules.refresh(&state, today: 6), .broken(previous: 1, repairable: false))
        StreakRules.recordSolve(&state, day: 6)
        XCTAssertEqual(state.current, 1)
        XCTAssertEqual(state.best, 1)
    }

    func testRepairOfferExpiresNextDay() {
        var state = StreakState()
        state.freezes = 0
        for day in 1...3 { StreakRules.recordSolve(&state, day: day) }
        StreakRules.refresh(&state, today: 5)
        XCTAssertTrue(StreakRules.canRepair(state, today: 5))
        StreakRules.refresh(&state, today: 6)
        XCTAssertFalse(StreakRules.canRepair(state, today: 6))
    }
}

final class HintAndAdTests: XCTestCase {
    func testHintAllowanceResetsDaily() {
        var state = HintState()
        XCTAssertEqual(HintRules.availability(state, today: 1, removeAds: false), .free(remaining: 2))
        HintRules.useFree(&state, today: 1)
        HintRules.useFree(&state, today: 1)
        XCTAssertEqual(HintRules.availability(state, today: 1, removeAds: false), .rewarded(remaining: 5))
        for _ in 0..<5 { HintRules.useRewarded(&state, today: 1) }
        XCTAssertEqual(HintRules.availability(state, today: 1, removeAds: false), .none)
        XCTAssertEqual(HintRules.availability(state, today: 2, removeAds: false), .free(remaining: 2))
        XCTAssertEqual(HintRules.availability(HintState(), today: 2, removeAds: true), .free(remaining: 3))
    }

    func testNoInterstitialsInFirstFiveLevels() {
        var state = AdState()
        let now = Date(timeIntervalSince1970: 1_000_000)
        for _ in 1...5 {
            AdPolicy.recordPracticeLevelCompleted(&state)
            XCTAssertFalse(AdPolicy.shouldShowInterstitial(state, now: now, removeAds: false))
        }
        AdPolicy.recordPracticeLevelCompleted(&state)
        XCTAssertTrue(AdPolicy.shouldShowInterstitial(state, now: now, removeAds: false))
        XCTAssertFalse(AdPolicy.shouldShowInterstitial(state, now: now, removeAds: true))
    }

    func testInterstitialEveryThreeLevelsAndThreeMinutes() {
        var state = AdState()
        var now = Date(timeIntervalSince1970: 1_000_000)
        for _ in 1...6 { AdPolicy.recordPracticeLevelCompleted(&state) }
        AdPolicy.recordInterstitialShown(&state, now: now)
        for _ in 1...2 { AdPolicy.recordPracticeLevelCompleted(&state) }
        XCTAssertFalse(AdPolicy.shouldShowInterstitial(state, now: now.addingTimeInterval(600), removeAds: false))
        AdPolicy.recordPracticeLevelCompleted(&state)
        XCTAssertFalse(AdPolicy.shouldShowInterstitial(state, now: now.addingTimeInterval(60), removeAds: false), "3-minute gap")
        now = now.addingTimeInterval(181)
        XCTAssertTrue(AdPolicy.shouldShowInterstitial(state, now: now, removeAds: false))
        AdPolicy.recordRewardedShown(&state, now: now)
        XCTAssertFalse(AdPolicy.shouldShowInterstitial(state, now: now.addingTimeInterval(10), removeAds: false), "rewarded resets the timer")
    }

    func testTrackingAskedRightBeforeFirstAd() {
        var state = AdState()
        for _ in 1...4 { AdPolicy.recordPracticeLevelCompleted(&state) }
        XCTAssertFalse(AdPolicy.shouldAskForTracking(state, removeAds: false))
        AdPolicy.recordPracticeLevelCompleted(&state)
        XCTAssertTrue(AdPolicy.shouldAskForTracking(state, removeAds: false))
        XCTAssertFalse(AdPolicy.shouldAskForTracking(state, removeAds: true))
    }
}

final class ShareAndPackTests: XCTestCase {
    func testShareTextHasNoVerse() {
        let text = ShareText.daily(day: 12, drops: 2, streak: 9, hintsUsed: 0,
                                   history: [[.close, .off, .correct], [.correct, .correct, .correct]])
        XCTAssertEqual(text, "Verse Drop #12  2 drops  \u{1F525} 9\n\u{1F7E8}\u{2B1C}\u{1F7E9}\n\u{1F7E9}\u{1F7E9}\u{1F7E9}")
        XCTAssertTrue(ShareText.daily(day: 1, drops: 1, streak: 0, hintsUsed: 1, history: [[.correct]]).contains("\u{1F4A1}"))
        XCTAssertTrue(ShareText.daily(day: 1, drops: 1, streak: 0, hintsUsed: 0, history: [[.correct]]).hasPrefix("Verse Drop #1  1 drop\n"))
    }

    func testPackDropsBadReferencesAndQuotingClues() {
        let pack = ThemePack(theme: "peace", title: "Peace in the storm", items: [
            .init(reference: "John 14:27", clue: "Jesus speaks to his friends the night before the cross."),
            .init(reference: "John 14:27", clue: "duplicate"),
            .init(reference: "Hezekiah 3:1", clue: "not a book"),
            .init(reference: "Exodus 6:2", clue: "sources differ"),
            .init(reference: "Philippians 4:7", clue: "Paul says the peace of God passeth all understanding."),
            .init(reference: "Psalm 4:8", clue: nil),
        ])
        let result = ThemePackValidator.validate(pack, bible: BibleTests.bible)
        XCTAssertEqual(result.entries.map(\.ref), [
            VerseRef(book: 43, chapter: 14, verse: 27),
            VerseRef(book: 50, chapter: 4, verse: 7),
            VerseRef(book: 19, chapter: 4, verse: 8),
        ])
        XCTAssertEqual(result.droppedCount, 3)
        XCTAssertNotNil(result.entries[0].clue)
        XCTAssertNil(result.entries[1].clue, "a clue that quotes the verse is removed")
        XCTAssertEqual(result.title, "Peace in the storm")
    }
}
