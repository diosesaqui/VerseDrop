import Foundation

/// A themed set of verses chosen by Claude through the Verse Drop Worker.
/// Claude only supplies references and clues; verse text always comes from
/// the bundled Bible, and anything that doesn't check out is dropped.
public struct ThemePack: Codable, Equatable, Sendable {
    public struct Item: Codable, Equatable, Sendable {
        public let reference: String
        public let clue: String?

        public init(reference: String, clue: String?) {
            self.reference = reference
            self.clue = clue
        }
    }

    public let theme: String
    public let title: String
    public let items: [Item]

    public init(theme: String, title: String, items: [Item]) {
        self.theme = theme
        self.title = title
        self.items = items
    }
}

public struct ValidatedPack: Equatable, Sendable {
    public struct Entry: Equatable, Sendable {
        public let ref: VerseRef
        public let clue: String?
    }

    public let theme: String
    public let title: String
    public let entries: [Entry]
    /// References that were missing, duplicated or not playable.
    public let droppedCount: Int
}

public enum ThemePackValidator {
    public static let maxClueLength = 140
    public static let maxEntries = 25

    public static func validate(_ pack: ThemePack, bible: Bible) -> ValidatedPack {
        var seen = Set<String>()
        var entries: [ValidatedPack.Entry] = []
        var dropped = 0
        for item in pack.items {
            guard entries.count < maxEntries,
                  let ref = VerseRef.parse(item.reference),
                  bible.isPlayable(ref),
                  let text = bible.text(ref),
                  Tokenizer.words(text).count >= 5,
                  !seen.contains(ref.key)
            else {
                dropped += 1
                continue
            }
            seen.insert(ref.key)
            entries.append(.init(ref: ref, clue: cleanClue(item.clue, verseText: text)))
        }
        let title = pack.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return ValidatedPack(
            theme: pack.theme,
            title: title.isEmpty ? pack.theme : String(title.prefix(40)),
            entries: entries,
            droppedCount: dropped
        )
    }

    /// Drops a clue that is empty, too long, or quotes four or more words of the
    /// verse in a row, since a clue must never stand in for Scripture.
    public static func cleanClue(_ clue: String?, verseText: String) -> String? {
        guard let clue = clue?.trimmingCharacters(in: .whitespacesAndNewlines),
              !clue.isEmpty, clue.count <= maxClueLength
        else { return nil }
        let verseWords = normalizedWords(verseText)
        let clueWords = normalizedWords(clue)
        guard verseWords.count >= 4, clueWords.count >= 4 else { return clue }
        var verseRuns = Set<String>()
        for i in 0...(verseWords.count - 4) {
            verseRuns.insert(verseWords[i..<(i + 4)].joined(separator: " "))
        }
        for i in 0...(clueWords.count - 4) where verseRuns.contains(clueWords[i..<(i + 4)].joined(separator: " ")) {
            return nil
        }
        return clue
    }

    private static func normalizedWords(_ text: String) -> [String] {
        text.lowercased()
            .components(separatedBy: CharacterSet.letters.inverted)
            .filter { !$0.isEmpty }
    }
}
