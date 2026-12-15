import SwiftUI

@main
@MainActor
struct VerseDropApp: App {
    @State private var model: GameModel

    init() {
        Analytics.configure()
        _model = State(initialValue: GameModel())
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .task {
                    // StoreKit entitlements first, then UMP consent and the ads SDK.
                    await model.launch()
                }
        }
    }
}

/// Onboarding until it's done, then Home. Also hosts the tracking explainer
/// sheet and refreshes the day whenever the app becomes active.
@MainActor
struct RootView: View {
    @Environment(GameModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppKeys.onboardingCompleted) private var onboardingCompleted = false

    var body: some View {
        @Bindable var tracking = model.tracking
        Group {
            if onboardingCompleted {
                HomeView()
            } else {
                OnboardingView {
                    model.openDailyOnHomeAppear = true
                    onboardingCompleted = true
                }
            }
        }
        .tint(Palette.accent)
        .sheet(isPresented: $tracking.isPresentingExplainer, onDismiss: {
            model.tracking.explainerDismissed()
        }) {
            TrackingExplainerView {
                model.tracking.explainerContinue()
            }
            .interactiveDismissDisabled()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                model.refreshDay()
            }
        }
    }
}
