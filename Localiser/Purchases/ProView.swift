import SwiftUI
import StoreKit

/// Why the Unlimited screen opened. There is one screen; only its opening lines change with the reason.
enum UnlimitedReason: Equatable, Sendable {
    /// Writing down a thing at the free limit.
    case things
    /// A second packing kit.
    case kits
    /// A third home.
    case homes
    /// Opened from Settings.
    case general

    var headline: String {
        switch self {
        case .things, .general: String(localized: "Make room for everything.")
        case .kits: String(localized: "A kit for every kind of trip.")
        case .homes: String(localized: "Every home in one notebook.")
        }
    }

    /// What happened, in plain words. From Settings it is the owner's line. The count is only given when it's the real one:
    /// several things at once can reach the limit early, and a notebook from before can hold more.
    func detail(things: Int) -> String {
        switch self {
        case .things where things == CreationKind.item.freeLimit: String(localized: "You've written down \(things) things, as many as the free notebook holds.")
        case .things: String(localized: "The free notebook holds \(CreationKind.item.freeLimit) things.")
        case .kits: String(localized: "The free notebook holds one packing kit.")
        case .homes: String(localized: "The free notebook holds two homes.")
        case .general: String(localized: "Write down as many things as you need.")
        }
    }
}

/// Hereabouts Unlimited: one purchase that removes the limits on things, packing kits and homes. The price is the
/// App Store's own, from `displayPrice`. Legacy subscribers keep their subscription and can pay once instead.
struct ProView: View {
    @Environment(ProAccess.self) private var pro
    @Environment(LocaliserStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var showsClose = true
    var reason: UnlimitedReason = .general
    /// Called as soon as a purchase or restore started here unlocks. The screen that opened it carries on once this one
    /// closes (in its `onDismiss`), however it is closed, with everything typed still in place.
    var onUnlocked: (() -> Void)? = nil
    @State private var managing = false
    /// A purchase or restore was started here, so an unlock that follows is this screen's to confirm.
    @State private var asked = false
    @State private var justUnlocked = false

    private var counts: PlanCard.Counts {
        PlanCard.Counts(things: store.activeItemCount, kits: store.kits.count, homes: store.homes.count)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                intro
                if let standing = pro.standing { owned(standing) } else { offer }
                ProComparison(onPro: pro.standing != nil)
                footer
            }
            .padding(20)
            // A readable column on the iPad and the Duo's inner screen.
            .frame(maxWidth: 640, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.paper).navigationTitle("Unlimited").navigationBarTitleDisplayMode(.inline)
        .scrollEdgeEffectStyle(.hard, for: .top)
        .toolbar {
            if showsClose { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() }.labelStyle(.iconOnly) } }
        }
        .manageSubscriptionsSheet(isPresented: $managing)
        .onChange(of: pro.unlocked) { was, now in if asked, !was, now { justUnlocked = true; onUnlocked?() } }
        .onChange(of: pro.message) { _, message in
            if let message { AccessibilityNotification.Announcement(message).post() }
        }
        // A message belongs to the visit it came from: opened again later, the screen starts without it.
        .task { pro.message = nil; await pro.loadProduct(); await pro.refresh(); await pro.checkRenewingSubscription() }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 14) {
            Stamp(text: String(localized: "Hereabouts Unlimited"), tone: .purple)
            VStack(alignment: .leading, spacing: 8) {
                Text(pro.standing == nil ? reason.headline : String(localized: "You have Hereabouts Unlimited."))
                    .font(.wbDisplay).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(pro.standing == nil ? reason.detail(things: store.activeItemCount) : String(localized: "There's no limit on things, packing kits or homes."))
                    .font(.wbBody).foregroundStyle(Theme.pencil).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// For someone on the free notebook.
    private var offer: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                benefit(String(localized: "Unlimited things"))
                benefit(String(localized: "Unlimited packing kits"))
                benefit(String(localized: "Unlimited homes"))
            }
            Text("Pay once. No subscription.").font(.wbItem).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
            buyButton { String(localized: "Unlock for \($0.displayPrice)") }
            restoreButton
            status
            VStack(alignment: .leading, spacing: 6) {
                Text("Everything you've already saved stays yours.")
                Text("Family Sharing is included, so your family can use it too.")
            }
            .font(.wbCaption).foregroundStyle(Theme.pencil).fixedSize(horizontal: false, vertical: true)
            if showsClose {
                Button("Not now") { dismiss() }
                    .font(.wbBody).foregroundStyle(Theme.purpleInk).frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityIdentifier("unlimited.notNow")
            }
            PlanCardView(card: PlanCard.make(standing: nil, lapsed: pro.lapsed, counts: counts))
        }
    }

    private func benefit(_ text: String) -> some View {
        Label {
            Text(text).font(.wbItem).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "checkmark").font(.body.weight(.bold)).foregroundStyle(Theme.green)
        }
    }

    /// The purchase button, or what stands in for it while the App Store answers or when it can't be reached.
    @ViewBuilder private func buyButton(_ title: @escaping (Product) -> String) -> some View {
        if let product = pro.product {
            Button {
                // What this purchase says is shown, even after a restore on the same visit.
                asked = true; justUnlocked = false
                Task { await pro.purchase(); await pro.checkRenewingSubscription() }
            } label: {
                if pro.busy { ProgressView().tint(.white) } else { Text(title(product)) }
            }
            .buttonStyle(PrimaryButtonStyle()).disabled(pro.busy)
            .accessibilityLabel(pro.busy ? String(localized: "Waiting for the App Store") : title(product))
            .accessibilityIdentifier("unlimited.buy")
        } else if pro.productChecked {
            VStack(alignment: .leading, spacing: 10) {
                Text("Unlimited isn't available to buy right now. Check your connection and try again.")
                    .font(.wbBody).foregroundStyle(Theme.pencil).fixedSize(horizontal: false, vertical: true)
                Button("Try again") { Task { await pro.loadProduct() } }.buttonStyle(SoftButtonStyle())
            }
        } else {
            HStack(spacing: 10) {
                ProgressView()
                Text("Checking the App Store").font(.wbBody).foregroundStyle(Theme.pencil)
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .accessibilityElement(children: .combine)
        }
    }

    private var restoreButton: some View {
        Button("Restore purchase") { asked = true; Task { await pro.restorePurchases() } }
            .buttonStyle(SoftButtonStyle()).disabled(pro.busy)
            .accessibilityIdentifier("unlimited.restore")
    }

    /// Pending, canceled, failed, restored: the App Store's answer in the app's words. VoiceOver reads it out too.
    @ViewBuilder private var status: some View {
        if let message = pro.message, !justUnlocked {
            Text(message).font(.wbBody).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// For someone who has Unlimited, however they got it.
    @ViewBuilder private func owned(_ standing: ProStanding) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if justUnlocked {
                Text("Thank you. Everything is unlocked.").font(.wbItem).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                if showsClose {
                    Button("Continue") { dismiss() }.buttonStyle(PrimaryButtonStyle()).accessibilityIdentifier("unlimited.continue")
                }
            }
            PlanCardView(card: PlanCard.make(standing: standing, lapsed: false, counts: counts))
            if pro.subscribedAlongsideLifetime {
                StickyNote { Text("You've paid once for Unlimited, and an old subscription is still renewing. Cancel the subscription so you aren't charged again.").font(.wbBody).foregroundStyle(Theme.ink) }
            }
            // A legacy subscriber can stay as they are, or pay once and cancel. The family organizer's subscription is theirs to manage.
            if standing.plan.isSubscription && !standing.familyShared {
                Text("Hereabouts Unlimited is now a single purchase. Your subscription keeps working until you cancel it. To pay once instead, buy it here, then cancel the subscription.")
                    .font(.wbBody).foregroundStyle(Theme.pencil).fixedSize(horizontal: false, vertical: true)
                buyButton { String(localized: "Pay once for \($0.displayPrice)") }
            }
            if (standing.plan.isSubscription && !standing.familyShared) || pro.subscribedAlongsideLifetime {
                Button("Manage subscription") { managing = true }.buttonStyle(SoftButtonStyle())
            }
            if !justUnlocked { restoreButton }
            status
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Limits only apply when you add things. Whatever happens to a purchase, you can still see, edit, back up and export everything you've saved.")
                .font(.wbCaption).foregroundStyle(Theme.pencil).fixedSize(horizontal: false, vertical: true)
            FlowLayout(spacing: 18) {
                Link("Privacy Policy", destination: Support.privacy).frame(minWidth: 44, minHeight: 44)
                Link("Terms of Use", destination: Support.terms).frame(minWidth: 44, minHeight: 44)
                NavigationLink("Export anytime") { BackupsView() }.frame(minWidth: 44, minHeight: 44)
            }.font(.wbBody).foregroundStyle(Theme.purpleInk)
        }
    }
}

