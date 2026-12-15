import UIKit
import GoogleMobileAds
import UserMessagingPlatform

/// Google's public TEST ad units. Replace with real units before release.
enum AdUnitIDs {
    static let interstitial = "ca-app-pub-3940256099942544/4411468910"
    static let rewardedHint = "ca-app-pub-3940256099942544/1712485313"
    static let rewardedStreak = "ca-app-pub-3940256099942544/1712485313"
}

/// Where a rewarded ad is offered. The Daily Drop is never a placement.
enum AdPlacement: String {
    case hint
    case streak

    var unitID: String {
        switch self {
        case .hint: return AdUnitIDs.rewardedHint
        case .streak: return AdUnitIDs.rewardedStreak
        }
    }
}

/// Finds the view controller to present full-screen content from.
@MainActor
enum TopViewController {
    static func find() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = scenes.flatMap(\.windows)
        let window = windows.first(where: \.isKeyWindow) ?? windows.first
        var top = window?.rootViewController
        while let presented = top?.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        return top
    }
}

/// Consent, loading and showing ads. Only GameModel decides when an ad may
/// show (through AdPolicy); this class never shows one on its own.
@MainActor
final class AdsManager: NSObject {
    static let shared = AdsManager()

    private var isStarted = false
    private var removeAds = false

    private var interstitial: InterstitialAd?
    private var isLoadingInterstitial = false
    private var rewardedAds: [AdPlacement: RewardedAd] = [:]
    private var loadingRewarded: Set<AdPlacement> = []

    private var dismissContinuation: CheckedContinuation<Void, Never>?
    private var rewardEarned = false
    private var presentationFailed = false

    func isRewardedReady(_ placement: AdPlacement) -> Bool {
        rewardedAds[placement] != nil
    }

    /// Remove Ads owners never load interstitials. Rewarded ads stay optional.
    func setRemoveAds(_ value: Bool) {
        removeAds = value
        if value {
            interstitial = nil
        } else {
            loadInterstitial()
        }
    }

    // MARK: Start

    /// Gathers consent (UMP), then starts the SDK and preloads one
    /// interstitial and one rewarded ad. Safe to call more than once.
    func start() async {
        guard !isStarted else { return }
        await gatherConsent()
        guard canRequestAds() else { return }
        configureRequests()
        await startSDK()
        isStarted = true
        loadInterstitial()
        loadRewarded(.hint)
    }

    // SDK: verify on build
    private func gatherConsent() async {
        let parameters = UMPRequestParameters()
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            UMPConsentInformation.sharedInstance.requestConsentInfoUpdate(with: parameters) { error in
                #if DEBUG
                if let error { print("[ads] consent info update failed: \(error)") }
                #endif
                continuation.resume()
            }
        }
        let presenter = TopViewController.find()
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            UMPConsentForm.loadAndPresentIfRequired(from: presenter) { error in
                #if DEBUG
                if let error { print("[ads] consent form failed: \(error)") }
                #endif
                continuation.resume()
            }
        }
    }

    // SDK: verify on build
    private func canRequestAds() -> Bool {
        UMPConsentInformation.sharedInstance.canRequestAds
    }

    // SDK: verify on build
    private func configureRequests() {
        MobileAds.shared.requestConfiguration.maxAdContentRating = .general
    }

    // SDK: verify on build
    private func startSDK() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            MobileAds.shared.start { _ in
                continuation.resume()
            }
        }
    }

    // MARK: Loading

    // SDK: verify on build
    private func loadInterstitial() {
        guard isStarted, !removeAds, interstitial == nil, !isLoadingInterstitial, canRequestAds() else { return }
        isLoadingInterstitial = true
        InterstitialAd.load(with: AdUnitIDs.interstitial, request: Request()) { [weak self] ad, error in
            Task { @MainActor in
                guard let self else { return }
                self.isLoadingInterstitial = false
                if let error {
                    #if DEBUG
                    print("[ads] interstitial failed to load: \(error)")
                    #endif
                    return
                }
                if !self.removeAds { self.interstitial = ad }
            }
        }
    }

    /// Loads a rewarded ad for a placement if none is waiting.
    func preloadRewarded(_ placement: AdPlacement) {
        loadRewarded(placement)
    }

    // SDK: verify on build
    private func loadRewarded(_ placement: AdPlacement) {
        guard isStarted, rewardedAds[placement] == nil, !loadingRewarded.contains(placement), canRequestAds() else { return }
        loadingRewarded.insert(placement)
        RewardedAd.load(with: placement.unitID, request: Request()) { [weak self] ad, error in
            Task { @MainActor in
                guard let self else { return }
                self.loadingRewarded.remove(placement)
                if let error {
                    #if DEBUG
                    print("[ads] rewarded failed to load: \(error)")
                    #endif
                    return
                }
                self.rewardedAds[placement] = ad
            }
        }
    }

    // MARK: Showing

    /// Shows the preloaded interstitial, if any. Returns true when it was shown.
    @discardableResult
    func showInterstitial() async -> Bool {
        guard !removeAds, dismissContinuation == nil,
              let ad = interstitial, let presenter = TopViewController.find()
        else {
            loadInterstitial()
            return false
        }
        interstitial = nil
        presentationFailed = false
        ad.fullScreenContentDelegate = self
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            dismissContinuation = continuation
            present(interstitial: ad, from: presenter)
        }
        let shown = !presentationFailed
        if shown {
            Analytics.track(.adShown, ["format": "interstitial", "placement": "practice"])
        }
        loadInterstitial()
        return shown
    }

    /// Shows a rewarded ad. Returns true when the reward was earned.
    func showRewarded(placement: AdPlacement = .hint) async -> Bool {
        guard dismissContinuation == nil,
              let ad = rewardedAds[placement], let presenter = TopViewController.find()
        else {
            loadRewarded(placement)
            return false
        }
        rewardedAds[placement] = nil
        rewardEarned = false
        presentationFailed = false
        ad.fullScreenContentDelegate = self
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            dismissContinuation = continuation
            present(rewarded: ad, from: presenter)
        }
        if !presentationFailed {
            Analytics.track(.adShown, ["format": "rewarded", "placement": placement.rawValue])
        }
        loadRewarded(placement)
        return rewardEarned
    }

    // SDK: verify on build
    private func present(interstitial ad: InterstitialAd, from presenter: UIViewController) {
        ad.present(from: presenter)
    }

    // SDK: verify on build
    private func present(rewarded ad: RewardedAd, from presenter: UIViewController) {
        ad.present(from: presenter) { [weak self] in
            // The SDK calls this on the main thread.
            self?.rewardEarned = true
        }
    }

    fileprivate func finishPresentation(failed: Bool) {
        if failed { presentationFailed = true }
        let continuation = dismissContinuation
        dismissContinuation = nil
        continuation?.resume()
    }
}

// SDK: verify on build (delegate method names in Google Mobile Ads v12)
extension AdsManager: FullScreenContentDelegate {
    nonisolated func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        Task { @MainActor in
            self.finishPresentation(failed: false)
        }
    }

    nonisolated func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        Task { @MainActor in
            self.finishPresentation(failed: true)
        }
    }
}
