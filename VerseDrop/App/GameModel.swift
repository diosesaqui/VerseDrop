import Foundation
import Observation
import VerseDropCore

/// Which kind of puzzle is on the board.
enum PuzzleMode: Hashable {
    case daily(day: Int)
    case practice(level: Int)
    case pack(theme: String, index: Int)

    var isDaily: Bool {
        if case .daily = self { return true }
        return false
    }

    var analyticsName: String {
        switch self {
        case .daily: return "daily"
        case .practice: return "practice"
        case .pack: return "pack"
        }
    }
}

/// The puzzle currently on the board.
struct ActivePuzzle: Equatable {
    let mode: PuzzleMode
    let ref: VerseRef
    var puzzle: Puzzle
    /// A short clue from a theme pack. Never verse text.
    let clue: String?
    let title: String
}

/// What one drop did, for haptics and the reveal.
struct DropOutcome {
    let newlyLocked: Int
    let solved: Bool
}

private struct SavedPractice: Codable {
    let level: Int
    let ref: VerseRef
    let puzzle: Puzzle
}

/// All game state. Rules live in VerseDropCore; this class wires them to
/// storage, ads, purchases and analytics.
///
/// Ad rule: nothing in the Daily Drop path calls AdsManager.
@Observable
@MainActor
final class GameModel {
    let bible: Bible
    let schedule: DailySchedule
    let practiceSource: PracticeSource
    let store: StoreManager
    let tracking: TrackingManager

    private(set) var today: Int
    private(set) var dailyRef: VerseRef? = nil
    private(set) var dailyPuzzle: Puzzle? = nil
    private(set) var practiceLevel: Int
    private(set) var hasSavedPractice: Bool
    private(set) var streak: StreakState
    private(set) var hints: HintState
    private(set) var adState: AdState
    /// The last streak change from refreshDay, for the Home banner.
    private(set) var lastStreakEvent: StreakEvent = .none

    var active: ActivePuzzle? = nil

    private(set) var pack: ValidatedPack? = nil
    private(set) var packThemeID: String? = nil
    private(set) var loadingThemeID: String? = nil
    var packError: String? = nil

    /// A short message shown as a toast.
    var message: String? = nil
    /// Set by onboarding so Home opens today's verse right away.
    var openDailyOnHomeAppear = false

    var removeAds: Bool { store.hasRemoveAds }

    init() {
        do {
            bible = try Bible.bundled()
            schedule = try DailySchedule.bundled()
        } catch {
            fatalError("Verse Drop could not load its bundled Bible: \(error)")
        }
        practiceSource = PracticeSource(bible: bible, curated: schedule.refs)
        store = StoreManager()
        tracking = TrackingManager()
        today = DailySchedule.dayNumber(for: Date(), calendar: .current)
        streak = Persist.load(StreakState.self, key: AppKeys.streak) ?? StreakState()
        hints = Persist.load(HintState.self, key: AppKeys.hints) ?? HintState()
        adState = Persist.load(AdState.self, key: AppKeys.ads) ?? AdState()
        practiceLevel = max(1, UserDefaults.standard.integer(forKey: AppKeys.practiceLevel))
        hasSavedPractice = Persist.load(SavedPractice.self, key: AppKeys.practicePuzzle) != nil
        loadDaily()
        refreshDay()
    }

    /// Purchases first (so Remove Ads owners never load interstitials), then
    /// consent and the ads SDK.
    func launch() async {
        await store.start()
        await AdsManager.shared.start()
    }

    // MARK: Day and streak

    /// Call on launch and whenever the app becomes active.
    func refreshDay() {
        let newDay = DailySchedule.dayNumber(for: Date(), calendar: .current)
        if newDay != today || dailyPuzzle == nil {
            today = newDay
            lastStreakEvent = .none
            loadDaily()
        }
        let event = StreakRules.refresh(&streak, today: today)
        saveStreak()
        switch event {
        case .none:
            break
        case .freezesUsed(let count):
            lastStreakEvent = event
            Analytics.track(.streakUpdated, ["event": "freezes_used", "count": count, "streak": streak.current])
        case .broken(let previous, let repairable):
            lastStreakEvent = event
            Analytics.track(.streakUpdated, ["event": "broken", "previous": previous, "repairable": repairable])
        }
    }

