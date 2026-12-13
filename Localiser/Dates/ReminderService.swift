import UserNotifications
import Observation

@MainActor @Observable
final class ReminderService: NSObject, UNUserNotificationCenterDelegate {
    var permission = "Not checked"
    var scheduled: [PlannedReminder] = []
    var candidateCount = 0
    /// The recap, the monthly check and trip reminders, which are set apart from the ask-back ones, and whether one of them failed.
    private(set) var scheduledRituals = 0
    private(set) var ritualFailed = false
    /// What Settings says under Reminders when turning them on or setting one fails. Always the app's own
    /// words: the system's error text ("Cocoa error 134501") never reaches the screen.
    enum Problem: CaseIterable {
        case notTurnedOn, notSet
        var message: String {
            switch self {
            case .notTurnedOn: String(localized: "Reminders couldn't be turned on. Try again.")
            case .notSet: String(localized: "Some reminders couldn't be set. Close Hereabouts and open it again.")
            }
        }
    }
    var problem: Problem?
    @ObservationIgnored private var updateTask: Task<Void, Never>?
    @ObservationIgnored weak var store: LocaliserStore? {
        didSet { replayPendingActions() }
    }
    /// Actions tapped on a notification before the library finished opening (cold launch).
    @ObservationIgnored private(set) var pendingActions: [(id: UUID, action: String, lentAt: Double?, day: String?)] = []
    /// Ritual opened from a notification: "recap", "stocktake" or "trip".
    var openedRitual: String?
    /// The trip that reminder was about, if it says.
    @ObservationIgnored var openedTrip: UUID?
    @ObservationIgnored private var ritualTask: Task<Void, Never>?
    /// True when some upcoming reminders cannot be delivered (permission off or over the system limit).
    var coverageGap: Bool { candidateCount > scheduled.count }
    static let showNamesKey = "reminderShowsItemNames"
    /// Item names appear in reminders unless turned off in Settings.
    static var showsItemNames: Bool { UserDefaults.standard.object(forKey: showNamesKey) as? Bool ?? true }
    private let center = UNUserNotificationCenter.current()
    /// "Text them" on an ask-back reminder (the owner's yes, 12 Nov). It opens Hereabouts, so the phone is unlocked
    /// first, and Messages opens with the note written; nothing is sent from the Lock Screen.
    static let textAction = "localiser.askBack.text"
    /// "It's back" and "Ask again next week" (Dec 2026) answer the reminder without opening Hereabouts. They change the
    /// notebook, so the phone is unlocked first.
    static let backAction = "localiser.askBack.back"
    static let laterAction = "localiser.askBack.later"
    static let askBackCategoryID = "localiser.askBack"
    /// Text them only where Messages is on this device.
    static func askBackCategory(texting: Bool) -> UNNotificationCategory {
        let text = UNNotificationAction(identifier: textAction, title: String(localized: "Text them"), options: [.foreground], icon: UNNotificationActionIcon(systemImageName: "message"))
        let back = UNNotificationAction(identifier: backAction, title: String(localized: "It's back"), options: [.authenticationRequired], icon: UNNotificationActionIcon(systemImageName: "checkmark"))
        let later = UNNotificationAction(identifier: laterAction, title: String(localized: "Ask again next week"), options: [.authenticationRequired], icon: UNNotificationActionIcon(systemImageName: "calendar"))
        return UNNotificationCategory(identifier: askBackCategoryID, actions: (texting ? [text] : []) + [back, later], intentIdentifiers: [])
    }

    override init() {
        super.init()
        center.delegate = self
        center.setNotificationCategories([Self.askBackCategory(texting: AskBackNote.canText)])
    }

    func enable() async {
        do { _ = try await center.requestAuthorization(options: [.alert, .sound]); problem = nil }
        catch { problem = .notTurnedOn }
        if let store { refresh(store.deadlines); refreshRituals(store) }
    }

    func refresh(_ deadlines: [Deadline]) {
        let inputs = deadlines.compactMap(\.reminderInput)
        // When each lent thing went out, so a reminder's buttons only act on the loan it was set for.
        let lentAt = Dictionary(deadlines.compactMap { deadline in deadline.item?.lentAt.map { (deadline.id, $0.timeIntervalSince1970) } }, uniquingKeysWith: { first, _ in first })
        let previous = updateTask
        previous?.cancel()
        updateTask = Task {
            await previous?.value
            guard !Task.isCancelled else { return }
            await replace(inputs, lentAt: lentAt)
        }
    }

    /// Nobody has been asked about notifications yet.
    var neverAsked: Bool { permission == "Not enabled" }
    var isOff: Bool { permission == "Disabled in Settings" }

