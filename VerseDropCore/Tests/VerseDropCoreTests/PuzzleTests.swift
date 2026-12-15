import XCTest
@testable import VerseDropCore

final class TokenizerTests: XCTestCase {
    func testWordsKeepPunctuation() {
        XCTAssertEqual(Tokenizer.words("Jesus wept.  Then, peace."), ["Jesus", "wept.", "Then,", "peace."])
    }

    func testShortVerseIsOneTilePerWord() {
        XCTAssertEqual(Tokenizer.tiles(for: "Be still, and know", maxTiles: 6), ["Be", "still,", "and", "know"])
    }

    func testLongVerseJoinsWordsEvenly() {
        let tiles = Tokenizer.tiles(for: "a b c d e f g h i j", maxTiles: 4)
        XCTAssertEqual(tiles, ["a b c", "d e f", "g h", "i j"])
    }

    func testTilesKeepEveryWordInOrder() {
        let text = "For God so loved the world, that he gave his only begotten Son"
        for limit in 1...14 {
            let tiles = Tokenizer.tiles(for: text, maxTiles: limit)
            XCTAssertLessThanOrEqual(tiles.count, limit)
            XCTAssertEqual(tiles.joined(separator: " "), text)
        }
    }
}

final class PuzzleTests: XCTestCase {
    private let verse = ["The", "LORD", "is", "my", "shepherd;"]

    private func solvedOrder(_ puzzle: Puzzle) -> [Int] {
        // Tile ids are their verse positions.
        Array(0..<puzzle.slotCount)
    }

    func testTrayStartsShuffledAndFull() {
        let puzzle = Puzzle(solution: verse, seed: 42)
        XCTAssertEqual(puzzle.tray.count, verse.count)
        XCTAssertNotEqual(puzzle.tray.map(\.text), verse)
        XCTAssertFalse(puzzle.isFull)
        XCTAssertEqual(puzzle.drops, 0)
    }

    func testSameSeedSameShuffle() {
        XCTAssertEqual(Puzzle(solution: verse, seed: 7).trayOrder, Puzzle(solution: verse, seed: 7).trayOrder)
    }

    func testPlaceFillsNextOpenSlot() {
        var puzzle = Puzzle(solution: verse, seed: 1)
        let first = puzzle.tray[0]
        XCTAssertEqual(puzzle.place(tileID: first.id), 0)
        XCTAssertEqual(puzzle.tile(inSlot: 0), first)
        XCTAssertEqual(puzzle.tray.count, verse.count - 1)
        XCTAssertNil(puzzle.place(tileID: first.id), "a placed tile can't be placed twice")
    }

    func testDropNeedsAFullLine() {
        var puzzle = Puzzle(solution: verse, seed: 1)
        puzzle.place(tileID: 0)
        XCTAssertNil(puzzle.drop())
        XCTAssertEqual(puzzle.drops, 0)
    }

    func testDropMarksCorrectCloseAndOff() {
        var puzzle = Puzzle(solution: verse, seed: 1)
        // Line: LORD The is shepherd; my
        for id in [1, 0, 2, 4, 3] { puzzle.place(tileID: id) }
        let marks = puzzle.drop()
        XCTAssertEqual(marks, [.close, .close, .correct, .close, .close])
        XCTAssertEqual(puzzle.locked, [false, false, true, false, false])
        XCTAssertFalse(puzzle.isSolved)

        // Off: "shepherd;" two places away.
        var other = Puzzle(solution: verse, seed: 1)
        for id in [4, 1, 2, 3, 0] { other.place(tileID: id) }
        XCTAssertEqual(other.drop(), [.off, .correct, .correct, .correct, .off])
    }

