import Foundation

public enum Tokenizer {
    /// Splits verse text at whitespace, keeping punctuation on its word.
    public static func words(_ text: String) -> [String] {
        text.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    /// Cuts a verse into at most `maxTiles` tiles. When the verse has more words
    /// than that, neighbouring words are joined so chunk sizes differ by at most one,
    /// with the longer chunks first.
    public static func tiles(for text: String, maxTiles: Int) -> [String] {
        let all = words(text)
        guard maxTiles > 0, all.count > maxTiles else { return all }
        let base = all.count / maxTiles
        let extra = all.count % maxTiles
        var result: [String] = []
        result.reserveCapacity(maxTiles)
        var index = 0
        for chunk in 0..<maxTiles {
            let size = base + (chunk < extra ? 1 : 0)
            result.append(all[index..<(index + size)].joined(separator: " "))
            index += size
        }
        return result
    }
}
