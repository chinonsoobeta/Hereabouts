import StoreKit
import Observation
import UserNotifications

enum CreationKind {
    case item, kit, home
    /// Free allowance. Hereabouts Unlimited removes all three limits; nothing else is gated, backups included.
    var freeLimit: Int { switch self { case .item: Self.freeThings; case .kit: 1; case .home: 2 } }

    /// 25 in TestFlight and App Store builds. Builds installed straight onto a phone set `HEREABOUTS_FREE_THINGS=200`,
    /// because they can't buy Unlimited.
    static let freeThings: Int = {
        let raw = Bundle.main.object(forInfoDictionaryKey: "HereaboutsFreeThings") as? String ?? ""
        return Int(raw).flatMap { $0 > 0 ? $0 : nil } ?? 25
    }()
}

/// The ways to have Hereabouts Unlimited (called Pro until Dec 2026). Lifetime, a one-off purchase, is the only one for
/// sale. Monthly and yearly are subscriptions from before then: a live one still unlocks, so they stay recognised.
enum ProPlan: String, CaseIterable, Identifiable, Sendable {
    case yearly, monthly, lifetime
    /// Product IDs start with the bundle ID. Change this one prefix if the bundle ID changes before launch.
    static let prefix = "dev.hereabouts.pro."
    var id: String { rawValue }
    var productID: String { Self.prefix + rawValue }
    init?(productID: String) {
        guard productID.hasPrefix(Self.prefix) else { return nil }
        self.init(rawValue: String(productID.dropFirst(Self.prefix.count)))
    }
    var name: String { switch self { case .yearly: String(localized: "Yearly"); case .monthly: String(localized: "Monthly"); case .lifetime: String(localized: "Lifetime") } }
    var isSubscription: Bool { self != .lifetime }
}

/// What the person has right now, as the Unlimited screen describes it.
struct ProStanding: Equatable, Sendable {
    var plan: ProPlan
    /// When the current period ends. Nil for lifetime.
    var periodEnd: Date?
    var inTrial = false
    var willRenew = true
    var familyShared = false
}

@MainActor @Observable final class ProAccess {
    /// Only the lifetime purchase is loaded and sold. Its product ID is the one it has always had.
    static var productIDs: [String] { [ProPlan.lifetime.productID] }
    private(set) var unlocked = false
    private(set) var standing: ProStanding?
    /// A subscription that has ended, so the Unlimited screen can say nothing was lost.
    private(set) var lapsed = false
    /// Their own free trial, when it's about to turn into a paid subscription. Having Unlimited another way doesn't stop that.
    private(set) var renewingTrial: ProStanding?
    /// Hereabouts Unlimited, as the App Store sells it here. Its price is always the App Store's own, never written in the app.
    private(set) var product: Product?
    /// Whether the App Store has answered at least once. Until then the Unlimited screen waits rather than saying it isn't for sale.
    private(set) var productChecked = false
    private(set) var busy = false
    var message: String?

    func allows(_ kind: CreationKind, count: Int) -> Bool {
        unlocked || count < kind.freeLimit
    }

