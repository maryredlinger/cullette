import Foundation
import StoreKit
import SwiftUI
import Observation

/// Cullette Pro, a one-time purchase handled entirely by Apple.
///
/// There's no account or server: the user buys it once with their Apple ID,
/// and Apple tells the app (with a signed, on-device check) whether that
/// Apple ID owns it.
@Observable
final class SubscriptionStore {

    /// Must match the product created in App Store Connect
    /// (and in Cull.storekit for local testing).
    /// A non-consumable (one-time) purchase. It needs its own ID: App Store
    /// Connect never lets an ID be reused, even the old subscription's.
    static let productID = "com.cecala.cull.pro"

    /// Links shown on the paywall. Apple requires both before review.
    /// Apple's standard terms work until you have your own.
    static let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    /// Served by GitHub Pages from docs/privacy.html.
    static let privacyURL = URL(string: "https://maryredlinger.github.io/cullette/privacy.html")!

    private(set) var product: Product?
    private(set) var isPro = false
    private(set) var isPurchasing = false
    var errorMessage: String?

    private var updatesTask: Task<Void, Never>?

    init() {
        // Refunds and purchases made on another device arrive here while
        // the app is open.
        updatesTask = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let transaction) = update {
                    await transaction.finish()
                }
                await self?.refreshEntitlement()
            }
        }

        Task { await load() }
    }

    /// "$2.99", or a fallback while the price loads.
    var priceText: String {
        product?.displayPrice ?? "$2.99"
    }

    func load() async {
        do {
            product = try await Product.products(for: [Self.productID]).first
            #if DEBUG
            print("🛒 StoreKit: \(product == nil ? "product NOT found" : "loaded \(product!.displayName) \(product!.displayPrice)")")
            #endif
        } catch {
            product = nil
            #if DEBUG
            print("🛒 StoreKit error: \(error)")
            #endif
        }
        await refreshEntitlement()
    }

    /// Asks Apple whether this Apple ID owns Cullette Pro (and it wasn't refunded).
    func refreshEntitlement() async {
        var active = false

        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               transaction.productID == Self.productID,
               transaction.revocationDate == nil {
                active = true
            }
        }

        isPro = active || Self.debugUnlocked
    }

    /// Returns true if the user now owns Cullette Pro.
    ///
    /// Takes SwiftUI's purchase action (`@Environment(\.purchase)`) so
    /// StoreKit knows which screen to show its purchase sheet on. Calling
    /// `product.purchase()` directly from inside a sheet failed with
    /// ASDErrorDomain 1050.
    func purchase(using purchaseAction: PurchaseAction) async -> Bool {
        if product == nil { await load() }

        guard let product else {
            #if DEBUG
            errorMessage = """
            Couldn't find the product \(Self.productID).

            Testing: run from Xcode (⌘R) with Edit Scheme → Run → Options → StoreKit Configuration set to Cull.storekit.
            """
            #else
            errorMessage = "Cullette Pro isn't available right now. Please try again later."
            #endif
            return false
        }

        isPurchasing = true
        defer { isPurchasing = false }

        do {
            switch try await purchaseAction(product) {
            case .success(let verification):
                guard case .verified(let transaction) = verification else {
                    errorMessage = "Apple couldn't verify the purchase. Try Restore Purchases."
                    return false
                }
                await transaction.finish()
                await refreshEntitlement()
                return isPro
            case .userCancelled, .pending:
                return false
            @unknown default:
                return false
            }
        } catch {
            #if DEBUG
            errorMessage = "The purchase didn't go through.\n\n\(error)"
            #else
            errorMessage = "The purchase didn't go through. Please try again."
            #endif
            return false
        }
    }

    /// Required by Apple: brings back the purchase after a reinstall or
    /// on a new phone (usually automatic, but this forces a check).
    func restore() async {
        do {
            try await AppStore.sync()
        } catch {
            // Cancelled sign-in; nothing to report.
        }
        await refreshEntitlement()

        if !isPro {
            errorMessage = "No Cullette Pro purchase was found for this Apple ID."
        }
    }

    // MARK: - Debug

    /// Debug builds only: launch with `-CullDebugPro YES` to act as a
    /// Pro owner (handy when running outside Xcode, where the local
    /// StoreKit test file isn't used).
    private static var debugUnlocked: Bool {
        #if DEBUG
        return UserDefaults.standard.bool(forKey: "CullDebugPro")
        #else
        return false
        #endif
    }
}