    /// Reads where notification permission stands; it can change in Settings at any time. True when reminders can arrive.
    @discardableResult
    func checkPermission() async -> Bool {
        let status = await center.notificationSettings().authorizationStatus
        switch status {
        case .notDetermined: permission = "Not enabled"
        case .denied: permission = "Disabled in Settings"
        case .authorized: permission = "Enabled"
        case .provisional: permission = "Quiet delivery"
        case .ephemeral: permission = "Temporary permission"
        @unknown default: permission = "Unknown permission"
        }
        return [.authorized, .provisional, .ephemeral].contains(status)
    }

    private func replace(_ inputs: [ReminderInput], lentAt: [UUID: Double]) async {
        let authorized = await checkPermission()
        guard !Task.isCancelled else { return }
        let candidates = ReminderPlan.candidates(inputs)
        candidateCount = candidates.count
        let pending = await center.pendingNotificationRequests()
        guard !Task.isCancelled else { return }
        center.removePendingNotificationRequests(withIdentifiers: pending.filter { $0.identifier.hasPrefix("localiser.deadline.") }.map(\.identifier))
        scheduled = []; problem = nil
        guard authorized else { return }
        for reminder in candidates.prefix(50) {
            guard !Task.isCancelled else { return }
            let content = UNMutableNotificationContent()
            let text = reminder.content(showingNames: Self.showsItemNames)
            content.title = text.title
            content.body = text.body
            content.sound = .default
            content.interruptionLevel = .active
            if reminder.kind == .askBack { content.categoryIdentifier = Self.askBackCategoryID }
            if let itemID = reminder.itemID { content.threadIdentifier = itemID.uuidString }
            content.userInfo = ["deadlineID": reminder.deadlineID.uuidString]
            if let since = lentAt[reminder.deadlineID] { content.userInfo["lentAt"] = since }
            if let day = reminder.day { content.userInfo["day"] = day.stored }
            let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            do {
                try await center.add(UNNotificationRequest(identifier: reminder.id, content: content, trigger: trigger))
                scheduled.append(reminder)
            } catch { problem = .notSet }
        }
    }

    /// What a tapped notification says, read out before it leaves the system's thread.
    struct Tap: Sendable {
        var ritual: String?
        /// The trip "Leaving tomorrow" was about.
        var tripID: String?
        var deadlineID: String?
        var lentAt: Double?
        /// The ask-back date it was set for.
        var day: String?
        var action: String
        init(userInfo: [AnyHashable: Any], action: String) {
            ritual = userInfo["ritual"] as? String
            tripID = userInfo["tripID"] as? String
            deadlineID = userInfo["deadlineID"] as? String
            lentAt = userInfo["lentAt"] as? Double
            day = userInfo["day"] as? String
            self.action = action
        }
    }

