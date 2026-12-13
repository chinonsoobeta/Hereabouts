import XCTest
import StoreKit
import StoreKitTest
@testable import Localiser

@MainActor
final class SubscriptionTests: XCTestCase {
    private func session() throws -> SKTestSession {
        if #unavailable(iOS 27) { throw XCTSkip("iOS 26.5's local StoreKit test service rejects configuration (SKInternalErrorDomain 3). Verify on iOS 27.") }
        let file = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "Localiser", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: file)
        session.resetToDefaultState(); session.disableDialogs = true; session.clearTransactions()
        return session
    }

    /// StoreKit's test service applies changes a moment later, so check again until it has.
    private func eventually(_ pro: ProAccess, _ condition: () -> Bool) async throws {
        // Up to 15 seconds: after a long suite the test store can be slow to report a purchase.
        for _ in 0..<150 {
            await pro.refresh()
            if condition() { return }
            try await Task.sleep(for: .milliseconds(100))
        }
    }

    /// Unlimited is one purchase. Subscriptions are no longer offered, so the screen never loads them.
    func testOnlyTheLifetimePurchaseIsForSale() async throws {
        let session = try session()
        defer { session.clearTransactions(); session.resetToDefaultState() }
        XCTAssertEqual(ProAccess.productIDs, ["dev.hereabouts.pro.lifetime"], "The lifetime product ID never changes")
        let pro = ProAccess()
        await pro.loadProduct()
        let product = try XCTUnwrap(pro.product)
        XCTAssertEqual(product.id, ProPlan.lifetime.productID)
        XCTAssertEqual(product.type, .nonConsumable)
        XCTAssertNil(product.subscription)
        XCTAssertEqual(product.displayPrice, "$9.99", "The local StoreKit file matches the price")
        XCTAssertTrue(product.isFamilyShareable)
    }

    /// Someone who subscribed before Unlimited became a single purchase keeps it while the subscription is live, and
    /// everything stays readable, editable and exportable once it ends (pricing change, Dec 2026).
    func testALegacySubscriptionStillUnlocksAndItsEndKeepsTheNotebook() async throws {
        let session = try session()
        defer { session.clearTransactions(); session.resetToDefaultState() }
        let pro = ProAccess()
        await pro.loadProduct()
        let yearly = try await session.buyProduct(identifier: ProPlan.yearly.productID)
        try await eventually(pro) { pro.unlocked }
        XCTAssertTrue(pro.unlocked, "A live subscription bought before the change still counts")
        XCTAssertEqual(pro.standing?.plan, .yearly)

        let store = try LocaliserStore(inMemory: true)
        for index in 0..<(CreationKind.item.freeLimit + 2) {
            XCTAssertTrue(pro.allows(.item, count: store.activeItemCount))
            try store.addItem(name: "Thing \(index)")
        }
        try session.refundTransaction(identifier: UInt(yearly.id))
        try await eventually(pro) { !pro.unlocked }
        XCTAssertFalse(pro.unlocked)
        XCTAssertNil(pro.standing)
        XCTAssertTrue(pro.lapsed)
        XCTAssertFalse(pro.allows(.item, count: store.activeItemCount))
        XCTAssertEqual(store.items.count, CreationKind.item.freeLimit + 2, "Nothing is taken away")
        let first = try XCTUnwrap(store.items.first)
        try store.editItem(first, name: "Still editable", place: nil, notes: "", aliases: "", photo: nil)
        XCTAssertEqual(first.name, "Still editable")
        XCTAssertEqual(try store.backup().records.filter { $0.entity != "Home" }.count, CreationKind.item.freeLimit + 2)
    }

    func testAnExpiredLegacySubscriptionDoesNotUnlock() async throws {
        let session = try session()
        defer { session.clearTransactions(); session.resetToDefaultState() }
        let pro = ProAccess()
        await pro.loadProduct()
        _ = try await session.buyProduct(identifier: ProPlan.monthly.productID)
        try await eventually(pro) { pro.unlocked }
        XCTAssertTrue(pro.unlocked)
        try session.expireSubscription(productIdentifier: ProPlan.monthly.productID)
        try await eventually(pro) { !pro.unlocked }
        XCTAssertFalse(pro.unlocked, "An expired subscription never unlocks")
        XCTAssertTrue(pro.lapsed)
    }

    func testRefundLocks() async throws {
        let session = try session()
        defer { session.clearTransactions(); session.resetToDefaultState() }
        let pro = ProAccess()
        await pro.loadProduct()

        let yearly = try await session.buyProduct(identifier: ProPlan.yearly.productID)
        try await eventually(pro) { pro.unlocked }
        XCTAssertEqual(pro.standing?.plan, .yearly)
        try session.refundTransaction(identifier: UInt(yearly.id))
        try await eventually(pro) { !pro.unlocked }
        XCTAssertFalse(pro.unlocked)
    }

    func testLifetimeOutlastsASubscription() async throws {
        let session = try session()
        defer { session.clearTransactions(); session.resetToDefaultState() }
        let pro = ProAccess()
        await pro.loadProduct()
        _ = try await session.buyProduct(identifier: ProPlan.monthly.productID)
        _ = try await session.buyProduct(identifier: ProPlan.lifetime.productID)
        try await eventually(pro) { pro.standing?.plan == .lifetime }
        XCTAssertEqual(pro.standing?.plan, .lifetime)
        await pro.checkRenewingSubscription()
        XCTAssertTrue(pro.subscribedAlongsideLifetime, "Someone paying twice is told to cancel")
        try session.expireSubscription(productIdentifier: ProPlan.monthly.productID)
        try await Task.sleep(for: .milliseconds(500))
        await pro.refresh()
        XCTAssertTrue(pro.unlocked)
        XCTAssertEqual(pro.standing?.plan, .lifetime)
    }

    /// Getting Unlimited another way doesn't stop a free trial from renewing, so the warning before it does has to stay.
    func testATrialThatRenewsIsStillWarnedAboutNextToALifetimePurchase() async throws {
        let session = try session()
        defer { session.clearTransactions(); session.resetToDefaultState() }
        let pro = ProAccess()
        await pro.loadProduct()
        _ = try await session.buyProduct(identifier: ProPlan.yearly.productID)
        try await eventually(pro) { pro.standing?.inTrial == true }
        XCTAssertEqual(pro.renewingTrial?.plan, .yearly)
        _ = try await session.buyProduct(identifier: ProPlan.lifetime.productID)
        try await eventually(pro) { pro.standing?.plan == .lifetime }
        XCTAssertEqual(pro.standing?.plan, .lifetime)
        XCTAssertEqual(pro.renewingTrial?.plan, .yearly, "It still turns into a paid plan")
        XCTAssertNotNil(pro.renewingTrial?.periodEnd)
        try session.disableAutoRenewForTransaction(identifier: UInt(try XCTUnwrap(session.allTransactions().first { $0.productIdentifier == ProPlan.yearly.productID }).identifier))
        try await eventually(pro) { pro.renewingTrial == nil }
        XCTAssertNil(pro.renewingTrial, "Canceled, so there's nothing to warn about")
    }

    /// When the App Store can't say how a subscription stands, only a period that hasn't ended counts.
    func testASubscriptionWithoutAStatusCountsOnlyUntilItExpires() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertTrue(ProAccess.subscriptionCounts(state: nil, expires: now.addingTimeInterval(60), now: now))
        XCTAssertFalse(ProAccess.subscriptionCounts(state: nil, expires: now.addingTimeInterval(-60), now: now))
        XCTAssertFalse(ProAccess.subscriptionCounts(state: nil, expires: nil, now: now))
        XCTAssertTrue(ProAccess.subscriptionCounts(state: .inGracePeriod, expires: now.addingTimeInterval(-60), now: now))
        for ended in [Product.SubscriptionInfo.RenewalState.expired, .revoked, .inBillingRetryPeriod] {
            XCTAssertFalse(ProAccess.subscriptionCounts(state: ended, expires: now.addingTimeInterval(60), now: now))
        }
    }

    /// The paywall only says how many things there are when that's the number that filled the notebook.
    func testThePaywallCountIsTheRealOne() {
        let limit = CreationKind.item.freeLimit
        XCTAssertEqual(UnlimitedReason.things.detail(things: limit), "You've written down \(limit) things, as many as the free notebook holds.")
        for other in [limit - 1, limit + 15] { XCTAssertEqual(UnlimitedReason.things.detail(things: other), "The free notebook holds \(limit) things.") }
    }

    func testFailedRenewalInGracePeriodStaysUnlocked() async throws {
        let session = try session()
        defer { session.clearTransactions(); session.resetToDefaultState() }
        session.billingGracePeriodIsEnabled = true
        session.shouldEnterBillingRetryOnRenewal = true
        let pro = ProAccess()
        await pro.loadProduct()
        _ = try await session.buyProduct(identifier: ProPlan.monthly.productID)
        try await eventually(pro) { pro.unlocked }
        try session.forceRenewalOfSubscription(productIdentifier: ProPlan.monthly.productID)
        // Wait until the App Store says it's in the grace period, or this would only check the period already paid for.
        let product = try await Product.products(for: [ProPlan.monthly.productID]).first
        let subscription = try XCTUnwrap(product?.subscription)
        var state: Product.SubscriptionInfo.RenewalState?
        for _ in 0..<150 {
            state = try await subscription.status.first?.state
            if state == .inGracePeriod { break }
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertEqual(state, .inGracePeriod)
        await pro.refresh()
        XCTAssertTrue(pro.unlocked, "A card problem during a legacy subscription's grace period doesn't take Unlimited away")
    }

    /// When the App Store itself fails, the Unlimited screen says so in the app's words, never the system's.
    func testAppStoreFailuresUseTheAppsOwnWords() async throws {
        let session = try session()
        defer { session.clearTransactions(); session.resetToDefaultState() }
        let offline = StoreKitError.networkError(URLError(.notConnectedToInternet))
        let pro = ProAccess()
        await pro.loadProduct()
        XCTAssertNotNil(pro.product)

        try await session.setSimulatedError(.generic(offline), forAPI: .purchase)
        await pro.purchase()
        try await session.setSimulatedError(nil, forAPI: .purchase)
        XCTAssertEqual(pro.message, PlainWords.purchaseNotFinished.text)
        XCTAssertFalse(pro.unlocked)

        try await session.setSimulatedError(.generic(offline), forAPI: .appStoreSync)
        await pro.restorePurchases()
        try await session.setSimulatedError(nil, forAPI: .appStoreSync)
        XCTAssertEqual(pro.message, PlainWords.storeNotReached.text)

        try await session.setSimulatedError(.generic(offline), forAPI: .loadProducts)
        let unreachable = ProAccess()
        await unreachable.loadProduct()
        try await session.setSimulatedError(nil, forAPI: .loadProducts)
        XCTAssertTrue(unreachable.productChecked)
        XCTAssertNil(unreachable.product)
        XCTAssertNil(unreachable.message, "The Unlimited screen has its own line when there is nothing to buy")
    }

    /// Restore purchases can ask for the Apple Account password. Closing that prompt isn't a failure, so nothing is
    /// reported as one. (A canceled purchase never arrives as an error: it is one of the purchase's own results.)
    func testCancelingTheAppleAccountPromptIsNotAFailure() async throws {
        let session = try session()
        defer { session.clearTransactions(); session.resetToDefaultState() }
        let pro = ProAccess()
        await pro.loadProduct()

        try await session.setSimulatedError(.generic(.userCancelled), forAPI: .appStoreSync)
        await pro.restorePurchases()
        try await session.setSimulatedError(nil, forAPI: .appStoreSync)
        XCTAssertNil(pro.message, "Nothing went wrong, so there is nothing to say")
        XCTAssertFalse(pro.unlocked)
    }

    func testStandingSummaries() throws {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = .current
        let end = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 12, hour: 12)))
        let day = end.formatted(.dateTime.day().month(.abbreviated))
        XCTAssertEqual(ProStanding(plan: .lifetime).summary, "Unlimited. Paid once.")
        XCTAssertEqual(ProStanding(plan: .lifetime, familyShared: true).summary, "Unlimited. Shared by your family.")
        XCTAssertEqual(ProStanding(plan: .yearly, periodEnd: end).summary, "Unlimited, subscription renews \(day)")
        XCTAssertEqual(ProStanding(plan: .yearly, periodEnd: end, willRenew: false).summary, "Unlimited until \(day). It won't renew.")
        XCTAssertEqual(ProStanding(plan: .monthly, periodEnd: end, inTrial: true).summary, "Free trial, ends \(day)")
        XCTAssertEqual(ProStanding(plan: .yearly, periodEnd: end, familyShared: true).summary, "Unlimited, subscription renews \(day). Shared by your family.")
    }

    /// The "Your plan" card: which plan, and its facts one to a line (owner, 10 Nov). No prices: the price for sale is
    /// on the button, from the App Store, and a legacy subscription's price is on the App Store's own subscription page.
    func testPlanCard() throws {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = .current
        let end = try XCTUnwrap(calendar.date(from: DateComponents(year: 2027, month: 11, day: 12, hour: 12)))
        let day = PlanCard.date(end)
        let things = CreationKind.item.freeLimit

        let free = PlanCard.make(standing: nil, lapsed: false, counts: .init(things: 9, kits: 1, homes: 1))
        XCTAssertEqual(free.title, "Free")
        XCTAssertEqual(free.facts.map(\.name), ["Things", "Packing kits", "Homes"])
        XCTAssertEqual(free.facts.map(\.value), ["9 of \(things)", "1 of 1", "1 of 2"])
        XCTAssertEqual(free.facts.map(\.warning), [false, false, false], "At a limit isn't over it")
        XCTAssertNil(free.note)

        let lapsed = PlanCard.make(standing: nil, lapsed: true, counts: .init(things: things + 8, kits: 3, homes: 2))
        XCTAssertEqual(lapsed.title, "Free")
        XCTAssertEqual(lapsed.facts.map(\.warning), [true, true, false])
        XCTAssertEqual(lapsed.note, "Your subscription ended. Everything you saved is still here. You can still find, edit and export it.")

        let lifetime = PlanCard.make(standing: ProStanding(plan: .lifetime), lapsed: false, counts: .init())
        XCTAssertEqual(lifetime.title, "Unlimited")
        XCTAssertEqual(lifetime.facts.map(\.name), ["Paid", "Renews"])
        XCTAssertEqual(lifetime.facts.map(\.value), ["Once", "Never"])
        XCTAssertNil(lifetime.note)

        let shared = PlanCard.make(standing: ProStanding(plan: .lifetime, familyShared: true), lapsed: false, counts: .init())
        XCTAssertEqual(shared.facts.map(\.name), ["Shared by", "Paid", "Renews"])
        XCTAssertEqual(shared.facts.first?.value, "Your family")

        let yearly = PlanCard.make(standing: ProStanding(plan: .yearly, periodEnd: end), lapsed: false, counts: .init())
        XCTAssertEqual(yearly.title, "Unlimited")
        XCTAssertEqual(yearly.facts.map(\.name), ["Paid", "Renews"])
        XCTAssertEqual(yearly.facts.map(\.value), ["Yearly subscription", day])
        XCTAssertNil(yearly.note)

        let trial = PlanCard.make(standing: ProStanding(plan: .yearly, periodEnd: end, inTrial: true), lapsed: false, counts: .init())
        XCTAssertEqual(trial.title, "Unlimited, free trial")
        XCTAssertEqual(trial.facts.map(\.name), ["Trial ends"])
        XCTAssertEqual(trial.facts.map(\.value), [day])
        XCTAssertEqual(trial.note, "Cancel at least a day before it ends and you pay nothing.")

        let cancelledTrial = PlanCard.make(standing: ProStanding(plan: .yearly, periodEnd: end, inTrial: true, willRenew: false), lapsed: false, counts: .init())
        XCTAssertEqual(cancelledTrial.note, "It won't renew. After that you're on Free, and everything you've saved stays.")

        let ending = PlanCard.make(standing: ProStanding(plan: .monthly, periodEnd: end, willRenew: false), lapsed: false, counts: .init())
        XCTAssertEqual(ending.facts.map(\.name), ["Paid", "Ends"])
        XCTAssertEqual(ending.facts.map(\.value), ["Monthly subscription", day])
        XCTAssertEqual(ending.facts.map(\.warning), [false, true])
        XCTAssertEqual(ending.note, "It won't renew. After that you're on Free, and everything you've saved stays.")

        let family = PlanCard.make(standing: ProStanding(plan: .yearly, periodEnd: end, inTrial: true, familyShared: true), lapsed: false, counts: .init())
        XCTAssertEqual(family.facts.map(\.name), ["Shared by", "Trial ends"])
        XCTAssertNil(family.note, "Only the organizer can cancel")

        for card in [free, lapsed, lifetime, shared, yearly, trial, cancelledTrial, ending, family] {
            let text = ([card.title, card.note ?? ""] + card.facts.flatMap { [$0.name, $0.value] }).joined(separator: "\n")
            XCTAssertFalse(text.contains("·"), "No middle dots on the card (owner, 10 Nov): \(text)")
            XCTAssertFalse(text.contains("Pro"), "Pro is now called Unlimited: \(text)")
        }
    }

    func testPlansAndTrialReminder() throws {
        XCTAssertEqual(ProPlan(productID: "dev.hereabouts.pro.yearly"), .yearly)
        XCTAssertNil(ProPlan(productID: "dev.hereabouts.pro.weekly"))
        XCTAssertNil(ProPlan(productID: "other.pro.yearly"))
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 10, day: 12, hour: 9)))
        let end = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 10, day: 26, hour: 15)))
        let fire = try XCTUnwrap(TrialReminder.fireDate(trialEnd: end, now: now, calendar: calendar))
        XCTAssertEqual(calendar.dateComponents([.month, .day, .hour], from: fire), DateComponents(month: 10, day: 24, hour: 10))
        XCTAssertNil(TrialReminder.fireDate(trialEnd: calendar.date(byAdding: .day, value: 1, to: now)!, now: now, calendar: calendar))
    }
}
