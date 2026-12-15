import SwiftUI
import UIKit
import VerseDropCore

/// Share cards are designed at 360x640 points and rendered at 3x, giving
/// 1080x1920 pixel images. Neither card ever shows an ad or a price.
enum ShareCardSize {
    static let points = CGSize(width: 360, height: 640)
    static let scale: CGFloat = 3
}

@MainActor
enum CardRenderer {
    static func render<Content: View>(_ content: Content) -> UIImage? {
        let renderer = ImageRenderer(
            content: content
                .frame(width: ShareCardSize.points.width, height: ShareCardSize.points.height)
                .environment(\.colorScheme, .light)
        )
        renderer.scale = ShareCardSize.scale
        renderer.proposedSize = ProposedViewSize(ShareCardSize.points)
        return renderer.uiImage
    }
}

/// Spoiler-free score card: title, drops, streak or stars, and the colour grid.
/// It never shows the verse or its reference.
struct ScoreCardView: View {
    let title: String
    let drops: Int
    let streak: Int?
    let stars: Int?
    let history: [[Mark]]

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [CardColors.indigoTop, CardColors.indigoBottom],
                startPoint: .top,
                endPoint: .bottom
            )
            VStack(spacing: 26) {
                Spacer(minLength: 0)
                Text(title)
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.6)
                    .lineLimit(2)

                HStack(spacing: 22) {
                    stat(symbol: "drop.fill", value: plural(drops, "drop"))
                    if let streak, streak > 0 {
                        stat(symbol: "flame.fill", value: "\(streak)")
                    }
                    if let stars {
                        HStack(spacing: 3) {
                            ForEach(0..<3, id: \.self) { index in
                                Image(systemName: index < stars ? "star.fill" : "star")
                            }
                        }
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(CardColors.close)
                    }
                }

                MarkGridView(history: history)
                    .padding(.top, 6)

                Spacer(minLength: 0)
                Wordmark()
            }
            .padding(32)
        }
        .frame(width: ShareCardSize.points.width, height: ShareCardSize.points.height)
    }

    private func stat(symbol: String, value: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
            Text(value)
        }
        .font(.system(size: 18, weight: .semibold, design: .rounded))
        .foregroundStyle(.white.opacity(0.92))
    }
}

/// The coloured squares, one row per drop.
struct MarkGridView: View {
    let history: [[Mark]]
    var maxRows = 10

    var body: some View {
        let rows = Array(history.prefix(maxRows))
        let columns = max(1, rows.map(\.count).max() ?? 1)
        let gap: CGFloat = 5
        let side = min(26, (290 - CGFloat(columns - 1) * gap) / CGFloat(columns))
        VStack(spacing: gap) {
            ForEach(rows.indices, id: \.self) { row in
                HStack(spacing: gap) {
                    ForEach(rows[row].indices, id: \.self) { column in
                        RoundedRectangle(cornerRadius: side * 0.22, style: .continuous)
                            .fill(color(for: rows[row][column]))
                            .frame(width: side, height: side)
                    }
                }
            }
            if history.count > rows.count {
                Text("+\(history.count - rows.count) more")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
    }

    private func color(for mark: Mark) -> Color {
        switch mark {
        case .correct: return CardColors.correct
        case .close: return CardColors.close
        case .off: return CardColors.off
        }
    }
}

/// The verse in large serif type on a soft indigo-to-warm gradient. The text
/// passed in always comes from the bundled Bible.
struct VerseCardView: View {
    let text: String
    let reference: String

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [CardColors.indigoTop, CardColors.indigoBottom, CardColors.warm],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            VStack(spacing: 26) {
                Spacer(minLength: 0)
                Text(text)
                    .font(.system(size: 34, weight: .regular, design: .serif))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .lineSpacing(6)
                    .minimumScaleFactor(0.4)
                Text(reference)
                    .font(.system(size: 20, weight: .semibold, design: .serif))
                    .foregroundStyle(.white.opacity(0.9))
                Spacer(minLength: 0)
                Wordmark()
            }
            .padding(36)
        }
        .frame(width: ShareCardSize.points.width, height: ShareCardSize.points.height)
    }
}

/// Small "Verse Drop" mark at the foot of each card.
struct Wordmark: View {
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "drop.fill")
            Text("Verse Drop")
        }
        .font(.system(size: 15, weight: .semibold, design: .rounded))
        .foregroundStyle(.white.opacity(0.85))
    }
}