    /// The streak the Home banner offers to keep, if any.
    var repairableStreak: Int? {
        StreakRules.canRepair(streak, today: today) ? streak.repairableStreak : nil
    }

    /// Remove Ads: free. Otherwise one rewarded ad (the player chooses it on Home).
    func repairStreak() async {
        guard StreakRules.canRepair(streak, today: today) else { return }
        if removeAds {
            StreakRules.repair(&streak, today: today)
        } else {
            guard AdsManager.shared.isRewardedReady(.streak) else {
                AdsManager.shared.preloadRewarded(.streak)
                message = "The video isn't ready yet. Try again in a moment."
                return
            }
            let earned = await AdsManager.shared.showRewarded(placement: .streak)
            AdPolicy.recordRewardedShown(&adState, now: Date())
            saveAds()
            guard earned else { return }
            Analytics.track(.adRewardEarned, ["placement": AdPlacement.streak.rawValue])
            StreakRules.repair(&streak, today: today)
        }
        saveStreak()
        lastStreakEvent = .none
        Analytics.track(.streakUpdated, ["event": "repaired", "streak": streak.current])
        message = "Streak kept: \(plural(streak.current, "day"))."
    }

    private func loadDaily() {
        guard let built = schedule.puzzle(forDay: today, bible: bible) else {
            dailyRef = nil
            dailyPuzzle = nil
            return
        }
        dailyRef = built.ref
        if let saved = Persist.load(Puzzle.self, key: AppKeys.dailyPuzzle(day: today)),
           saved.solution == built.puzzle.solution {
            dailyPuzzle = saved
        } else {
            dailyPuzzle = built.puzzle
        }
        // Keep only the current day's saved board.
        let lastDay = UserDefaults.standard.integer(forKey: AppKeys.lastDailyDay)
        if lastDay != 0, lastDay != today {
            Persist.remove(key: AppKeys.dailyPuzzle(day: lastDay))
        }
        UserDefaults.standard.set(today, forKey: AppKeys.lastDailyDay)
    }

    var isDailySolved: Bool { dailyPuzzle?.isSolved ?? false }

    var isDailyInProgress: Bool {
        guard let puzzle = dailyPuzzle, !puzzle.isSolved else { return false }
        return puzzle.drops > 0 || puzzle.slots.contains { $0 != nil }
    }

    // MARK: Starting puzzles

    @discardableResult
    func startDaily() -> Bool {
        refreshDay()
        guard let ref = dailyRef, let puzzle = dailyPuzzle else {
            message = "Today's verse couldn't load. Please try again later."
            return false
        }
        active = ActivePuzzle(mode: .daily(day: today), ref: ref, puzzle: puzzle, clue: nil, title: "Verse Drop #\(today)")
        if !puzzle.isSolved {
            Analytics.track(.dailyStarted, ["day": today, "resumed": puzzle.drops > 0])
        }
        return true
    }

    @discardableResult
    func startPractice() -> Bool {
        let level = practiceLevel
        if let saved = Persist.load(SavedPractice.self, key: AppKeys.practicePuzzle),
           saved.level == level, !saved.puzzle.isSolved {
            active = ActivePuzzle(mode: .practice(level: level), ref: saved.ref, puzzle: saved.puzzle, clue: nil, title: "Level \(level)")
        } else if let built = practiceSource.puzzle(forLevel: level) {
            active = ActivePuzzle(mode: .practice(level: level), ref: built.ref, puzzle: built.puzzle, clue: nil, title: "Level \(level)")
        } else {
            message = "This level couldn't load."
            return false
        }
        Analytics.track(.practiceLevelStarted, ["level": level])
        return true
    }

    /// Loads a theme pack and opens the next unplayed verse in it.
    func startPack(theme: PackTheme) async -> Bool {
        guard loadingThemeID == nil else { return false }
        loadingThemeID = theme.id
        packError = nil
        defer { loadingThemeID = nil }
        do {
            let loaded = try await PackClient.loadPack(themeID: theme.id, bible: bible)
            pack = loaded
            packThemeID = theme.id
            let progress = UserDefaults.standard.integer(forKey: AppKeys.packProgress(theme: theme.id))
            return openPackEntry(progress % max(1, loaded.entries.count))
        } catch {
            packError = "\(theme.title) couldn't load right now. Check your connection and try again."
            return false
        }
    }

