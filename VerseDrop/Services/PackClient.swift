import Foundation
import VerseDropCore

struct PackTheme: Identifiable, Hashable {
    let id: String
    let title: String
    let symbol: String
}

enum PackError: LocalizedError {
    case disabled
    case badStatus(Int)
    case empty

    var errorDescription: String? {
        switch self {
        case .disabled: return "Themes aren't available in this build."
        case .badStatus: return "The theme server didn't answer."
        case .empty: return "That theme came back empty."
        }
    }
}

/// Theme packs from the Verse Drop Worker. The server only sends references
/// and clues; ThemePackValidator checks every reference against the bundled
/// Bible, and verse text always comes from the Bible.
enum PackClient {
    static let themes: [PackTheme] = [
        PackTheme(id: "peace", title: "Peace in the storm", symbol: "cloud.sun"),
        PackTheme(id: "courage", title: "Courage", symbol: "shield"),
        PackTheme(id: "words-of-jesus", title: "Words of Jesus", symbol: "quote.bubble"),
        PackTheme(id: "promises", title: "God's promises", symbol: "sparkles"),
        PackTheme(id: "love", title: "Love", symbol: "heart"),
        PackTheme(id: "praise", title: "Psalms of praise", symbol: "music.note"),
    ]

    static let cacheLifetime: TimeInterval = 7 * 24 * 60 * 60

    /// From Info.plist `VERSE_DROP_API_URL`. Empty hides the feature.
    static var baseURL: URL? {
        let raw = Bundle.main.object(forInfoDictionaryKey: "VERSE_DROP_API_URL") as? String ?? ""
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.hasPrefix("$("),
              let url = URL(string: trimmed), url.scheme == "https" || url.scheme == "http"
        else { return nil }
        return url
    }

    static var isEnabled: Bool { baseURL != nil }

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 10
        configuration.timeoutIntervalForResource = 10
        return URLSession(configuration: configuration)
    }()

    /// A fresh cache (under 7 days) wins; otherwise the network; a stale
    /// cache is the fallback when the network fails.
    static func loadPack(themeID: String, bible: Bible) async throws -> ValidatedPack {
        let cached = readCache(themeID: themeID)
        if let cached, cached.isFresh {
            let pack = ThemePackValidator.validate(cached.pack, bible: bible)
            if !pack.entries.isEmpty {
                track(pack, themeID: themeID, source: "cache")
                return pack
            }
        }
        do {
            let raw = try await fetch(themeID: themeID)
            let pack = ThemePackValidator.validate(raw, bible: bible)
            guard !pack.entries.isEmpty else { throw PackError.empty }
            writeCache(raw, themeID: themeID)
            track(pack, themeID: themeID, source: "network")
            return pack
        } catch {
            if let cached {
                let pack = ThemePackValidator.validate(cached.pack, bible: bible)
                if !pack.entries.isEmpty {
                    track(pack, themeID: themeID, source: "stale_cache")
                    return pack
                }
            }
            throw error
        }
    }

    private static func fetch(themeID: String) async throws -> ThemePack {
        guard let base = baseURL else { throw PackError.disabled }
        var components = URLComponents(url: base.appendingPathComponent("v1/pack"), resolvingAgainstBaseURL: false)
        components?.queryItems = [URLQueryItem(name: "theme", value: themeID)]
        guard let url = components?.url else { throw PackError.disabled }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw PackError.badStatus(0) }
        guard (200..<300).contains(http.statusCode) else { throw PackError.badStatus(http.statusCode) }
        return try JSONDecoder().decode(ThemePack.self, from: data)
    }

    private static func track(_ pack: ValidatedPack, themeID: String, source: String) {
        Analytics.track(.packLoaded, [
            "theme": themeID,
            "count": pack.entries.count,
            "dropped": pack.droppedCount,
            "source": source,
        ])
    }

    // MARK: Cache (raw ThemePack JSON in Caches)

    private struct CachedPack {
        let pack: ThemePack
        let isFresh: Bool
    }

    private static func cacheURL(themeID: String) -> URL? {
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let safe = String(themeID.filter { $0.isLetter || $0.isNumber || $0 == "-" })
        guard !safe.isEmpty else { return nil }
        return caches
            .appendingPathComponent("ThemePacks", isDirectory: true)
            .appendingPathComponent(safe + ".json")
    }

    private static func readCache(themeID: String) -> CachedPack? {
        guard let url = cacheURL(themeID: themeID),
              let data = try? Data(contentsOf: url),
              let pack = try? JSONDecoder().decode(ThemePack.self, from: data)
        else { return nil }
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        let modified = attributes?[.modificationDate] as? Date ?? .distantPast
        return CachedPack(pack: pack, isFresh: Date().timeIntervalSince(modified) < cacheLifetime)
    }

    private static func writeCache(_ pack: ThemePack, themeID: String) {
        guard let url = cacheURL(themeID: themeID),
              let data = try? JSONEncoder().encode(pack)
        else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }
}
