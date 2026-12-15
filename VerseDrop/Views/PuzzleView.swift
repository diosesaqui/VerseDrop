import SwiftUI
import VerseDropCore

/// The board: verse line of slots on top, tray below, controls at the bottom.
@MainActor
struct PuzzleView: View {
    @Environment(GameModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var tileSpace

    @State private var isRevealing = false
    @State private var revealed = 0
    @State private var lockedBeforeDrop: Set<Int> = []
    @State private var flipAngles: [Int: Double] = [:]
    @State private var targetedSlot: Int?
    @State private var isHinting = false
    @State private var isAdvancing = false

    private let spring = Animation.spring(response: 0.35, dampingFraction: 0.8)

    var body: some View {
        Group {
            if let active = model.active {
                content(active)
            } else {
                Text("Nothing to play right now.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Palette.background.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .overlay(alignment: .top) { MessageToast() }
        .onChange(of: model.active?.mode) {
            resetReveal()
        }
    }

    @ViewBuilder
    private func content(_ active: ActivePuzzle) -> some View {
        let puzzle = active.puzzle
        let showSolved = puzzle.isSolved && !isRevealing
        ScrollView {
            VStack(spacing: 24) {
                header(active)
                if showSolved {
                    SolvedView(
                        active: active,
                        isAdvancing: isAdvancing,
                        onNext: { next() },
                        onDone: { dismiss() }
                    )
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
                } else {
                    board(puzzle)
                        .id(active.mode)
                }
            }
            .padding()
            .animation(.easeInOut(duration: 0.3), value: showSolved)
        }
        .safeAreaInset(edge: .bottom) {
            if !showSolved {
                controls(active)
            }
        }
        .navigationTitle(active.title)
    }

    // MARK: Header

    private func header(_ active: ActivePuzzle) -> some View {
        VStack(spacing: 10) {
            if let clue = active.clue {
                Text(clue)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 16) {
                Label(plural(active.puzzle.drops, "drop"), systemImage: "drop.fill")
                if !active.mode.isDaily {
                    Label("Par \(model.par(for: active.puzzle))", systemImage: "flag.fill")
                }
                if active.mode.isDaily, model.streak.current > 0 {
                    Label("\(model.streak.current)", systemImage: "flame.fill")
                        .foregroundStyle(Palette.flame)
                        .accessibilityLabel("Streak \(plural(model.streak.current, "day"))")
                }
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Board

    private func board(_ puzzle: Puzzle) -> some View {
        VStack(spacing: 28) {
            FlowLayout(spacing: 8, lineSpacing: 10) {
                ForEach(puzzle.slots.indices, id: \.self) { index in
                    slotView(puzzle, index: index)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Palette.card)
            )
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Verse line")

            VStack(spacing: 12) {
                Text(puzzle.tray.isEmpty ? "All tiles placed. Tap Drop to check." : "Tap a tile to place it, or drag it to a slot.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                FlowLayout(spacing: 8, lineSpacing: 10) {
                    ForEach(puzzle.tray) { tile in
                        trayTile(tile)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 52)
            }
            .contentShape(Rectangle())
            .dropDestination(for: String.self) { items, _ in
                guard let id = items.first.flatMap({ Int($0) }),
                      let slot = model.active?.puzzle.slot(of: id)
                else { return false }
                removeTile(at: slot)
                return true
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Tray")
        }
        .allowsHitTesting(!isRevealing)
        .animation(spring, value: puzzle.slots)
    }

    @ViewBuilder
    private func slotView(_ puzzle: Puzzle, index: Int) -> some View {
        Group {
            if let tile = puzzle.tile(inSlot: index) {
                let locked = puzzle.locked[index]
                let appearance = slotAppearance(puzzle, index: index)
                let tileView = TileView(
                    text: tile.text,
                    appearance: appearance,
                    accessibilityValueText: accessibilityValue(appearance, placed: true)
                )
                .rotation3DEffect(
                    .degrees(reduceMotion ? 0 : flipAngles[index, default: 0]),
                    axis: (x: 1, y: 0, z: 0)
                )
                .matchedGeometryEffect(id: tile.id, in: tileSpace)

                if locked {
                    tileView
                } else {
                    tileView
                        .onTapGesture { removeTile(at: index) }
                        .accessibilityAction { removeTile(at: index) }
                        .accessibilityHint("Sends this tile back to the tray")
                        .draggable(String(tile.id))
                }
            } else {
                EmptySlotView(index: index, highlighted: targetedSlot == index)
            }
        }
        .dropDestination(for: String.self) { items, _ in
            guard let id = items.first.flatMap({ Int($0) }) else { return false }
            placeTile(id, at: index)
            return true
        } isTargeted: { targeted in
            if targeted {
                targetedSlot = index
            } else if targetedSlot == index {
                targetedSlot = nil
            }
        }
    }

    private func trayTile(_ tile: Tile) -> some View {
        TileView(text: tile.text, appearance: .neutral, accessibilityValueText: "not placed")
            .matchedGeometryEffect(id: tile.id, in: tileSpace)
            .onTapGesture { placeTile(tile.id) }
            .accessibilityAction { placeTile(tile.id) }
            .accessibilityHint("Places this tile in the next open slot")
            .draggable(String(tile.id))
    }

    private func slotAppearance(_ puzzle: Puzzle, index: Int) -> TileAppearance {
        let visible = !isRevealing || index < revealed || lockedBeforeDrop.contains(index)
        guard visible else { return .neutral }
        return TileAppearance(mark: puzzle.marks[index])
    }

    private func accessibilityValue(_ appearance: TileAppearance, placed: Bool) -> String {
        switch appearance {
        case .correct: return "correct"
        case .close: return "close"
        case .off: return "not in the right place"
        case .neutral: return placed ? "placed" : "not placed"
        }
    }

    // MARK: Controls

    private func controls(_ active: ActivePuzzle) -> some View {
        let puzzle = active.puzzle
        return HStack(spacing: 10) {
            hintButton(active)

            Button {
                clear()
            } label: {
                Label("Clear", systemImage: "arrow.uturn.backward")
                    .labelStyle(.iconOnly)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(isRevealing || !canClear(puzzle))
            .accessibilityLabel("Clear unlocked tiles")

            Button {
                dropTapped()
            } label: {
                Text("Drop")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!puzzle.canDrop || isRevealing)
        }
        .padding(.horizontal)
        .padding(.vertical, 12)
        .background(.bar)
    }

    @ViewBuilder
    private func hintButton(_ active: ActivePuzzle) -> some View {
        switch model.hintAvailability {
        case .free(let remaining):
            Button {
                hintTapped()
            } label: {
                Label("Hint (\(remaining))", systemImage: "lightbulb")
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(isRevealing || isHinting)
        case .rewarded:
            Button {
                hintTapped()
            } label: {
                Label("Hint", systemImage: "play.rectangle")
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(isRevealing || isHinting)
            .accessibilityHint("Watch a short video for a hint")
        case .none:
            Button {} label: {
                Text("No hints left today")
                    .font(.footnote)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(true)
        }
    }

    private func canClear(_ puzzle: Puzzle) -> Bool {
        puzzle.slots.indices.contains { puzzle.slots[$0] != nil && !puzzle.locked[$0] }
    }

    // MARK: Actions

    private func placeTile(_ id: Int, at slot: Int? = nil) {
        guard !isRevealing else { return }
        withAnimation(spring) {
            if let slot {
                model.place(tileID: id, at: slot)
            } else {
                model.place(tileID: id)
            }
        }
        Haptics.tileLanded()
    }

    private func removeTile(at slot: Int) {
        guard !isRevealing else { return }
        withAnimation(spring) {
            model.remove(fromSlot: slot)
        }
        Haptics.tileLanded()
    }

    private func clear() {
        withAnimation(spring) {
            model.clearUnlocked()
        }
    }

    private func dropTapped() {
        guard !isRevealing, let before = model.active?.puzzle.locked else { return }
        guard let outcome = model.drop() else { return }
        lockedBeforeDrop = Set(before.indices.filter { before[$0] })
        revealed = 0
        isRevealing = true
        let count = before.count
        Task {
            for index in 0..<count {
                try? await Task.sleep(for: .milliseconds(60))
                if reduceMotion {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        revealed = index + 1
                    }
                } else {
                    withAnimation(.easeInOut(duration: 0.35)) {
                        revealed = index + 1
                        if !lockedBeforeDrop.contains(index) {
                            flipAngles[index, default: 0] += 360
                        }
                    }
                }
            }
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 150 : 350))
            isRevealing = false
            if outcome.solved {
                Haptics.solved()
            } else if outcome.newlyLocked == 0 {
                Haptics.noProgress()
            }
        }
    }

    private func hintTapped() {
        guard !isHinting, !isRevealing else { return }
        isHinting = true
        Task {
            await model.useHint()
            isHinting = false
            if model.active?.puzzle.isSolved == true {
                Haptics.solved()
            } else {
                Haptics.tileLanded()
            }
        }
    }

    private func next() {
        guard !isAdvancing else { return }
        isAdvancing = true
        Task {
            let opened = await model.finishPractice()
            isAdvancing = false
            if !opened { dismiss() }
        }
    }

    private func resetReveal() {
        isRevealing = false
        revealed = 0
        lockedBeforeDrop = []
        flipAngles = [:]
        targetedSlot = nil
    }
}

/// A short message from the model, shown at the top and dismissed after a moment.
@MainActor
struct MessageToast: View {
    @Environment(GameModel.self) private var model

    var body: some View {
        ZStack {
            if let message = model.message {
                Text(message)
                    .font(.subheadline.weight(.medium))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.regularMaterial, in: Capsule())
                    .padding(.top, 8)
                    .padding(.horizontal)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .task(id: message) {
                        try? await Task.sleep(for: .seconds(2.5))
                        await clear(message)
                    }
                    .accessibilityAddTraits(.isStaticText)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: model.message)
    }

    private func clear(_ shown: String) async {
        if model.message == shown { model.message = nil }
    }
}
