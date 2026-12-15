import SwiftUI
import VerseDropCore

/// Shown when a puzzle is solved: the full verse, the score, sharing, and
/// Next level / Done. Shows no ad itself.
@MainActor
struct SolvedView: View {
    @Environment(GameModel.self) private var model
    let active: ActivePuzzle
    let isAdvancing: Bool
    let onNext: () -> Void
    let onDone: () -> Void

    @AppStorage(AppKeys.reminderOffered) private var reminderOffered = false
    @AppStorage(AppKeys.reminderOn) private var reminderOn = false
    @AppStorage(AppKeys.reminderHour) private var reminderHour = 8
    @AppStorage(AppKeys.reminderMinute) private var reminderMinute = 0

    @State private var scoreImage: Image?
    @State private var verseImage: Image?

    var body: some View {
        let puzzle = active.puzzle
        let verse = model.bible.text(active.ref) ?? ""
        VStack(spacing: 22) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 44))
                .foregroundStyle(Palette.correct)
                .accessibilityHidden(true)

            VStack(spacing: 12) {
                Text(verse)
                    .font(.system(.title2, design: .serif))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text(active.ref.description)
                    .font(.headline)
                    .foregroundStyle(Palette.accent)
            }
            .padding(20)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Palette.card)
            )
            .accessibilityElement(children: .combine)

            score(puzzle)

            shareButtons

            if active.mode.isDaily, !reminderOffered, !reminderOn {
                reminderOffer
            }

            primaryButton
        }
        .onAppear { renderCards() }
    }

    // MARK: Score

    private func score(_ puzzle: Puzzle) -> some View {
        VStack(spacing: 8) {
            Text("Solved in \(plural(puzzle.drops, "drop"))")
                .font(.title3.weight(.semibold))
            if !active.mode.isDaily {
                let stars = model.stars(for: puzzle)
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { index in
                        Image(systemName: index < stars ? "star.fill" : "star")
                    }
                }
                .font(.title3)
                .foregroundStyle(Palette.close)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(stars) of 3 stars")
            } else if model.streak.current > 0 {
                Label("\(plural(model.streak.current, "day")) streak", systemImage: "flame.fill")
                    .foregroundStyle(Palette.flame)
                    .font(.headline)
            }
            if puzzle.hintsUsed > 0 {
                Text(plural(puzzle.hintsUsed, "hint") + " used")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Sharing

    @ViewBuilder
    private var shareButtons: some View {
        HStack(spacing: 12) {
            if let scoreImage {
                ShareLink(
                    item: scoreImage,
                    subject: Text("Verse Drop"),
                    message: Text(model.shareText(for: active)),
                    preview: SharePreview(scoreTitle, image: scoreImage)
                ) {
                    Label("Share score", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .simultaneousGesture(TapGesture().onEnded {
                    Analytics.track(.shareTapped, ["kind": "score", "mode": active.mode.analyticsName])
                })
            }
            if let verseImage {
                ShareLink(
                    item: verseImage,
                    subject: Text(active.ref.description),
                    message: Text("\(active.ref.description) (KJV), from Verse Drop"),
                    preview: SharePreview(active.ref.description, image: verseImage)
                ) {
                    Label("Share verse", systemImage: "text.quote")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .simultaneousGesture(TapGesture().onEnded {
                    Analytics.track(.shareTapped, ["kind": "verse", "mode": active.mode.analyticsName])
                })
            }
        }
    }

    private var scoreTitle: String {
        switch active.mode {
        case .daily(let day): return "Verse Drop #\(day)"
        case .practice(let level): return "Verse Drop practice level \(level)"
        case .pack: return "Verse Drop: \(active.title)"
        }
    }

    private func renderCards() {
        let puzzle = active.puzzle
        let streak: Int? = active.mode.isDaily ? model.streak.current : nil
        let stars: Int? = active.mode.isDaily ? nil : model.stars(for: puzzle)
        let scoreCard = ScoreCardView(
            title: scoreTitle,
            drops: puzzle.drops,
            streak: streak,
            stars: stars,
            history: puzzle.history
        )
        if let image = CardRenderer.render(scoreCard) {
            scoreImage = Image(uiImage: image)
        }
        if let text = model.bible.text(active.ref) {
            let verseCard = VerseCardView(text: text, reference: active.ref.description)
            if let image = CardRenderer.render(verseCard) {
                verseImage = Image(uiImage: image)
            }
        }
    }

    // MARK: Reminder offer (after a daily solve only)

    private var reminderOffer: some View {
        VStack(spacing: 10) {
            Text("Want a nudge when tomorrow's verse is ready?")
                .font(.subheadline)
                .multilineTextAlignment(.center)
            HStack(spacing: 12) {
                Button("Remind me") {
                    Task { await enableReminder() }
                }
                .buttonStyle(.bordered)
                Button("Not now") {
                    reminderOffered = true
                }
                .buttonStyle(.borderless)
            }
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Palette.card)
        )
    }

    private func enableReminder() async {
        reminderOffered = true
        let granted = await Reminders.requestPermission()
        if granted {
            reminderOn = true
            Reminders.schedule(hour: reminderHour, minute: reminderMinute)
            model.message = "Reminder set. Change the time in Settings."
        } else {
            model.message = "Notifications are off. You can turn them on in iOS Settings."
        }
    }

    // MARK: Next / Done

    @ViewBuilder
    private var primaryButton: some View {
        if model.hasNextPuzzle {
            Button(action: onNext) {
                HStack {
                    if isAdvancing { ProgressView() }
                    Text(nextTitle)
                        .font(.headline)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(isAdvancing)
        } else {
            Button(action: onDone) {
                Text("Done")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
    }

    private var nextTitle: String {
        switch active.mode {
        case .practice: return "Next level"
        case .pack: return "Next verse"
        case .daily: return "Done"
        }
    }
}
