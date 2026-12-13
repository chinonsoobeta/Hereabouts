import Foundation

/// The coming-back habits from plan section 10.7: the Sunday recap and the monthly stocktake.
/// Everything here is derived from records already in the store.
enum Rituals {
    static let recapKey = "sundayRecapEnabled"
    static let stocktakeKey = "monthlyStocktakeEnabled"
    static let stocktakeDoneKey = "stocktakeDoneMonth"
    static let recapReadKey = "recapReadWeek"
    static var recapEnabled: Bool { UserDefaults.standard.bool(forKey: recapKey) }
    static var stocktakeEnabled: Bool { UserDefaults.standard.bool(forKey: stocktakeKey) }

    /// The recap and the monthly check start off and are offered in the introduction. They were on from the start before
    /// Unlimited, so a notebook already in use keeps them unless they were turned off. Runs at every launch and only ever
    /// fills in a choice that isn't there.
    static func settleChoices(alreadyInUse: Bool, in defaults: UserDefaults = .standard) {
        for key in [recapKey, stocktakeKey] where defaults.object(forKey: key) == nil { defaults.set(alreadyInUse, forKey: key) }
    }

    /// Things not confirmed for this long come up in the stocktake and as drifting.
    static let staleMonths = 3
    static let stocktakeSize = 5

    /// Weeks run Sunday to Saturday, whatever the region's first weekday.
    static func weekStart(of date: Date, calendar: Calendar = .current) -> Date {
        var sundays = calendar
        sundays.firstWeekday = 1
        return sundays.dateInterval(of: .weekOfYear, for: date)?.start ?? sundays.startOfDay(for: date)
    }

    // MARK: Stocktake and drifting

    @MainActor static func stale(_ items: [Belonging], now: Date = .now, calendar: Calendar = .current) -> [Belonging] {
        guard let cutoff = calendar.date(byAdding: .month, value: -staleMonths, to: now) else { return [] }
        return items.filter { !$0.archived && !$0.isDeleted && !$0.isMissing && !$0.isLent && $0.lastConfirmed < cutoff }.sorted { $0.lastConfirmed < $1.lastConfirmed }
    }

    /// Up to five things to ask about this month, oldest confirmation first.
    @MainActor static func stocktake(_ items: [Belonging], now: Date = .now, calendar: Calendar = .current) -> [Belonging] {
        Array(stale(items, now: now, calendar: calendar).prefix(stocktakeSize))
    }

    static func monthKey(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", parts.year ?? 0, parts.month ?? 0)
    }

    /// The stocktake is offered once a month, when there is something to ask about.
    @MainActor static func stocktakeDue(_ items: [Belonging], doneMonth: String?, now: Date = .now, calendar: Calendar = .current) -> Bool {
        stocktakeEnabled && doneMonth != monthKey(now, calendar: calendar) && !stale(items, now: now, calendar: calendar).isEmpty
    }

    /// The first Saturday of the month after `date`, at 10:00. Stocktake nudges land here, but not in a month that's already done.
    static func nextStocktakeDate(after date: Date, doneMonth: String? = nil, calendar: Calendar = .current) -> Date? {
        guard let monthStart = calendar.dateInterval(of: .month, for: date)?.start else { return nil }
        for offset in [0, 1] {
            guard let month = calendar.date(byAdding: .month, value: offset, to: monthStart) else { continue }
            var parts = calendar.dateComponents([.year, .month], from: month)
            parts.weekday = 7; parts.weekdayOrdinal = 1; parts.hour = stocktakeHour
            if let saturday = calendar.date(from: parts), saturday > date, monthKey(saturday, calendar: calendar) != doneMonth { return saturday }
        }
        return nil
    }

    // MARK: Recap

    static let recapHour = 18
    static let stocktakeHour = 10

    /// The next Sunday evening. Recaps are set one at a time, so a week with nothing in it goes by quietly.
    static func nextRecapDate(after date: Date, calendar: Calendar = .current) -> Date? {
        calendar.nextDate(after: date, matching: DateComponents(hour: recapHour, minute: 0, weekday: 1), matchingPolicy: .nextTime)
    }

    /// "6:00 PM" or "18:00", for Settings.
    static func time(_ hour: Int, calendar: Calendar = .current) -> String {
        (calendar.date(bySettingHour: hour, minute: 0, second: 0, of: .now) ?? .now).formatted(date: .omitted, time: .shortened)
    }

