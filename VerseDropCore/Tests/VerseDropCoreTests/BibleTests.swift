import XCTest
@testable import VerseDropCore

final class BibleTests: XCTestCase {
    static let bible = try! Bible.bundled()

    func testBundledBibleLoads() {
        let bible = Self.bible
        XCTAssertEqual(bible.translation, "KJV")
        XCTAssertEqual(bible.bookCount, 66)
        XCTAssertEqual(bible.chapterCount(book: 19), 150)
        XCTAssertEqual(bible.verseCount(book: 43, chapter: 3), 36)
    }

    func testKnownVerseText() {
        XCTAssertEqual(
            Self.bible.text(VerseRef(book: 43, chapter: 3, verse: 16)),
            "For God so loved the world, that he gave his only begotten Son, that whosoever believeth in him should not perish, but have everlasting life."
        )
        XCTAssertEqual(Self.bible.text(VerseRef(book: 19, chapter: 23, verse: 1)), "The LORD is my shepherd; I shall not want.")
    }

    func testMissingVersesReturnNil() {
        XCTAssertNil(Self.bible.text(VerseRef(book: 43, chapter: 3, verse: 99)))
        XCTAssertNil(Self.bible.text(VerseRef(book: 67, chapter: 1, verse: 1)))
        XCTAssertNil(Self.bible.text(VerseRef(book: 1, chapter: 0, verse: 1)))
        XCTAssertFalse(Self.bible.isPlayable(VerseRef(book: 43, chapter: 22, verse: 1)))
    }

    func testVersesWhereSourcesDisagreeAreNotPlayable() {
        // Exodus 6:2 carries a margin note in one source copy.
        XCTAssertFalse(Self.bible.isPlayable(VerseRef(book: 2, chapter: 6, verse: 2)))
        XCTAssertTrue(Self.bible.isPlayable(VerseRef(book: 43, chapter: 3, verse: 16)))
    }

    func testParseReferences() {
        XCTAssertEqual(VerseRef.parse("John 3:16"), VerseRef(book: 43, chapter: 3, verse: 16))
        XCTAssertEqual(VerseRef.parse("Psalm 23:1"), VerseRef(book: 19, chapter: 23, verse: 1))
        XCTAssertEqual(VerseRef.parse("Psalms 23:1"), VerseRef(book: 19, chapter: 23, verse: 1))
        XCTAssertEqual(VerseRef.parse("1 Corinthians 13:4"), VerseRef(book: 46, chapter: 13, verse: 4))
        XCTAssertEqual(VerseRef.parse("I John 1:9"), VerseRef(book: 62, chapter: 1, verse: 9))
        XCTAssertEqual(VerseRef.parse("Song of Songs 2:4"), VerseRef(book: 22, chapter: 2, verse: 4))
        XCTAssertEqual(VerseRef.parse("  romans  8:28 "), VerseRef(book: 45, chapter: 8, verse: 28))
        XCTAssertNil(VerseRef.parse("Hezekiah 1:1"))
        XCTAssertNil(VerseRef.parse("John 3"))
        XCTAssertNil(VerseRef.parse("John 3:0"))
        XCTAssertNil(VerseRef.parse(""))
    }

    func testDisplayNames() {
        XCTAssertEqual(VerseRef(book: 19, chapter: 46, verse: 10).description, "Psalm 46:10")
        XCTAssertEqual(VerseRef(book: 46, chapter: 13, verse: 4).description, "1 Corinthians 13:4")
    }

    func testPlayableRefsSkipExcluded() {
        let refs = Self.bible.playableRefs(inBooks: [2])
        XCTAssertFalse(refs.contains(VerseRef(book: 2, chapter: 6, verse: 2)))
        XCTAssertTrue(refs.contains(VerseRef(book: 2, chapter: 14, verse: 14)))
    }
}

final class DailyScheduleTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    func testDayNumbers() {
        XCTAssertEqual(DailySchedule.dayNumber(for: date(2027, 1, 1), calendar: calendar), 1)
        XCTAssertEqual(DailySchedule.dayNumber(for: date(2027, 1, 2, hour: 0), calendar: calendar), 2)
        XCTAssertEqual(DailySchedule.dayNumber(for: date(2027, 1, 2, hour: 23), calendar: calendar), 2)
        XCTAssertEqual(DailySchedule.dayNumber(for: date(2027, 2, 1), calendar: calendar), 32)
        XCTAssertEqual(DailySchedule.dayNumber(for: date(2026, 12, 15), calendar: calendar), 1, "test builds before launch play day 1")
    }

    func testEveryDailyVerseIsPlayableAndSized() throws {
        let bible = BibleTests.bible
        let schedule = try DailySchedule.bundled()
        XCTAssertGreaterThanOrEqual(schedule.refs.count, 100)
        XCTAssertEqual(Set(schedule.refs.map(\.key)).count, schedule.refs.count, "no repeats")
        for day in 1...schedule.refs.count {
            guard let daily = schedule.puzzle(forDay: day, bible: bible) else {
                return XCTFail("day \(day) has no puzzle")
            }
            XCTAssertTrue(bible.isPlayable(daily.ref), "\(daily.ref)")
            XCTAssertTrue((5...DailySchedule.maxTiles).contains(daily.puzzle.slotCount), "\(daily.ref)")
        }
    }

    func testSameDaySamePuzzleForEveryone() throws {
        let bible = BibleTests.bible
        let a = try DailySchedule.bundled().puzzle(forDay: 12, bible: bible)!
        let b = try DailySchedule.bundled().puzzle(forDay: 12, bible: bible)!
        XCTAssertEqual(a.ref, b.ref)
        XCTAssertEqual(a.puzzle, b.puzzle)
    }

    func testScheduleLoops() throws {
        let schedule = try DailySchedule.bundled()
        XCTAssertEqual(schedule.ref(forDay: 1), schedule.ref(forDay: schedule.refs.count + 1))
    }
}
