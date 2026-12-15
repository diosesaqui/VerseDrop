import SwiftUI
import VerseDropCore

/// Three pages. No sign-up, no paywall, no permission prompts.
@MainActor
struct OnboardingView: View {
    @Environment(GameModel.self) private var model
    let onFinish: () -> Void
    @State private var page = 0

    var body: some View {
        TabView(selection: $page) {
            introPage.tag(0)
            demoPage.tag(1)
            playPage.tag(2)
        }
        .tabViewStyle(.page(indexDisplayMode: .always))
        .indexViewStyle(.page(backgroundDisplayMode: .always))
        .background(Palette.background.ignoresSafeArea())
    }

    private var introPage: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "drop.fill")
                .font(.system(size: 64))
                .foregroundStyle(Palette.accent)
                .accessibilityHidden(true)
            Text("One verse.\nEvery day.")
                .font(.system(.largeTitle, design: .rounded).weight(.bold))
                .multilineTextAlignment(.center)
            Text("A new Bible verse to rebuild each day, the same one for everyone.")
                .font(.title3)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Spacer()
            Button {
                withAnimation { page = 1 }
            } label: {
                Text("Next")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .padding(.bottom, 48)
        }
        .padding(.horizontal, 28)
    }

    private var demoPage: some View {
        VStack(spacing: 28) {
            Spacer()
            OnboardingDemo(words: demoWords)
            Text("Tap or drag the words into place. Green means right where it belongs.")
                .font(.title3)
                .multilineTextAlignment(.center)
            Spacer()
            Button {
                withAnimation { page = 2 }
            } label: {
                Text("Next")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .padding(.bottom, 48)
        }
        .padding(.horizontal, 28)
    }

    private var playPage: some View {
        VStack(spacing: 24) {
            Spacer()
            Text("Rebuild it in as few drops as you can.")
                .font(.system(.title, design: .rounded).weight(.bold))
                .multilineTextAlignment(.center)
            VStack(alignment: .leading, spacing: 14) {
                legendRow(.correct, "Right spot. It locks in.")
                legendRow(.close, "One place away.")
                legendRow(.off, "Further off.")
            }
            .padding(20)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Palette.card)
            )
            Spacer()
            Button {
                Analytics.track(.onboardingCompleted)
                onFinish()
            } label: {
                Text("Play today's verse")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .padding(.bottom, 48)
        }
        .padding(.horizontal, 28)
    }

    private func legendRow(_ appearance: TileAppearance, _ text: String) -> some View {
        HStack(spacing: 14) {
            TileView(text: "word", appearance: appearance, accessibilityValueText: "")
                .accessibilityHidden(true)
            Text(text)
                .font(.body)
        }
    }

    /// The first words of Psalm 23:1, taken from the bundled Bible.
    private var demoWords: [String] {
        let text = model.bible.text(VerseRef(book: 19, chapter: 23, verse: 1)) ?? ""
        return Array(Tokenizer.words(text).prefix(5))
    }
}

/// A looping mini demo: tiles slide from the tray into the line, then flip green.
@MainActor
struct OnboardingDemo: View {
    let words: [String]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var demoSpace
    @State private var placed = 0
    @State private var solved = false

    /// A fixed shuffle for the tray.
    private var trayOrder: [Int] {
        [2, 4, 0, 3, 1].filter { $0 < words.count }
    }

    var body: some View {
        VStack(spacing: 28) {
            FlowLayout(spacing: 6, lineSpacing: 8) {
                ForEach(words.indices, id: \.self) { index in
                    if index < placed {
                        TileView(text: words[index], appearance: solved ? .correct : .neutral, accessibilityValueText: "")
                            .rotation3DEffect(.degrees(solved && !reduceMotion ? 360 : 0), axis: (x: 1, y: 0, z: 0))
                            .matchedGeometryEffect(id: index, in: demoSpace)
                    } else {
                        EmptySlotView(index: index)
                    }
                }
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Palette.card)
            )

            FlowLayout(spacing: 6, lineSpacing: 8) {
                ForEach(trayOrder.filter { $0 >= placed }, id: \.self) { index in
                    TileView(text: words[index], appearance: .neutral, accessibilityValueText: "")
                        .matchedGeometryEffect(id: index, in: demoSpace)
                }
            }
            .frame(minHeight: 50)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Demo: words slide into the verse line and turn green when they are in the right place.")
        .task { await loop() }
    }

    private func loop() async {
        guard !words.isEmpty else { return }
        if reduceMotion {
            placed = words.count
            solved = true
            return
        }
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(700))
            for index in 1...words.count {
                if Task.isCancelled { return }
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                    placed = index
                }
                try? await Task.sleep(for: .milliseconds(450))
            }
            withAnimation(.easeInOut(duration: 0.4)) {
                solved = true
            }
            try? await Task.sleep(for: .seconds(2))
            withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) {
                solved = false
                placed = 0
            }
            try? await Task.sleep(for: .milliseconds(500))
        }
    }
}
