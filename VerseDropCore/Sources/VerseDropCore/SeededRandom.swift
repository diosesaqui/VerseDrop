import Foundation

/// SplitMix64: small, fast and the same on every device, so every player gets
/// the same shuffle for the same puzzle.
public struct SeededRandom: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(seed: UInt64) {
        state = seed
    }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Mixes a few numbers into one seed.
    public static func seed(_ parts: Int...) -> UInt64 {
        var generator = SeededRandom(seed: 0x5645_5253_4544_524F) // "VERSEDRO"
        var value = generator.next()
        for part in parts {
            var mixer = SeededRandom(seed: value ^ UInt64(bitPattern: Int64(part)))
            value = mixer.next()
        }
        return value
    }
}

extension Array {
    /// Fisher-Yates shuffle that only depends on the generator, not on the
    /// standard library's shuffle algorithm, which may change between OS versions.
    public func seededShuffle(seed: UInt64) -> [Element] {
        var copy = self
        guard copy.count > 1 else { return copy }
        var generator = SeededRandom(seed: seed)
        for i in stride(from: copy.count - 1, to: 0, by: -1) {
            let j = Int(generator.next() % UInt64(i + 1))
            copy.swapAt(i, j)
        }
        return copy
    }
}
