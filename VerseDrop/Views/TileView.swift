import SwiftUI
import VerseDropCore

/// How a tile looks. Colour is never the only signal: correct tiles carry a
/// checkmark and close tiles a dot.
enum TileAppearance: Equatable {
    case neutral
    case correct
    case close
    case off

    init(mark: Mark?) {
        switch mark {
        case .correct?: self = .correct
        case .close?: self = .close
        case .off?: self = .off
        case nil: self = .neutral
        }
    }
}

struct TileView: View {
    static let font = Font.system(.body, design: .rounded).weight(.semibold)

    let text: String
    let appearance: TileAppearance
    /// "correct", "close", "not placed", and so on.
    let accessibilityValueText: String

    var body: some View {
        HStack(spacing: 6) {
            if let glyph {
                Image(systemName: glyph)
                    .font(.caption.weight(.bold))
                    .accessibilityHidden(true)
            }
            Text(text)
                .font(Self.font)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(minWidth: 44, minHeight: 44)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(background)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Palette.accent.opacity(appearance == .neutral ? 0.35 : 0), lineWidth: 1.5)
        )
        .shadow(color: .black.opacity(appearance == .neutral ? 0.08 : 0), radius: 2, x: 0, y: 1)
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityValue(accessibilityValueText)
        .accessibilityAddTraits(.isButton)
    }

    private var glyph: String? {
        switch appearance {
        case .correct: return "checkmark"
        case .close: return "circle.fill"
        case .neutral, .off: return nil
        }
    }

    private var background: Color {
        switch appearance {
        case .neutral: return Palette.tile
        case .correct: return Palette.correct
        case .close: return Palette.close
        case .off: return Palette.off
        }
    }

    private var foreground: Color {
        switch appearance {
        case .neutral: return .primary
        case .close: return Color(white: 0.12)
        case .correct, .off: return .white
        }
    }
}

/// An open slot in the verse line, sized like a tile so Dynamic Type scales it.
struct EmptySlotView: View {
    let index: Int
    var highlighted = false

    var body: some View {
        Text("word")
            .font(TileView.font)
            .opacity(0)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(minWidth: 56, minHeight: 44)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    .foregroundStyle(Palette.accent.opacity(highlighted ? 0.9 : 0.35))
            )
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Palette.accent.opacity(highlighted ? 0.12 : 0))
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Slot \(index + 1)")
            .accessibilityValue("empty")
    }
}
