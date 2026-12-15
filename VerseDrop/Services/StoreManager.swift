import Foundation
import Observation
import StoreKit

/// StoreKit 2 for the one product: Remove Ads (non-consumable).
@Observable
@MainActor
final class StoreManager {
    static let removeAdsID = "com.franchiz.versedrop.removeads"

    private(set) var removeAdsProduct: Product? = nil
    /// Cached between launches so ads don't flash before entitlements load.
    private(set) var hasRemoveAds: Bool
    private(set) var isPurchasing = false
    private(set) var isRestoring = false
    var lastError: String? = nil

    @ObservationIgnored private var updatesTask: Task<Void, Never>?

    init() {
        hasRemoveAds = UserDefaults.standard.bool(forKey: AppKeys.removeAdsCached)
        AdsManager.shared.setRemoveAds(hasRemoveAds)
    }

    /// Listens for transactions, loads the product and checks entitlements.
    func start() async {
        if updatesTask == nil {
            updatesTask = Task { [weak self] in
                for await update in StoreKit.Transaction.updates {
                    await self?.handle(update)
                }
            }
        }
        await loadProducts()
        await refreshEntitlements()
    }

    func loadProducts() async {
        do {
            removeAdsProduct = try await Product.products(for: [Self.removeAdsID]).first
        } catch {
            #if DEBUG
            print("[store] products failed: \(error)")
            #endif
        }
    }

    func refreshEntitlements() async {
        var owned = false
        for await result in StoreKit.Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               transaction.productID == Self.removeAdsID,
               transaction.revocationDate == nil {
                owned = true
            }
        }
        setOwned(owned)
    }

    /// Returns true when the purchase went through.
    @discardableResult
    func purchaseRemoveAds() async -> Bool {
        lastError = nil
        if removeAdsProduct == nil { await loadProducts() }
        guard let product = removeAdsProduct else {
            lastError = "The App Store isn't reachable right now. Please try again."
            return false
        }
        isPurchasing = true
        defer { isPurchasing = false }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                switch verification {
                case .verified(let transaction):
                    await transaction.finish()
                    setOwned(true)
                    Analytics.track(.removeAdsPurchased)
                    return true
                case .unverified:
                    lastError = "We couldn't verify that purchase with the App Store."
                    return false
                }
            case .userCancelled:
                return false
            case .pending:
                lastError = "Your purchase is waiting for approval. Ads will turn off once it's approved."
                return false
            @unknown default:
                return false
            }
        } catch {
            lastError = "The purchase didn't go through. Please try again."
            return false
        }
    }

    func restorePurchases() async {
        lastError = nil
        isRestoring = true
        defer { isRestoring = false }
        do {
            try await AppStore.sync()
        } catch {
            // The user may have cancelled the App Store sign-in; still check local entitlements.
        }
        await refreshEntitlements()
        if hasRemoveAds {
            Analytics.track(.purchaseRestored)
        } else {
            lastError = "No earlier purchase was found for this Apple Account."
        }
    }

    private func handle(_ result: VerificationResult<StoreKit.Transaction>) async {
        guard case .verified(let transaction) = result else { return }
        if transaction.productID == Self.removeAdsID {
            setOwned(transaction.revocationDate == nil)
        }
        await transaction.finish()
    }

    private func setOwned(_ owned: Bool) {
        guard owned != hasRemoveAds else { return }
        hasRemoveAds = owned
        UserDefaults.standard.set(owned, forKey: AppKeys.removeAdsCached)
        AdsManager.shared.setRemoveAds(owned)
    }
}