    private func openPackEntry(_ index: Int) -> Bool {
        guard let pack, let themeID = packThemeID, pack.entries.indices.contains(index) else { return false }
        let entry = pack.entries[index]
        // Size tiles for the player, but keep them to about three words each.
        let words = bible.wordCount(entry.ref)
        let neededTiles = min(14, max(5, (words + 2) / 3))
        let level = max(practiceLevel, (neededTiles - 5) * 4 + 1)
        guard let built = PracticeSource.puzzle(ref: entry.ref, level: level, bible: bible) else { return false }
        active = ActivePuzzle(
            mode: .pack(theme: themeID, index: index),
            ref: built.ref,
            puzzle: built.puzzle,
            clue: entry.clue,
            title: pack.title
        )
        Analytics.track(.practiceLevelStarted, ["mode": "pack", "theme": themeID, "index": index])
        return true
    }

    /// True when the solved screen should offer a next puzzle.
    var hasNextPuzzle: Bool {
        guard let active else { return false }
        switch active.mode {
        case .daily: return false
        case .practice: return true
        case .pack(_, let index): return index + 1 < (pack?.entries.count ?? 0)
        }
    }

    // MARK: Board moves

    func place(tileID: Int) {
        mutate { _ = $0.place(tileID: tileID) }
    }

    func place(tileID: Int, at slot: Int) {
        mutate { $0.place(tileID: tileID, at: slot) }
    }

    func remove(fromSlot slot: Int) {
        mutate { $0.remove(fromSlot: slot) }
    }

    func clearUnlocked() {
        mutate { $0.clearUnlocked() }
    }

    @discardableResult
    func drop() -> DropOutcome? {
        guard let current = active, current.puzzle.canDrop else { return nil }
        let lockedBefore = current.puzzle.locked.filter { $0 }.count
        mutate { _ = $0.drop() }
        guard let after = active else { return nil }
        let newlyLocked = after.puzzle.locked.filter { $0 }.count - lockedBefore
        if after.puzzle.isSolved { handleSolved() }
        return DropOutcome(newlyLocked: newlyLocked, solved: after.puzzle.isSolved)
    }

    private func mutate(_ change: (inout Puzzle) -> Void) {
        guard var current = active else { return }
        change(&current.puzzle)
        active = current
        persist(current)
    }

    private func persist(_ current: ActivePuzzle) {
        switch current.mode {
        case .daily(let day):
            Persist.save(current.puzzle, key: AppKeys.dailyPuzzle(day: day))
            if day == today { dailyPuzzle = current.puzzle }
        case .practice(let level):
            if current.puzzle.isSolved {
                Persist.remove(key: AppKeys.practicePuzzle)
                hasSavedPractice = false
            } else {
                Persist.save(SavedPractice(level: level, ref: current.ref, puzzle: current.puzzle), key: AppKeys.practicePuzzle)
                hasSavedPractice = true
            }
        case .pack:
            break
        }
    }

    private func handleSolved() {
        guard let current = active, current.puzzle.isSolved else { return }
        let puzzle = current.puzzle
        switch current.mode {
        case .daily(let day):
            StreakRules.recordSolve(&streak, day: day)
            saveStreak()
            lastStreakEvent = .none
            Analytics.track(.dailySolved, ["day": day, "drops": puzzle.drops, "hints_used": puzzle.hintsUsed])
            Analytics.track(.streakUpdated, ["event": "solved", "streak": streak.current, "best": streak.best])
        case .practice(let level):
            if level == practiceLevel {
                practiceLevel = level + 1
                UserDefaults.standard.set(practiceLevel, forKey: AppKeys.practiceLevel)
            }
            AdPolicy.recordPracticeLevelCompleted(&adState)
            saveAds()
            Analytics.track(.practiceLevelSolved, [
                "level": level, "drops": puzzle.drops, "stars": stars(for: puzzle), "hints_used": puzzle.hintsUsed,
            ])
        case .pack(let theme, let index):
            UserDefaults.standard.set(index + 1, forKey: AppKeys.packProgress(theme: theme))
            AdPolicy.recordPracticeLevelCompleted(&adState)
            saveAds()
            Analytics.track(.practiceLevelSolved, [
                "mode": "pack", "theme": theme, "index": index, "drops": puzzle.drops,
                "stars": stars(for: puzzle), "hints_used": puzzle.hintsUsed,
            ])
        }
    }