    func testSolvingTakesDropsAndLocksTiles() {
        var puzzle = Puzzle(solution: verse, seed: 1)
        for id in [1, 0, 2, 4, 3] { puzzle.place(tileID: id) }
        puzzle.drop()
        // Fix the line by swapping.
        puzzle.place(tileID: 0, at: 0)
        puzzle.place(tileID: 3, at: 3)
        XCTAssertEqual(puzzle.slots, [0, 1, 2, 3, 4])
        XCTAssertEqual(puzzle.drop(), [.correct, .correct, .correct, .correct, .correct])
        XCTAssertTrue(puzzle.isSolved)
        XCTAssertEqual(puzzle.drops, 2)
        XCTAssertFalse(puzzle.canDrop)
        XCTAssertEqual(puzzle.history.count, 2)
    }

    func testLockedSlotsNeverMove() {
        var puzzle = Puzzle(solution: verse, seed: 1)
        for id in [1, 0, 2, 4, 3] { puzzle.place(tileID: id) }
        puzzle.drop()
        puzzle.place(tileID: 1, at: 2)
        XCTAssertEqual(puzzle.slots[2], 2, "slot 2 is locked")
        puzzle.place(tileID: 2, at: 0)
        XCTAssertEqual(puzzle.slots[2], 2, "a locked tile can't leave")
        puzzle.remove(fromSlot: 2)
        XCTAssertEqual(puzzle.slots[2], 2)
    }

    func testMovingOntoAFilledSlotSwaps() {
        var puzzle = Puzzle(solution: verse, seed: 1)
        for id in [1, 0] { puzzle.place(tileID: id) }
        puzzle.place(tileID: 0, at: 0)
        XCTAssertEqual(Array(puzzle.slots.prefix(2)), [0, 1])
    }

    func testMovingFromTrayOntoFilledSlotSendsOccupantBack() {
        var puzzle = Puzzle(solution: verse, seed: 1)
        puzzle.place(tileID: 3)
        puzzle.place(tileID: 0, at: 0)
        XCTAssertEqual(puzzle.slots[0], 0)
        XCTAssertTrue(puzzle.tray.contains { $0.id == 3 })
    }

    func testDuplicateWordsAreInterchangeable() {
        let words = ["and", "God", "and", "man"]
        var puzzle = Puzzle(solution: words, seed: 3)
        // Tile 2 ("and") in slot 0 and tile 0 ("and") in slot 2.
        for id in [2, 1, 0, 3] { puzzle.place(tileID: id) }
        XCTAssertEqual(puzzle.drop(), [.correct, .correct, .correct, .correct])
        XCTAssertTrue(puzzle.isSolved)
    }

    func testHintLocksLeftmostOpenSlot() {
        var puzzle = Puzzle(solution: verse, seed: 1)
        XCTAssertEqual(puzzle.hint(), 0)
        XCTAssertEqual(puzzle.slots[0], 0)
        XCTAssertTrue(puzzle.locked[0])
        XCTAssertEqual(puzzle.hintsUsed, 1)

        // A hint can take a tile out of another slot.
        puzzle.place(tileID: 1, at: 3)
        XCTAssertEqual(puzzle.hint(), 1)
        XCTAssertEqual(puzzle.slots[1], 1)
        XCTAssertNil(puzzle.slots[3])
    }

    func testHintsCanFinishThePuzzle() {
        var puzzle = Puzzle(solution: verse, seed: 1)
        for _ in verse { puzzle.hint() }
        XCTAssertTrue(puzzle.isSolved)
        XCTAssertNil(puzzle.hint())
        XCTAssertEqual(puzzle.hintsUsed, verse.count)
    }

    func testClearUnlockedKeepsGreens() {
        var puzzle = Puzzle(solution: verse, seed: 1)
        for id in [1, 0, 2, 4, 3] { puzzle.place(tileID: id) }
        puzzle.drop()
        puzzle.clearUnlocked()
        XCTAssertEqual(puzzle.slots, [nil, nil, 2, nil, nil])
        XCTAssertEqual(puzzle.tray.count, 4)
    }

    func testPuzzleRoundTripsThroughJSON() throws {
        var puzzle = Puzzle(solution: verse, seed: 9)
        puzzle.place(tileID: puzzle.tray[0].id)
        let data = try JSONEncoder().encode(puzzle)
        XCTAssertEqual(try JSONDecoder().decode(Puzzle.self, from: data), puzzle)
    }
}
