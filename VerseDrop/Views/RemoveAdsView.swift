import SwiftUI

/// One-time purchase sheet. The price always comes from StoreKit.
@MainActor
struct RemoveAdsView: View {
    @Environment(GameModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 52))
                        .foregroundStyle(Palette.accent)
                        .padding(.top, 12)
                        .accessibilityHidden(true)

                    Text(title)
                        .font(.title.bold())
                        .multilineTextAlignment(.center)

                    VStack(alignment: .leading, spacing: 16) {
                        benefit("xmark.rectangle", "No ads between practice levels")
                        benefit("lightbulb", "3 free hints a day instead of 2")
                        benefit("flame", "Keep a broken streak without watching an ad")
                        benefit("sun.max", "The daily verse stays ad-free for everyone, always")
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(Palette.card)
                    )

                    if let error = model.store.lastError {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }

                    Button {
                        Task { await model.store.purchaseRemoveAds() }
                    } label: {
                        HStack {
                            if model.store.isPurchasing { ProgressView() }
                            Text(buyTitle)
                                .font(.headline)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(model.store.removeAdsProduct == nil || model.store.isPurchasing)

                    Button {
                        Task { await model.store.restorePurchases() }
                    } label: {
                        if model.store.isRestoring {
                            ProgressView()
                        } else {
                            Text("Restore Purchases")
                        }
                    }
                    .disabled(model.store.isRestoring)

                    Text("One-time purchase. No subscription.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(24)
            }
            .background(Palette.background.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .onAppear {
            Analytics.track(.removeAdsViewed)
            if model.store.removeAdsProduct == nil {
                Task { await model.store.loadProducts() }
            }
        }
        .onChange(of: model.store.hasRemoveAds) { _, owned in
            if owned { dismiss() }
        }
    }

    private var title: String {
        if let price = model.store.removeAdsProduct?.displayPrice {
            return "Remove ads for \(price)"
        }
        return "Remove ads"
    }

    private var buyTitle: String {
        if let price = model.store.removeAdsProduct?.displayPrice {
            return "Buy for \(price)"
        }
        return "Loading price…"
    }

    private func benefit(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Image(systemName: symbol)
                .foregroundStyle(Palette.accent)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
