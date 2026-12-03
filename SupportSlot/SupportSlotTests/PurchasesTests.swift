import XCTest
import StoreKit
import StoreKitTest
@testable import SupportSlot

final class PlanRulesTests: XCTestCase {
    func testFreePromoterGetsOneOpenListing() {
        XCTAssertTrue(PlanRules.canPostAnother(openListings: 0, hasTeam: false))
        XCTAssertFalse(PlanRules.canPostAnother(openListings: 1, hasTeam: false))
        XCTAssertFalse(PlanRules.canPostAnother(openListings: 5, hasTeam: false))
        XCTAssertTrue(PlanRules.canPostAnother(openListings: 50, hasTeam: true))
    }

    func testPurchaseOnlyCountsForTheAccountItWasBoughtOn() {
        let a = UUID(), b = UUID()
        XCTAssertTrue(PlanRules.entitlementApplies(token: a, user: a))
        XCTAssertFalse(PlanRules.entitlementApplies(token: a, user: b))
        XCTAssertFalse(PlanRules.entitlementApplies(token: nil, user: a))
        XCTAssertFalse(PlanRules.entitlementApplies(token: a, user: nil))
    }

    func testRefundedOrExpiredIsNotActive() {
        let now = Date()
        XCTAssertTrue(PlanRules.isActive(revoked: false, expires: nil, now: now))
        XCTAssertTrue(PlanRules.isActive(revoked: false, expires: now.addingTimeInterval(60), now: now))
        XCTAssertFalse(PlanRules.isActive(revoked: false, expires: now.addingTimeInterval(-1), now: now))
        XCTAssertFalse(PlanRules.isActive(revoked: true, expires: nil, now: now))
    }
}

/// Runs Apple's purchase flow against a local StoreKit configuration (no real money, no network).
@MainActor
final class PurchaseStoreTests: XCTestCase {
    private func session() throws -> SKTestSession {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Config/SupportSlot.storekit")
        let s = try SKTestSession(contentsOf: url)
        s.resetToDefaultState(); s.clearTransactions(); s.disableDialogs = true
        return s
    }

    func testProductsLoadWithTheAgreedPrices() async throws {
        _ = try session()
        let store = PurchaseStore()
        await store.loadProducts()
        XCTAssertEqual(store.products[ProductID.teamMonthly]?.displayPrice, "£19.99")
        XCTAssertEqual(store.products[ProductID.teamYearly]?.displayPrice, "£49.99")
    }

    func testBuyingTeamUnlocksItOnlyForTheBuyer() async throws {
        _ = try session()
        let store = PurchaseStore()
        let me = UUID()
        await store.setUser(me)
        await store.loadProducts()
        let product = try XCTUnwrap(store.products[ProductID.teamMonthly])
        XCTAssertFalse(store.hasTeam)
        let outcome = await store.purchase(product)
        XCTAssertEqual(outcome, .purchased)
        XCTAssertTrue(store.hasTeam)
        await store.setUser(UUID())                 // someone else logs in on the same phone
        XCTAssertFalse(store.hasTeam)
        await store.setUser(me)                     // and back again
        XCTAssertTrue(store.hasTeam)
    }

    func testYearlyTeamSubscriptionUnlocksTeam() async throws {
        _ = try session()
        let store = PurchaseStore()
        await store.setUser(UUID())
        await store.loadProducts()
        let outcome = await store.purchase(try XCTUnwrap(store.products[ProductID.teamYearly]))
        XCTAssertEqual(outcome, .purchased)
        XCTAssertTrue(store.hasTeam)
    }

    func testCannotBuyWhileLoggedOut() async throws {
        _ = try session()
        let store = PurchaseStore()
        await store.loadProducts()
        let outcome = await store.purchase(try XCTUnwrap(store.products[ProductID.teamMonthly]))
        XCTAssertEqual(outcome, .failed("Log in to buy this."))
        XCTAssertFalse(store.hasTeam)
    }
}