    // Completion handlers, not the async versions: those hand control back to iOS on a background thread, and UIKit
    // aborts when it then updates the app's snapshot (the build 4 beta crash, 12 November). Both finish on the main actor.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        nonisolated(unsafe) let finish = completionHandler
        Task { @MainActor in finish([.banner, .sound]) }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let tap = Tap(userInfo: response.notification.request.content.userInfo, action: response.actionIdentifier)
        nonisolated(unsafe) let finish = completionHandler
        Task { @MainActor in
            self.receive(tap)
            // An answer can come with Hereabouts in the background, and iOS may stop it once this is finished: the new
            // reminder is set first.
            await self.settled()
            finish()
        }
    }

    /// Waits until the reminders match the notebook.
    func settled() async {
        while let task = updateTask {
            await task.value
            if updateTask == task { return }
        }
    }

    func receive(_ tap: Tap) {
        if let ritual = tap.ritual {
            openedTrip = tap.tripID.flatMap(UUID.init(uuidString:))
            openedRitual = ritual
            return
        }
        guard let raw = tap.deadlineID, let id = UUID(uuidString: raw) else { return }
        handle(id: id, action: tap.action, lentAt: tap.lentAt, day: tap.day)
    }

    /// What a ritual's reminder carries, read back by `Tap`.
    static func info(_ ritual: String, trip: UUID? = nil) -> [String: String] {
        var info = ["ritual": ritual]
        info["tripID"] = trip?.uuidString
        return info
    }

    /// Sunday recap and the monthly stocktake, when they're on, and the evening before a trip. Recomputed whenever the library changes.
    func refreshRituals(_ store: LocaliserStore, now: Date = .now) {
        let calendar = Calendar.current
        var requests: [(id: String, title: String, body: String, info: [String: String], when: DateComponents)] = []
        if Rituals.recapEnabled, let sunday = Rituals.nextRecapDate(after: now, calendar: calendar),
           !Rituals.recap(items: store.items, deadlines: store.deadlines, now: sunday, calendar: calendar).isQuiet {
            requests.append(("localiser.ritual.recap", String(localized: "Your Sunday recap"), String(localized: "See what you added, lent out or haven't checked lately."), Self.info("recap"), calendar.dateComponents([.year, .month, .day, .hour], from: sunday)))
        }
        if Rituals.stocktakeEnabled, let date = Rituals.nextStocktakeDate(after: now, doneMonth: UserDefaults.standard.string(forKey: Rituals.stocktakeDoneKey), calendar: calendar) {
            let count = min(Rituals.stale(store.items, now: date, calendar: calendar).count, Rituals.stocktakeSize)
            if count > 0 {
                requests.append(("localiser.ritual.stocktake", String(localized: "Still there?"), count == 1 ? String(localized: "Check where you keep one thing.") : String(localized: "Check where you keep \(count) things."), Self.info("stocktake"), calendar.dateComponents([.year, .month, .day, .hour], from: date)))
            }
        }
        for trip in Rituals.tripsNeedingEveReminder(store.trips, now: now, calendar: calendar).prefix(5) {
            guard let eve = Rituals.eveReminder(for: trip, now: now, calendar: calendar) else { continue }
            requests.append(("localiser.ritual.trip.\(trip.id.uuidString)", String(localized: "Leaving tomorrow"), String(localized: "\(trip.name): some things aren't packed yet."), Self.info("trip", trip: trip.id), calendar.dateComponents([.year, .month, .day, .hour], from: eve)))
        }
        let previous = ritualTask
        previous?.cancel()
        ritualTask = Task {
            await previous?.value
            guard !Task.isCancelled else { return }
            let pending = await center.pendingNotificationRequests()
            center.removePendingNotificationRequests(withIdentifiers: pending.filter { $0.identifier.hasPrefix("localiser.ritual.") }.map(\.identifier))
            scheduledRituals = 0; ritualFailed = false
            let settings = await center.notificationSettings()
            guard [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus) else { return }
            for request in requests {
                guard !Task.isCancelled else { return }
                let content = UNMutableNotificationContent()
                content.title = request.title; content.body = request.body; content.sound = .default
                // The night before a trip is worth hearing; recaps and stocktakes wait quietly.
                content.interruptionLevel = request.info["ritual"] == "trip" ? .active : .passive
                content.userInfo = request.info
                let trigger = UNCalendarNotificationTrigger(dateMatching: request.when, repeats: false)
                do {
                    try await center.add(UNNotificationRequest(identifier: request.id, content: content, trigger: trigger))
                    scheduledRituals += 1
                } catch { ritualFailed = true }
            }
        }
    }

    func handle(id: UUID, action: String, lentAt: Double? = nil, day: String? = nil) {
        // The two answers run with Hereabouts in the background, where no screen has handed over the notebook: they use
        // the one opened at launch, which Siri uses too.
        let answers = action == Self.backAction || action == Self.laterAction
        guard let store = store ?? (answers ? IntentLibrary.store : nil) else { pendingActions.append((id, action, lentAt, day)); return }
        if answers { answer(action, deadline: id, lentAt: lentAt, day: day, in: store); return }
        // Tapping an ask-back reminder opens the thing it's about. "Text them" opens it with the note in Messages over it.
        guard action == UNNotificationDefaultActionIdentifier || action == Self.textAction,
              let item = store.deadlines.first(where: { $0.id == id })?.item else { return }
        store.openedItem = item.id
        if action == Self.textAction { store.textRequest = item.id }
    }

    /// "It's back" or "Ask again next week" from a reminder, only while it still means the same loan: the date is still
    /// open, the thing is still lent, and it hasn't been lent again since. An old reminder never closes a newer loan, nor
    /// moves a date that was changed after it. One that doesn't say which loan it was for does nothing.
    func answer(_ action: String, deadline id: UUID, lentAt: Double?, day: String?, in store: LocaliserStore) {
        guard let deadline = store.deadlines.first(where: { $0.id == id }), deadline.kind == .askBack, deadline.decision == .open,
              let item = deadline.item, !item.isDeleted, item.isLent else { return }
        let since = item.lentAt?.timeIntervalSince1970
        guard (since == nil) == (lentAt == nil), abs((since ?? 0) - (lentAt ?? 0)) <= 1 else { return }
        if action == Self.laterAction, day != deadline.dayString { return }
        // If saving fails the thing simply stays lent, as the app shows; there is no screen to say more on.
        if action == Self.backAction { try? store.gotBack(item) } else { try? store.askAgainNextWeek(deadline) }
        refresh(store.deadlines)
    }

    private func replayPendingActions() {
        guard store != nil, !pendingActions.isEmpty else { return }
        let queued = pendingActions
        pendingActions = []
        for entry in queued { handle(id: entry.id, action: entry.action, lentAt: entry.lentAt, day: entry.day) }
    }
}