    func refresh() async {
        var best: ProStanding?, trial: ProStanding?, trialUnsure = false
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result, transaction.revocationDate == nil,
                  let plan = ProPlan(productID: transaction.productID) else { continue }
            var found = ProStanding(plan: plan, periodEnd: transaction.expirationDate, familyShared: transaction.ownershipType == .familyShared)
            if plan.isSubscription {
                // A legacy subscription counts while it is subscribed or in its billing grace period, never once it has
                // expired or been revoked. The entitlement list can lag behind an expiry; the subscription's own status is current.
                let status = await status(of: transaction)
                guard Self.subscriptionCounts(state: status?.state, expires: transaction.expirationDate) else { continue }
                found.inTrial = transaction.offer?.type == .introductory
                if case .verified(let renewal)? = status?.renewalInfo {
                    found.willRenew = renewal.willAutoRenew
                    if found.inTrial, found.willRenew, !found.familyShared { trial = found }
                } else if found.inTrial, !found.familyShared { trialUnsure = true }
            }
            // Lifetime outranks any subscription; otherwise keep the one that runs longest.
            if best?.plan != .lifetime, plan == .lifetime || (found.periodEnd ?? .distantFuture) > (best?.periodEnd ?? .distantPast) { best = found }
        }
        standing = best
        unlocked = best != nil
        NotebookFile.sharedDefaults()?.set(unlocked, forKey: NotebookFile.proUnlockedKey)
        if best == nil { lapsed = await hadSubscription() } else { lapsed = false }
        // Someone still in a free trial from before the change is reminded before it turns into a paid subscription. When the
        // App Store can't say whether it renews, what was last known stands: no new warning, and an earlier one isn't dropped.
        guard !trialUnsure else { return }
        renewingTrial = trial
        TrialReminder.update(trial)
    }

    /// Subscribed or in its billing grace period. When the App Store can't say which, only a period that hasn't ended counts.
    static func subscriptionCounts(state: Product.SubscriptionInfo.RenewalState?, expires: Date?, now: Date = .now) -> Bool {
        if let state { return [.subscribed, .inGracePeriod].contains(state) }
        return expires.map { $0 > now } ?? false
    }

    private func status(of transaction: Transaction) async -> Product.SubscriptionInfo.Status? {
        guard let groupID = transaction.subscriptionGroupID, let statuses = try? await Product.SubscriptionInfo.status(for: groupID) else { return nil }
        return statuses.first { status in
            if case .verified(let renewal) = status.renewalInfo { return renewal.originalTransactionID == transaction.originalID }
            return false
        }
    }

    private func hadSubscription() async -> Bool {
        for await result in Transaction.all {
            if case .verified(let transaction) = result, ProPlan(productID: transaction.productID)?.isSubscription == true { return true }
        }
        return false
    }

    func observeTransactions() async {
        await refresh()
        for await result in Transaction.updates {
            guard !Task.isCancelled else { return }
            if case .verified(let transaction) = result, ProPlan(productID: transaction.productID) != nil {
                await refresh()
                await transaction.finish()
            }
        }
    }

    func loadProduct() async {
        defer { productChecked = true }
        do {
            product = try await Product.products(for: Self.productIDs).first { $0.id == ProPlan.lifetime.productID }
        } catch {} // Missing or unreachable: the Unlimited screen says so itself.
    }

    func purchase() async {
        guard !busy, let product else { return }
        busy = true; message = nil
        defer { busy = false }
        do {
            switch try await product.purchase() {
            case .success(let result):
                guard case .verified(let transaction) = result else { message = String(localized: "The App Store couldn't confirm that purchase. Try Restore purchase."); return }
                await refresh(); await transaction.finish()
                message = unlocked ? String(localized: "You have Hereabouts Unlimited.") : String(localized: "The App Store hasn't confirmed your purchase yet. Try Restore purchase in a moment.")
            case .userCancelled: message = String(localized: "Purchase canceled. You weren't charged.")
            case .pending: message = String(localized: "Waiting for approval. You can keep using the free notebook.")
            @unknown default: message = String(localized: "Couldn't confirm what happened. Try Restore purchase.")
            }
        } catch { message = error.plainMessage(or: .purchaseNotFinished) }
    }

    func restorePurchases() async {
        guard !busy else { return }
        busy = true; message = nil
        defer { busy = false }
        do { try await AppStore.sync(); await refresh(); message = unlocked ? String(localized: "Hereabouts Unlimited restored.") : String(localized: "No Hereabouts Unlimited purchase was found for this Apple Account.") }
        catch StoreKitError.userCancelled {} // Closing the Apple Account prompt isn't a failure, so there is nothing to say.
        catch { message = error.plainMessage(or: .storeNotReached) }
    }

    /// Someone who paid once and still has a legacy subscription renewing is paying twice.
    var subscribedAlongsideLifetime: Bool { standing?.plan == .lifetime && renewingSubscription }
    private(set) var renewingSubscription = false

    /// Looks the subscription up through the person's own transactions, not the products, because subscriptions are
    /// no longer for sale and the App Store may stop returning them. A family member's subscription isn't theirs to cancel.
    func checkRenewingSubscription() async {
        var groups: Set<String> = []
        for await result in Transaction.all {
            if case .verified(let transaction) = result, ProPlan(productID: transaction.productID)?.isSubscription == true,
               let group = transaction.subscriptionGroupID { groups.insert(group) }
        }
        var renewing = false
        for group in groups {
            for status in (try? await Product.SubscriptionInfo.status(for: group)) ?? [] {
                guard case .verified(let transaction) = status.transaction, transaction.ownershipType == .purchased else { continue }
                if case .verified(let renewal) = status.renewalInfo, renewal.willAutoRenew, [.subscribed, .inGracePeriod, .inBillingRetryPeriod].contains(status.state) { renewing = true }
            }
        }
        renewingSubscription = renewing
    }
}

/// A local reminder two days before a free trial turns into a paid plan. Only sent when reminders are allowed. Trials
/// are no longer offered; this is for anyone who started one before Unlimited became a single purchase.
enum TrialReminder {
    static let id = "hereabouts.trial-ending"

    static func fireDate(trialEnd: Date, now: Date = .now, calendar: Calendar = .current) -> Date? {
        guard let twoDaysBefore = calendar.date(byAdding: .day, value: -2, to: trialEnd) else { return nil }
        let morning = calendar.date(bySettingHour: 10, minute: 0, second: 0, of: twoDaysBefore) ?? twoDaysBefore
        return morning > now ? morning : nil
    }

    static func update(_ trial: ProStanding?) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        guard let trial, let end = trial.periodEnd, let fire = fireDate(trialEnd: end) else { return }
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Your free trial ends \(end.formatted(.dateTime.weekday(.wide)))")
        content.body = String(localized: "Your \(trial.plan.name.lowercased()) plan starts then. Cancel in Settings before then if you do not want to pay.")
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
    }
}