    /// The recap that is currently on offer: this week's from Sunday 18:00, otherwise last week's.
    static func recapWeekKey(now: Date = .now, calendar: Calendar = .current) -> String {
        let start = weekStart(of: now, calendar: calendar)
        let ready = calendar.date(bySettingHour: recapHour, minute: 0, second: 0, of: start) ?? start
        let week = now >= ready ? start : weekStart(of: calendar.date(byAdding: .day, value: -4, to: start) ?? start, calendar: calendar)
        let parts = calendar.dateComponents([.year, .month, .day], from: week)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// The read week to use: a first launch counts the recap on offer as read, so day one shows no banner.
    static func seededReadWeek(_ readWeek: String, now: Date = .now, calendar: Calendar = .current) -> String {
        readWeek.isEmpty ? recapWeekKey(now: now, calendar: calendar) : readWeek
    }

    struct Recap {
        var added: [String]
        var moved: Int
        var found: Int = 0
        var confirmed: Int
        var due: [Deadline]
        var drifting: [Belonging]
        /// Nothing when the monthly check is off, or this month's is done.
        var stocktakeCount: Int
        /// Nothing happened, nothing is due back and nothing needs checking: not worth a notification.
        var isQuiet: Bool { added.isEmpty && moved == 0 && found == 0 && confirmed == 0 && due.isEmpty && stocktakeCount == 0 }
    }

    /// The last seven days, and the seven ahead. Only ask-back dates come up; other dates left in 1.0.
    @MainActor static func recap(items: [Belonging], deadlines: [Deadline], doneMonth: String? = UserDefaults.standard.string(forKey: stocktakeDoneKey),
                                 now: Date = .now, calendar: Calendar = .current) -> Recap {
        let since = calendar.date(byAdding: .day, value: -7, to: now) ?? now
        let live = items.filter { !$0.isDeleted }
        let added = live.filter { $0.createdAt > since }.sorted { $0.createdAt < $1.createdAt }
        // Each figure counts things, once each. A move also counts as seeing a thing, so a thing moved this week
        // is counted as moved, not again as checked.
        // A find is counted as a find rather than a move.
        let foundThisWeek = Set(live.filter { $0.movements.contains { $0.date > since && $0.kind == .found } }.map(\.objectID))
        let movedThisWeek = Set(live.filter { $0.movements.contains { $0.date > since } }.map(\.objectID))
        let moved = movedThisWeek.subtracting(foundThisWeek).count
        let confirmed = live.filter { item in (item.confirmedAt ?? .distantPast) > since && item.createdAt <= since && !movedThisWeek.contains(item.objectID) }.count
        let horizon = CalendarDay(now, calendar: calendar).adding(days: 7, calendar: calendar)
        let due = deadlines.filter { deadline in
            guard deadline.kind == .askBack, deadline.active, let day = deadline.day, let horizon else { return false }
            return day >= CalendarDay(now, calendar: calendar) && day <= horizon
        }.sorted { $0.dayString < $1.dayString }
        let stale = stale(live, now: now, calendar: calendar)
        return Recap(added: added.map(\.name), moved: moved, found: foundThisWeek.count, confirmed: confirmed, due: due, drifting: Array(stale.prefix(3)),
                     stocktakeCount: stocktakeDue(live, doneMonth: doneMonth, now: now, calendar: calendar) ? min(stale.count, stocktakeSize) : 0)
    }

    // MARK: Trips

    static let eveHour = 19

    /// When "Leaving tomorrow" comes for a trip: the evening before, while that's still ahead and something isn't packed.
    @MainActor static func eveReminder(for trip: TripRecord, now: Date = .now, calendar: Calendar = .current) -> Date? {
        guard !tripsNeedingEveReminder([trip], now: now, calendar: calendar).isEmpty,
              let eve = CalendarDay(stored: trip.startDay)?.adding(days: -1, calendar: calendar)?.date(calendar: calendar, hour: eveHour), eve > now else { return nil }
        return eve
    }

    /// Trips still being packed that leave tomorrow or later, with at least one thing not yet in the bag. Soonest first.
    @MainActor static func tripsNeedingEveReminder(_ trips: [TripRecord], now: Date = .now, calendar: Calendar = .current) -> [TripRecord] {
        let today = CalendarDay(now, calendar: calendar)
        return trips.filter { trip in
            guard trip.state == .packing, let start = CalendarDay(stored: trip.startDay), start > today else { return false }
            return trip.entries.contains { $0.packedCount < Int64($0.requiredCount) }
        }.sorted { $0.startDay < $1.startDay }
    }
}