/// What the "Your plan" card says, kept apart from the view so it can be tested. Each fact is a line of its own
/// (name, leader, value), never joined with dots (owner, 10 Nov). It shows no prices.
struct PlanCard: Equatable {
    struct Counts: Equatable { var things = 0, kits = 0, homes = 0 }
    struct Fact: Equatable, Identifiable {
        var name: String
        var value: String
        /// Over a free limit, or a subscription that is ending.
        var warning = false
        var id: String { name }
    }
    var title: String
    var facts: [Fact]
    var note: String?

    static func date(_ date: Date) -> String { date.formatted(.dateTime.day().month(.abbreviated).year()) }

    static func make(standing: ProStanding?, lapsed: Bool, counts: Counts) -> PlanCard {
        guard let standing else {
            let facts = [allowance(String(localized: "Things"), counts.things, .item),
                         allowance(String(localized: "Packing kits"), counts.kits, .kit),
                         allowance(String(localized: "Homes"), counts.homes, .home)]
            let note = lapsed ? String(localized: "Your subscription ended. Everything you saved is still here. You can still find, edit and export it.") : nil
            return PlanCard(title: String(localized: "Free"), facts: facts, note: note)
        }
        var facts: [Fact] = []
        if standing.familyShared { facts.append(Fact(name: String(localized: "Shared by"), value: String(localized: "Your family"))) }
        guard standing.plan.isSubscription else {
            facts.append(Fact(name: String(localized: "Paid"), value: String(localized: "Once")))
            facts.append(Fact(name: String(localized: "Renews"), value: String(localized: "Never")))
            return PlanCard(title: String(localized: "Unlimited"), facts: facts)
        }
        let ending = String(localized: "It won't renew. After that you're on Free, and everything you've saved stays.")
        let end = standing.periodEnd.map(date)
        if standing.inTrial {
            if let end { facts.append(Fact(name: String(localized: "Trial ends"), value: end)) }
            // Someone in the family can't cancel the organizer's trial, so they aren't told to.
            let note = !standing.willRenew ? ending : standing.familyShared ? nil : String(localized: "Cancel at least a day before it ends and you pay nothing.")
            return PlanCard(title: String(localized: "Unlimited, free trial"), facts: facts, note: note)
        }
        let paid = standing.plan == .monthly ? String(localized: "Monthly subscription") : String(localized: "Yearly subscription")
        facts.append(Fact(name: String(localized: "Paid"), value: paid))
        if let end {
            facts.append(standing.willRenew ? Fact(name: String(localized: "Renews"), value: end) : Fact(name: String(localized: "Ends"), value: end, warning: true))
        }
        return PlanCard(title: String(localized: "Unlimited"), facts: facts, note: standing.willRenew ? nil : ending)
    }

