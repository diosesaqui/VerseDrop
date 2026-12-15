import Foundation

/// The result for one slot after a drop.
public enum Mark: String, Codable, Sendable {
    /// The tile is in its right slot. It locks.
    case correct
    /// The tile's right slot is one place away.
    case close
    /// The tile is further off.
    case off
}

public struct Tile: Identifiable, Hashable, Codable, Sendable {
    public let id: Int
    public let text: String

    public init(id: Int, text: String) {
        self.id = id
        self.text = text
    }
}

/// One verse puzzle: tiles go into slots, a drop checks the whole line.
/// Pure value type with no UI, so it runs headless in tests.
public struct Puzzle: Codable, Equatable, Sendable {
    /// Tile texts in verse order.
    public let solution: [String]
    /// All tiles. A tile's id is its index in `solution`.
    public let tiles: [Tile]
    /// Order the tray shows tiles in (tile ids).
    public let trayOrder: [Int]

    /// Tile id in each slot, nil when empty.
    public private(set) var slots: [Int?]
    /// Slots whose tile is confirmed right.
    public private(set) var locked: [Bool]
    /// The marks from the last drop for each slot, cleared when that slot changes.
    public private(set) var marks: [Mark?]
    /// Marks of every drop, oldest first.
    public private(set) var history: [[Mark]]
    public private(set) var hintsUsed: Int

    public init(solution: [String], seed: UInt64) {
        precondition(!solution.isEmpty, "a puzzle needs at least one tile")
        self.solution = solution
        tiles = solution.enumerated().map { Tile(id: $0.offset, text: $0.element) }
        var order = Array(0..<solution.count).seededShuffle(seed: seed)
        if solution.count > 1, order.map({ solution[$0] }) == solution {
            // Never hand out a tray that is already in verse order.
            order.append(order.removeFirst())
        }
        trayOrder = order
        slots = Array(repeating: nil, count: solution.count)
        locked = Array(repeating: false, count: solution.count)
        marks = Array(repeating: nil, count: solution.count)
        history = []
        hintsUsed = 0
    }

    public var slotCount: Int { solution.count }
    public var drops: Int { history.count }
    public var isSolved: Bool { locked.allSatisfy { $0 } }
    public var isFull: Bool { slots.allSatisfy { $0 != nil } }
    public var canDrop: Bool { isFull && !isSolved }

    /// Tiles not placed in any slot, in tray order.
    public var tray: [Tile] {
        let placed = Set(slots.compactMap { $0 })
        return trayOrder.filter { !placed.contains($0) }.map { tiles[$0] }
    }

    public func tile(inSlot slot: Int) -> Tile? {
        guard slots.indices.contains(slot), let id = slots[slot] else { return nil }
        return tiles[id]
    }

    public func slot(of tileID: Int) -> Int? {
        slots.firstIndex(of: tileID)
    }

    /// Puts a tray tile into the first open slot. Returns that slot.
    @discardableResult
    public mutating func place(tileID: Int) -> Int? {
        guard tiles.indices.contains(tileID), slot(of: tileID) == nil,
              let open = slots.indices.first(where: { slots[$0] == nil && !locked[$0] })
        else { return nil }
        slots[open] = tileID
        marks[open] = nil
        return open
    }

    /// Moves a tile into a slot. A tile already there swaps into the moved
    /// tile's old slot, or goes back to the tray. Locked slots never change.
    public mutating func place(tileID: Int, at target: Int) {
        guard tiles.indices.contains(tileID), slots.indices.contains(target), !locked[target] else { return }
        let from = slot(of: tileID)
        if let from, locked[from] { return }
        if from == target { return }
        let occupant = slots[target]
        slots[target] = tileID
        marks[target] = nil
        if let from {
            slots[from] = occupant
            marks[from] = nil
        }
    }

    /// Sends a placed tile back to the tray.
    public mutating func remove(fromSlot slot: Int) {
        guard slots.indices.contains(slot), !locked[slot] else { return }
        slots[slot] = nil
        marks[slot] = nil
    }

    /// Sends every unlocked tile back to the tray.
    public mutating func clearUnlocked() {
        for index in slots.indices where !locked[index] {
            slots[index] = nil
            marks[index] = nil
        }
    }

    /// Checks the full line. Tiles with the same text are interchangeable.
    @discardableResult
    public mutating func drop() -> [Mark]? {
        guard canDrop else { return nil }
        var result: [Mark] = []
        result.reserveCapacity(slotCount)
        for index in slots.indices {
            let text = tiles[slots[index]!].text
            let mark: Mark
            if text == solution[index] {
                mark = .correct
            } else if (index > 0 && solution[index - 1] == text)
                        || (index + 1 < slotCount && solution[index + 1] == text) {
                mark = .close
            } else {
                mark = .off
            }
            result.append(mark)
            marks[index] = mark
            if mark == .correct { locked[index] = true }
        }
        history.append(result)
        return result
    }

    /// Locks one more tile in its right slot: the leftmost slot not yet locked.
    /// Returns the slot it filled.
    @discardableResult
    public mutating func hint() -> Int? {
        guard let target = locked.firstIndex(of: false) else { return nil }
        let wanted = solution[target]
        if let current = slots[target], tiles[current].text == wanted {
            locked[target] = true
            marks[target] = .correct
            hintsUsed += 1
            return target
        }
        // A matching tile from the tray first, then from an unlocked slot.
        let lockedTiles = Set(slots.indices.filter { locked[$0] }.compactMap { slots[$0] })
        let candidates = tiles.filter { $0.text == wanted && !lockedTiles.contains($0.id) }
        guard let chosen = candidates.first(where: { slot(of: $0.id) == nil }) ?? candidates.first else { return nil }
        if let from = slot(of: chosen.id) {
            slots[from] = nil
            marks[from] = nil
        }
        slots[target] = chosen.id
        locked[target] = true
        marks[target] = .correct
        hintsUsed += 1
        return target
    }
}
