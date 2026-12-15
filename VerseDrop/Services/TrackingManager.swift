import SwiftUI
import Observation
import AppTrackingTransparency

/// App Tracking Transparency. Asked once, just before the first practice
/// interstitial could show, after a short explainer sheet. Never at launch,
/// never from the Daily Drop.
@Observable
@MainActor
final class TrackingManager {
    /// Drives the explainer sheet in RootView.
    var isPresentingExplainer = false
    private(set) var hasAsked: Bool

    @ObservationIgnored private var continuation: CheckedContinuation<Void, Never>?

    init() {
        hasAsked = UserDefaults.standard.bool(forKey: AppKeys.trackingAsked)
            || ATTrackingManager.trackingAuthorizationStatus != .notDetermined
    }

    /// Shows the explainer, waits for Continue, then shows the system prompt.
    func askWithExplainer() async {
        guard !hasAsked, ATTrackingManager.trackingAuthorizationStatus == .notDetermined else {
            markAsked()
            return
        }
        isPresentingExplainer = true
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            self.continuation = continuation
        }
        // Let the sheet finish dismissing; the system prompt needs an active, unobstructed app.
        try? await Task.sleep(for: .milliseconds(600))
        // SDK: verify on build (async form of requestTrackingAuthorization(completionHandler:))
        let status = await ATTrackingManager.requestTrackingAuthorization()
        markAsked()
        Analytics.track(.attAnswered, ["status": Self.name(for: status)])
    }

    /// Continue on the explainer.
    func explainerContinue() {
        isPresentingExplainer = false
        resumeIfWaiting()
    }

    /// The sheet went away by any route.
    func explainerDismissed() {
        resumeIfWaiting()
    }

    private func resumeIfWaiting() {
        let waiting = continuation
        continuation = nil
        waiting?.resume()
    }

    private func markAsked() {
        hasAsked = true
        UserDefaults.standard.set(true, forKey: AppKeys.trackingAsked)
    }

    private static func name(for status: ATTrackingManager.AuthorizationStatus) -> String {
        switch status {
        case .authorized: return "authorized"
        case .denied: return "denied"
        case .restricted: return "restricted"
        case .notDetermined: return "not_determined"
        @unknown default: return "unknown"
        }
    }
}

/// The pre-prompt shown before the system tracking dialog.
struct TrackingExplainerView: View {
    let onContinue: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Spacer(minLength: 12)
            Image(systemName: "hand.raised.fill")
                .font(.system(size: 44))
                .foregroundStyle(Palette.accent)
                .accessibilityHidden(true)
            Text("A quick note about ads")
                .font(.title2.bold())
                .multilineTextAlignment(.center)
            Text("Verse Drop is free because of a few ads in practice. Allowing tracking keeps those ads relevant. The daily verse never has ads.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 12)
            Button(action: onContinue) {
                Text("Continue")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(28)
        .presentationDetents([.medium, .large])
    }
}