    private static func allowance(_ name: String, _ count: Int, _ kind: CreationKind) -> Fact {
        Fact(name: name, value: String(localized: "\(count) of \(kind.freeLimit)"), warning: count > kind.freeLimit)
    }
}

/// The plan you're on, on the Unlimited screen.
struct PlanCardView: View {
    let card: PlanCard
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Your plan").font(.wbLabel).textCase(.uppercase).tracking(1.54).foregroundStyle(Theme.pencil)
                Text(card.title).font(.wbTitle).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            .padding(.bottom, 10)
            ForEach(card.facts) { fact in
                NotebookLine(name: fact.name, detail: fact.value, strongDetail: true, detailColor: fact.warning ? Theme.amber : nil)
                    .padding(.vertical, 10)
                    .overlay(alignment: .top) { Rectangle().fill(Theme.rule).frame(height: 1) }
                    .accessibilityElement(children: .combine)
            }
            if let note = card.note {
                Text(note).font(.wbCaption).foregroundStyle(Theme.pencil).fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10).frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(alignment: .top) { Rectangle().fill(Theme.rule).frame(height: 1) }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.lilacPaper, in: RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .contain)
    }
}

/// Free and Unlimited side by side, with the column for the plan you're on shaded and labelled.
/// At the accessibility text sizes each row reads as a line of text instead of a table.
struct ProComparison: View {
    let onPro: Bool
    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .body) private var freeWidth: CGFloat = 76
    @ScaledMetric(relativeTo: .body) private var proWidth: CGFloat = 112

    private enum Mark: Equatable { case text(String), included, notIncluded }
    private struct Row: Identifiable {
        let name: String
        var caption: String?
        let free: Mark
        let pro: Mark
        var id: String { name }
    }

    private var rows: [Row] {
        let noLimit = String(localized: "No limit")
        return [
            Row(name: String(localized: "Things"), free: .text(CreationKind.item.freeLimit.formatted()), pro: .text(noLimit)),
            Row(name: String(localized: "Packing kits"), free: .text(CreationKind.kit.freeLimit.formatted()), pro: .text(noLimit)),
            Row(name: String(localized: "Homes"), free: .text(CreationKind.home.freeLimit.formatted()), pro: .text(noLimit)),
            Row(name: String(localized: "Share with your family"), free: .notIncluded, pro: .included),
            // Free for everyone since Dec 2026, so it reads as included in both columns.
            Row(name: String(localized: "Automatic backups"), caption: String(localized: "A copy of your notebook every week, in your own iCloud Drive if it's on"), free: .included, pro: .included),
            // Its own row, so it's plain that lending is free (beta feedback, 12 Nov).
            Row(name: String(localized: "Lending"), caption: String(localized: "Who has it, and a reminder to ask for it back"), free: .included, pro: .included),
            Row(name: String(localized: "Everything else"),
                // Voice is named only where the app can listen.
                caption: VoiceCapture.isAvailable() ? String(localized: "Voice, trips, reminders, Siri, Spotlight, the widgets and export")
                    : String(localized: "Trips, reminders, Siri, Spotlight, the widgets and export"),
                free: .included, pro: .included),
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeading(title: String(localized: "Free and Unlimited"))
            if textSize.isAccessibilitySize { lines } else { table }
            Text("Sharing one notebook with your household is coming later.").font(.wbCaption).foregroundStyle(Theme.pencil).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var table: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                Spacer(minLength: 0)
                header(String(localized: "Free"), current: !onPro, ink: Theme.ink).frame(width: freeWidth)
                header(String(localized: "Unlimited"), current: onPro, ink: Theme.purpleInk).frame(width: proWidth)
            }
            .overlay(alignment: .bottom) { rule }
            ForEach(rows) { row in
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(row.name).font(.wbItem).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                        if let caption = row.caption { Text(caption).font(.wbCaption).foregroundStyle(Theme.pencil).fixedSize(horizontal: false, vertical: true) }
                    }
                    .padding(.vertical, 12).padding(.trailing, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    mark(row.free).frame(width: freeWidth)
                    mark(row.pro).frame(width: proWidth)
                }
                .overlay(alignment: .bottom) { if row.id != rows.last?.id { rule } }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(row.caption.map { "\(row.name). \($0)" } ?? row.name)
                .accessibilityValue(spoken(row))
            }
        }
        // The shaded column runs the table's full height, with rounded ends.
        .background(alignment: .trailing) {
            RoundedRectangle(cornerRadius: 12).fill(Theme.lilacPaper)
                .frame(width: onPro ? proWidth : freeWidth)
                .padding(.trailing, onPro ? 0 : proWidth)
        }
    }

    private var lines: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(rows) { row in
                VStack(alignment: .leading, spacing: 6) {
                    Text(row.name).font(.wbItem).foregroundStyle(Theme.ink)
                    if let caption = row.caption { Text(caption).font(.wbCaption).foregroundStyle(Theme.pencil) }
                    Text(spoken(row)).font(.wbBody).foregroundStyle(Theme.ink)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .bottom) { rule }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var rule: some View { Rectangle().fill(Theme.rule).frame(height: 1) }

    private func header(_ title: String, current: Bool, ink: Color) -> some View {
        VStack(spacing: 2) {
            // One line: a column title never breaks inside the word ("Unlimite/d"); it shrinks a little first.
            Text(title).font(.wbItem).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.7)
            if current {
                Text("Your plan").font(.wbLabel).textCase(.uppercase).tracking(1).foregroundStyle(Theme.purpleInk)
            }
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 12).padding(.horizontal, 4)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func mark(_ mark: Mark) -> some View {
        switch mark {
        case .text(let text):
            Text(text).font(.wbBody.weight(.bold)).foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4)
        case .included:
            Image(systemName: "checkmark").font(.body.weight(.bold)).foregroundStyle(Theme.green)
        case .notIncluded:
            Image(systemName: "minus").font(.body.weight(.bold)).foregroundStyle(Theme.pencil)
        }
    }

    private func said(_ mark: Mark) -> String {
        switch mark {
        case .text(let text): text
        case .included: String(localized: "Included")
        case .notIncluded: String(localized: "Not included")
        }
    }

    private func spoken(_ row: Row) -> String { String(localized: "Free: \(said(row.free)). Unlimited: \(said(row.pro)).") }
}


extension ProStanding {
    /// "Unlimited. Paid once.", "Unlimited, subscription renews 12 Nov", "Free trial, ends 26 Oct".
    var summary: String {
        let shared = familyShared ? String(localized: " Shared by your family.") : ""
        guard plan.isSubscription, let end = periodEnd else {
            return familyShared ? String(localized: "Unlimited. Shared by your family.") : String(localized: "Unlimited. Paid once.")
        }
        let day = end.formatted(.dateTime.day().month(.abbreviated))
        let base = inTrial
            ? (willRenew ? String(localized: "Free trial, ends \(day)") : String(localized: "Free trial until \(day). It won't renew."))
            : (willRenew ? String(localized: "Unlimited, subscription renews \(day)") : String(localized: "Unlimited until \(day). It won't renew."))
        // "renews 12 Nov" has no full stop of its own, so one goes in before "Shared by your family."
        guard familyShared else { return base }
        return (base.hasSuffix(".") ? base : base + ".") + shared
    }
}
