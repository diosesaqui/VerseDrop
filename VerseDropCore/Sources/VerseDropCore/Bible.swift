import Foundation

public enum BibleError: Error, Equatable {
    case missingResource(String)
    case badFormat
}

/// The bundled King James Version. Verse text only ever comes from here.
public final class Bible: @unchecked Sendable {
    private struct File: Decodable {
        struct Book: Decodable {
            let name: String
            let chapters: [[String]]
        }
        let translation: String
        let books: [Book]
        let excluded: [[Int]]
    }

    public let translation: String
    private let books: [[[String]]]
    private let excluded: Set<VerseRef>

    public init(data: Data) throws {
        let file: File
        do {
            file = try JSONDecoder().decode(File.self, from: data)
        } catch {
            throw BibleError.badFormat
        }
        guard file.books.count == 66 else { throw BibleError.badFormat }
        translation = file.translation
        books = file.books.map(\.chapters)
        excluded = Set(file.excluded.compactMap { triple in
            triple.count == 3 ? VerseRef(book: triple[0], chapter: triple[1], verse: triple[2]) : nil
        })
    }

    /// Loads the Bible bundled with the package.
    public static func bundled() throws -> Bible {
        guard let url = Bundle.module.url(forResource: "kjv", withExtension: "json") else {
            throw BibleError.missingResource("kjv.json")
        }
        return try Bible(data: Data(contentsOf: url))
    }

    public var bookCount: Int { books.count }

    public func chapterCount(book: Int) -> Int {
        guard book >= 1, book <= books.count else { return 0 }
        return books[book - 1].count
    }

    public func verseCount(book: Int, chapter: Int) -> Int {
        guard chapter >= 1, chapter <= chapterCount(book: book) else { return 0 }
        return books[book - 1][chapter - 1].count
    }

    /// The verse text, or nil when the reference doesn't exist.
    public func text(_ ref: VerseRef) -> String? {
        guard ref.verse >= 1, ref.verse <= verseCount(book: ref.book, chapter: ref.chapter) else { return nil }
        return books[ref.book - 1][ref.chapter - 1][ref.verse - 1]
    }

    /// True when the verse exists and both source copies agreed on its words.
    public func isPlayable(_ ref: VerseRef) -> Bool {
        text(ref) != nil && !excluded.contains(ref)
    }

    /// Every playable verse in the given books, in canon order.
    public func playableRefs(inBooks bookNumbers: [Int]) -> [VerseRef] {
        var result: [VerseRef] = []
        for book in bookNumbers {
            let chapters = chapterCount(book: book)
            guard chapters > 0 else { continue }
            for chapter in 1...chapters {
                let verses = verseCount(book: book, chapter: chapter)
                guard verses > 0 else { continue }
                for verse in 1...verses {
                    let ref = VerseRef(book: book, chapter: chapter, verse: verse)
                    if !excluded.contains(ref) { result.append(ref) }
                }
            }
        }
        return result
    }

    /// Word count of a verse, 0 when missing.
    public func wordCount(_ ref: VerseRef) -> Int {
        guard let text = text(ref) else { return 0 }
        return Tokenizer.words(text).count
    }
}
