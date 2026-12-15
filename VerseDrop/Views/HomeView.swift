import SwiftUI
import VerseDropCore

enum Route: Hashable {
    case puzzle
    case settings
}

@MainActor
struct HomeView: View {
    @Environment(GameModel.self) private var model
    @State private var path: [Route] = []
    @State private var showRemoveAds = false
    @State private var isRepairing = false

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 16) {
                    if let previous = model.repairableStreak {
                        repairBanner(previous: previous)
                    }
                    dailyCard
                    practiceCard
                    if PackClient.isEnabled {
                        themesSection
                    }
                    if !model.removeAds {
                        Button("Remove ads") { showRemoveAds = true }
                            .font(.footnote)
                            .padding(.top, 4)
                    }
                }
                .padding()
            }
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle("Verse Drop")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink(value: Route.settings) {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Settings")
                }
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .puzzle:
                    PuzzleView()
                case .settings:
                    SettingsView()
                }
            }
            .overlay(alignment: .top) { MessageToast() }
        }
        .sheet(isPresented: $showRemoveAds) {
            RemoveAdsView()
        }
        .onAppear {
            if model.openDailyOnHomeAppear {
                model.openDailyOnHomeAppear = false
                openDaily()
            }
        }
    }

    // MARK: Streak repair

    private func repairBanner(previous: Int) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "flame.fill")
                .font(.title2)
                .foregroundStyle(Palette.flame)
                .accessibilityHidden(true)
            Text("Your \(previous)-day streak ended yesterday. Keep it?")
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button {
                guard !isRepairing else { return }
                isRepairing = true
                Task {
                    await model.repairStreak()
                    isRepairing = false
                }
            } label: {
                if model.removeAds {
                    Text("Keep it")
                } else {
                    Label("Watch an ad", systemImage: "play.rectangle")
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(isRepairing)
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Palette.card)
        )
        .onAppear {
            if !model.removeAds { AdsManager.shared.preloadRewarded(.streak) }
        }
    }

    // MARK: Today's Drop

    private var dailyCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Today's Drop")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text("Verse Drop #\(model.today)")
                        .font(.title2.bold())
                }
                Spacer()
                streakBadge
            }

            Text(dailyStatus)
                .font(.body)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                openDaily()
            } label: {
                Text(dailyButtonTitle)
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(model.dailyPuzzle == nil)
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Palette.card)
        )
    }

    private var streakBadge: some View {
        HStack(spacing: 4) {
            Image(systemName: "flame.fill")
                .foregroundStyle(model.streak.current > 0 ? Palette.flame : Color.secondary)
            Text("\(model.streak.current)")
                .font(.headline.monospacedDigit())
            ForEach(0..<max(0, model.streak.freezes), id: \.self) { _ in
                Image(systemName: "snowflake")
                    .font(.caption)
                    .foregroundStyle(Palette.freeze)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Streak \(plural(model.streak.current, "day")), \(plural(model.streak.freezes, "freeze")) saved")
    }

    private var dailyStatus: String {
        guard let puzzle = model.dailyPuzzle else {
            return "Today's verse couldn't load. Please try again later."
        }
        if puzzle.isSolved {
            return "Solved in \(plural(puzzle.drops, "drop")). Come back tomorrow for #\(model.today + 1)."
        }
        if model.isDailyInProgress {
            return puzzle.drops > 0 ? "\(plural(puzzle.drops, "drop")) so far. Keep going." : "You've started. Keep going."
        }
        return "One verse, the same for everyone today. Rebuild it in as few drops as you can."
    }

    private var dailyButtonTitle: String {
        if model.isDailySolved { return "See your result" }
        if model.isDailyInProgress { return "Continue" }
        return "Play"
    }

    private func openDaily() {
        if model.startDaily() {
            path.append(.puzzle)
        }
    }

    // MARK: Practice

    private var practiceCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Practice")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text("Level \(model.practiceLevel)")
                    .font(.title2.bold())
            }
            Text("Endless verses from Psalms, Proverbs, Isaiah, the Gospels and the letters.")
                .font(.body)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                if model.startPractice() {
                    path.append(.puzzle)
                }
            } label: {
                Text(model.practiceLevel > 1 || model.hasSavedPractice ? "Continue" : "Start")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Palette.card)
        )
    }

    // MARK: Themes

    private var themesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Themes")
                .font(.headline)
                .padding(.leading, 4)
            ScrollView(.horizontal) {
                HStack(spacing: 12) {
                    ForEach(PackClient.themes) { theme in
                        themeChip(theme)
                    }
                }
                .padding(.horizontal, 2)
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
            if let error = model.packError {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)
            }
        }
    }

    private func themeChip(_ theme: PackTheme) -> some View {
        Button {
            Task {
                if await model.startPack(theme: theme) {
                    path.append(.puzzle)
                }
            }
        } label: {
            VStack(spacing: 8) {
                ZStack {
                    Image(systemName: theme.symbol)
                        .font(.title2)
                        .opacity(model.loadingThemeID == theme.id ? 0 : 1)
                    if model.loadingThemeID == theme.id {
                        ProgressView()
                    }
                }
                .frame(height: 30)
                Text(theme.title)
                    .font(.footnote.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(Palette.accent)
            .frame(width: 124)
            .frame(minHeight: 96)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Palette.card)
            )
        }
        .buttonStyle(.plain)
        .disabled(model.loadingThemeID != nil)
        .accessibilityLabel(theme.title)
    }
}
