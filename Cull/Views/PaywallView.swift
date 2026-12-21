import SwiftUI
import StoreKit

/// Slides up when someone without Cull Pro taps the filter button.
struct PaywallView: View {
    let store: SubscriptionStore
    /// Called after a successful purchase, so the filters can open.
    let onSubscribed: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.purchase) private var purchase

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 28) {
                    VStack(spacing: 12) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 40, weight: .semibold))
                            .foregroundStyle(Color.cullYellow)
                            .accessibilityHidden(true)

                        Text("Cullette Pro")
                            .font(.system(.largeTitle, design: .rounded, weight: .bold))
                            .foregroundStyle(Color.cullSand)

                        Text("Your camera roll is a game of roulette.")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }

                    VStack(alignment: .leading, spacing: 20) {
                        feature(
                            systemImage: "calendar",
                            title: "Pick your year",
                            detail: "Spin only 2020. Or last summer. Your call."
                        )
                        feature(
                            systemImage: "camera.viewfinder",
                            title: "Pick your poison",
                            detail: "Just screenshots. Just selfies. Just the 40-shot burst of your cat."
                        )
                        feature(
                            systemImage: "heart.slash",
                            title: "Protect the good ones",
                            detail: "Your favorites never land on the wheel."
                        )
                        feature(
                            systemImage: "square.and.arrow.up",
                            title: "Keep the keepers",
                            detail: "Text it, favorite it, or file it in an album without leaving the spin."
                        )
                    }

                    VStack(spacing: 10) {
                        Button {
                            Task {
                                if await store.purchase(using: purchase) {
                                    dismiss()
                                    onSubscribed()
                                }
                            }
                        } label: {
                            Group {
                                if store.isPurchasing {
                                    ProgressView().tint(.white)
                                } else {
                                    // Price stays on the button: Apple wants it
                                    // clear right where people tap to buy.
                                    VStack(spacing: 2) {
                                        Text("Subscribe for fewer surprises")
                                        Text(store.priceText)
                                            .font(.subheadline.weight(.medium))
                                            .opacity(0.85)
                                    }
                                }
                            }
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 56)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color.cullOrange)
                        .disabled(store.isPurchasing)

                        Button {
                            dismiss()
                        } label: {
                            Text("No thanks")
                                .font(.headline)
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .tint(Color.cullSeafoam)

                        // Apple requires the price, renewal terms, restore,
                        // and terms/privacy links on the subscribe screen.
                        Text("\(store.priceText), renews automatically until you cancel. Cancel anytime in Settings → Apple ID → Subscriptions.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.top, 4)

                        HStack(spacing: 16) {
                            Button("Restore Purchases") {
                                Task {
                                    await store.restore()
                                    if store.isPro {
                                        dismiss()
                                        onSubscribed()
                                    }
                                }
                            }
                            Link("Terms", destination: SubscriptionStore.termsURL)
                            Link("Privacy", destination: SubscriptionStore.privacyURL)
                        }
                        .font(.caption.weight(.medium))
                        .tint(Color.cullSeafoam)
                    }
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 24)
                .frame(minHeight: geometry.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Color.cullDarkBackground)
        .alert(
            "Cullette Pro",
            isPresented: Binding(
                get: { store.errorMessage != nil },
                set: { if !$0 { store.errorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.errorMessage ?? "")
        }
    }

    private func feature(systemImage: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: systemImage)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Color.cullSeafoam)
                .frame(width: 44, height: 44)
                .background(Color.cullSeafoam.opacity(0.14), in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
