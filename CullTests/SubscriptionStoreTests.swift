import Testing
import Foundation
import StoreKit
import StoreKitTest
@testable import Cull

/// Cullette Pro subscription, using Apple's StoreKit test session and the
/// same Cull.storekit file the app uses when run from Xcode. Nothing is
/// charged. (Restore Purchases isn't tested here: it asks the App Store to
/// sync, which needs a signed-in person.)
///
/// Runs one test at a time because they share one test store.
@MainActor
@Suite(
    .serialized,
    // Apple's StoreKit test session can't start when tests are run from the
    // command line here (SKInternalErrorDomain 3), and the first test then
    // waits forever. Purchases were checked by hand in the iPhone simulator
    // instead. Turn this back on to try running them from Xcode with ⌘U.
    .disabled("StoreKit test session unavailable from the command line")
)
struct SubscriptionStoreTests {

    private let session: SKTestSession

    init() throws {
        // Cull.storekit is bundled with the tests (it lives in CullTests/).
        session = try SKTestSession(configurationFileNamed: "Cull")
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true

        // Make sure the debug "pretend I'm subscribed" switch is off.
        UserDefaults.standard.removeObject(forKey: "CullDebugPro")
    }

    @Test func productLoadsWithPrice() async {
        let store = SubscriptionStore()
        await store.load()

        let product = store.product
        #expect(product?.id == SubscriptionStore.productID)
        #expect(product?.displayPrice == "$0.99")
        #expect(store.priceText == "$0.99/month")
    }

    @Test func newUserIsNotPro() async {
        let store = SubscriptionStore()
        await store.load()
        #expect(store.isPro == false)
    }

    @Test func subscribingUnlocksPro() async throws {
        let store = SubscriptionStore()
        await store.load()
        #expect(store.isPro == false)

        try await session.buyProduct(identifier: SubscriptionStore.productID)
        await store.refreshEntitlement()

        #expect(store.isPro)
    }

    @Test func expiredSubscriptionLocksProAgain() async throws {
        let store = SubscriptionStore()
        try await session.buyProduct(identifier: SubscriptionStore.productID)
        await store.refreshEntitlement()
        #expect(store.isPro)

        try session.expireSubscription(productIdentifier: SubscriptionStore.productID)
        await store.refreshEntitlement()

        #expect(store.isPro == false)
    }

    @Test func refundedSubscriptionLocksProAgain() async throws {
        let store = SubscriptionStore()
        let transaction = try await session.buyProduct(identifier: SubscriptionStore.productID)
        await store.refreshEntitlement()
        #expect(store.isPro)

        try session.refundTransaction(identifier: UInt(transaction.id))
        await store.refreshEntitlement()

        #expect(store.isPro == false)
    }

    @Test func existingSubscriptionIsFoundOnLaunch() async throws {
        try await session.buyProduct(identifier: SubscriptionStore.productID)

        // A fresh store, like opening the app on a new phone or after a
        // reinstall: Apple already knows this Apple ID is subscribed.
        let store = SubscriptionStore()
        await store.load()

        #expect(store.isPro)
    }
}
