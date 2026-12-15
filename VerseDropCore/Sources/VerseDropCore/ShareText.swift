import Foundation

/// Text for the spoiler-free score card. It never contains the verse or its reference.
public enum ShareText {
    public static func emoji(_ mark: Mark) -> String {
        switch mark {
        case .correct: return "\u{1F7E9}"
        case .close: return "\u{1F7E8}"
        case .off: return "\u{2B1C}"
        }
    }

    public static func grid(_ history: [[Mark]]) -> String {
        history.map { $0.map(emoji).joined() }.joined(separator: "\n")
    }

    public static func daily(day: Int, drops: Int, streak: Int, hintsUsed: Int, history: [[Mark]]) -> String {
        var header = "Verse Drop #\(day)  \(drops) \(drops == 1 ? "drop" : "drops")"
        if streak > 0 { header += "  \u{1F525} \(streak)" }
        if hintsUsed > 0 { header += "  \u{1F4A1}" }
        let rows = grid(history)
        return rows.isEmpty ? header : header + "\n" + rows
    }

    public static func practice(level: Int, drops: Int, stars: Int, history: [[Mark]]) -> String {
        let starText = String(repeating: "\u{2B50}", count: max(0, min(3, stars)))
        let header = "Verse Drop practice level \(level)  \(drops) \(drops == 1 ? "drop" : "drops")  \(starText)"
        let rows = grid(history)
        return rows.isEmpty ? header : header + "\n" + rows
    }
}