    func stars(for puzzle: Puzzle) -> Int {
        PracticeRules.stars(drops: puzzle.drops, par: PracticeRules.par(tiles: puzzle.slotCount))
    }

    func par(for puzzle: Puzzle) -> Int {
        PracticeRules.par(tiles: puzzle.slotCount)
    }

    // MARK: Hints

    /// What the hint button offers right now. The Daily Drop only ever offers free hints.
    var hintAvailability: HintAvailability {
        guard let active, !active.puzzle.isSolved else { return .none }
        let availability = HintRules.availability(hints, today: today, removeAds: removeAds)
        if active.mode.isDaily, case .rewarded = availability { return .none }
        return availability
    }

    func useHint() async {
        guard let current = active, !current.puzzle.isSolved else { return }
        let mode = current.mode
        switch hintAvailability {
        case .free:
            HintRules.useFree(&hints, today: today)
            saveHints()
            applyHint(kind: "free")
        case .rewarded:
            // Never an ad in the Daily Drop.
            guard !mode.isDaily else { return }
            guard AdsManager.shared.isRewardedReady(.hint) else {
                AdsManager.shared.preloadRewarded(.hint)
                message = "The video isn't ready yet. Try again in a moment."
                return
            }
            let earned = await AdsManager.shared.showRewarded(placement: .hint)
            AdPolicy.recordRewardedShown(&adState, now: Date())
            saveAds()
            guard earned else { return }
            Analytics.track(.adRewardEarned, ["placement": AdPlacement.hint.rawValue])
            HintRules.useRewarded(&hints, today: today)
            saveHints()
            guard active?.mode == mode else { return }
            applyHint(kind: "rewarded")
        case .none:
            return
        }
    }

    private func applyHint(kind: String) {
        guard let current = active else { return }
        mutate { _ = $0.hint() }
        Analytics.track(.hintUsed, ["mode": current.mode.analyticsName, "kind": kind])
        if active?.puzzle.isSolved == true { handleSolved() }
    }

    // MARK: Between levels

    /// Called from "Next" on a solved practice or pack puzzle. Asks for
    /// tracking (once, after the explainer) and may show an interstitial,
    /// both only when AdPolicy says so, then opens the next puzzle.
    /// Returns false when there is no next puzzle.
    func finishPractice() async -> Bool {
        guard let current = active, !current.mode.isDaily else { return false }
        if AdPolicy.shouldAskForTracking(adState, removeAds: removeAds), !tracking.hasAsked {
            await tracking.askWithExplainer()
        }
        if AdPolicy.shouldShowInterstitial(adState, now: Date(), removeAds: removeAds) {
            let shown = await AdsManager.shared.showInterstitial()
            if shown {
                AdPolicy.recordInterstitialShown(&adState, now: Date())
                saveAds()
            }
        }
        switch current.mode {
        case .daily:
            return false
        case .practice:
            return startPractice()
        case .pack(_, let index):
            return openPackEntry(index + 1)
        }
    }

    // MARK: Sharing

    /// Spoiler-free score text. Never includes the verse or its reference.
    func shareText(for current: ActivePuzzle) -> String {
        let puzzle = current.puzzle
        switch current.mode {
        case .daily(let day):
            return ShareText.daily(day: day, drops: puzzle.drops, streak: streak.current,
                                   hintsUsed: puzzle.hintsUsed, history: puzzle.history)
        case .practice(let level):
            return ShareText.practice(level: level, drops: puzzle.drops, stars: stars(for: puzzle), history: puzzle.history)
        case .pack:
            let header = "Verse Drop: \(current.title)  \(plural(puzzle.drops, "drop"))"
            let rows = ShareText.grid(puzzle.history)
            return rows.isEmpty ? header : header + "\n" + rows
        }
    }

    // MARK: Storage

    private func saveStreak() { Persist.save(streak, key: AppKeys.streak) }
    private func saveHints() { Persist.save(hints, key: AppKeys.hints) }
    private func saveAds() { Persist.save(adState, key: AppKeys.ads) }
}
