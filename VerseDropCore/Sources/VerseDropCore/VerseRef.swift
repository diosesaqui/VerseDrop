import Foundation

/// A single Bible verse location. `book` is 1...66 in Protestant canon order.
public struct VerseRef: Hashable, Codable, Sendable, CustomStringConvertible {
    public let book: Int
    public let chapter: Int
    public let verse: Int

    public init(book: Int, chapter: Int, verse: Int) {
        self.book = book
        self.chapter = chapter
        self.verse = verse
    }

    /// Stable key, for example "43:3:16".
    public var key: String { "\(book):\(chapter):\(verse)" }

    /// Reader-facing reference, for example "John 3:16" or "Psalm 23:1".
    public var description: String {
        "\(BookNames.display(book: book)) \(chapter):\(verse)"
    }

    /// Parses "John 3:16", "Psalm 23:1", "1 Corinthians 13:4" and common variants.
    /// Returns nil for anything it can't read; it never guesses.
    public static func parse(_ string: String) -> VerseRef? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let lastSpace = trimmed.lastIndex(of: " ") else { return nil }
        let namePart = String(trimmed[..<lastSpace])
        let numberPart = trimmed[trimmed.index(after: lastSpace)...]
        let pieces = numberPart.split(separator: ":")
        guard pieces.count == 2,
              let chapter = Int(pieces[0]), let verse = Int(pieces[1]),
              chapter > 0, verse > 0,
              let book = BookNames.number(for: namePart)
        else { return nil }
        return VerseRef(book: book, chapter: chapter, verse: verse)
    }
}

public enum BookNames {
    /// Names as they appear in the bundled Bible file.
    public static let all: [String] = [
        "Genesis", "Exodus", "Leviticus", "Numbers", "Deuteronomy", "Joshua", "Judges", "Ruth",
        "1 Samuel", "2 Samuel", "1 Kings", "2 Kings", "1 Chronicles", "2 Chronicles", "Ezra",
        "Nehemiah", "Esther", "Job", "Psalms", "Proverbs", "Ecclesiastes", "Song of Solomon",
        "Isaiah", "Jeremiah", "Lamentations", "Ezekiel", "Daniel", "Hosea", "Joel", "Amos",
        "Obadiah", "Jonah", "Micah", "Nahum", "Habakkuk", "Zephaniah", "Haggai", "Zechariah",
        "Malachi", "Matthew", "Mark", "Luke", "John", "Acts", "Romans", "1 Corinthians",
        "2 Corinthians", "Galatians", "Ephesians", "Philippians", "Colossians", "1 Thessalonians",
        "2 Thessalonians", "1 Timothy", "2 Timothy", "Titus", "Philemon", "Hebrews", "James",
        "1 Peter", "2 Peter", "1 John", "2 John", "3 John", "Jude", "Revelation",
    ]

    private static let aliases: [String: Int] = {
        var map: [String: Int] = [:]
        for (index, name) in all.enumerated() {
            map[normalize(name)] = index + 1
        }
        map["psalm"] = 19
        map["song of songs"] = 22
        map["songs"] = 22
        map["revelations"] = 66
        map["revelation of john"] = 66
        for (roman, arabic) in [("i ", "1 "), ("ii ", "2 "), ("iii ", "3 ")] {
            for (index, name) in all.enumerated() where name.hasPrefix(arabic) {
                map[normalize(roman + name.dropFirst(2))] = index + 1
            }
        }
        return map
    }()

    private static func normalize(_ name: String) -> String {
        name.lowercased()
            .replacingOccurrences(of: ".", with: "")
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    /// Book number 1...66, or nil.
    public static func number(for name: String) -> Int? {
        aliases[normalize(name)]
    }

    /// Display name. A single psalm reads "Psalm".
    public static func display(book: Int) -> String {
        guard (1...all.count).contains(book) else { return "?" }
        return book == 19 ? "Psalm" : all[book - 1]
    }
}
