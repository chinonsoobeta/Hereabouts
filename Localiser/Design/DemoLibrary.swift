#if DEBUG
import Foundation

/// Debug-only sample library matching the design canvas, for screenshots and design review.
/// Launch with `--demo-library` together with `--ui-test-library <UUID>` so it never touches a real library.
enum DemoLibrary {
    @MainActor static func seed(_ store: LocaliserStore) throws {
        guard store.items.isEmpty, store.places.isEmpty else { return }
        let hall = try store.addPlace(name: "Hall closet")
        let topShelf = try store.addPlace(name: "Top shelf", parent: hall)
        let garage = try store.addPlace(name: "Garage")
        let backWall = try store.addPlace(name: "Back wall", parent: garage)
        let rack = try store.addPlace(name: "Rack 2", parent: backWall)
        let bedroom = try store.addPlace(name: "Bedroom")
        let drawer = try store.addPlace(name: "Drawer 3", parent: bedroom)
        let office = try store.addPlace(name: "Office")
        let leftDrawer = try store.addPlace(name: "Left drawer", parent: office)

        let passport = try store.addItem(name: "Passports (family)", place: topShelf, aliases: "passport")
        let photos = try store.addItem(name: "Spare passport photos", place: leftDrawer)
        let drill = try store.addItem(name: "Cordless drill", place: rack)
        let goggles = try store.addItem(name: "Ski goggles", place: drawer)
        let layers = try store.addItem(name: "Base layers", place: drawer)
        try store.addItem(name: "Running shoes", place: hall)
        try store.addItem(name: "Rain jacket", place: hall)
        let tires = try store.addItem(name: "Winter tires", place: backWall)
        // A believable week, as on the recap canvas. Most things were written down months ago and three this week.
        // The goggles moved to the garage this week and the passports were checked; a few things nobody has
        // looked at in months fill the stocktake and the recap's drifting list. The drill is out on loan, which the
        // stocktake leaves alone, so the base layers join the photos and the tires.
        func ago(months: Int = 0, days: Int = 0) -> Date { Calendar.current.date(byAdding: DateComponents(month: -months, day: -days), to: .now) ?? .now }
        for (item, months) in [(passport, 8), (photos, 9), (drill, 10), (goggles, 11), (tires, 12)] {
            item.createdAt = ago(months: months); item.confirmedAt = ago(months: months)
        }
        for (item, months) in [(drill, 4), (tires, 7), (photos, 5), (layers, 6)] { try store.confirm(item, on: ago(months: months)) }
        try store.confirm(passport, on: ago(days: 2))
        try store.move(goggles, to: rack)

        let today = CalendarDay(.now)
        func day(_ offset: Int) -> CalendarDay { today.adding(days: offset) ?? today }
        // Lent two evenings ago, so its history line and "Moved 2 days ago" fit the store shots' 9:41 status bar.
        let lentEvening = Calendar.current.date(bySettingHour: 18, minute: 30, second: 0, of: ago(days: 2)) ?? .now
        try store.lend(drill, to: "Sam", askBackOn: day(5), on: lentEvening)

        let kit = try store.addKit(name: "Ski trip")
        _ = try store.setKitEntry(kit: kit, name: "", item: goggles, unit: 1, perNight: false, condition: .always)
        _ = try store.setKitEntry(kit: kit, name: "", item: layers, unit: 1, perNight: false, condition: .always)
        _ = try store.setKitEntry(kit: kit, name: "Wool socks", item: nil, unit: 1, perNight: false, perDay: true, condition: .always)
        _ = try store.setKitEntry(kit: kit, name: "Sunscreen", item: nil, unit: 1, perNight: false, condition: .always)
        let trip = try store.addTrip(TripDetails(name: "Ski trip", start: day(10), end: day(14)), kit: kit)
        if let entry = trip.entries.first(where: { $0.item?.id == goggles.id }) { try store.pack(entry, count: entry.requiredCount) }
    }

    /// A second home, "Cabin", with a Pantry and some jam in it, for links that cross homes. The first home stays current.
    @MainActor static func addSecondHome(_ store: LocaliserStore) throws {
        guard let first = store.currentHome, store.homes.count == 1 else { return }
        _ = try store.addHome(name: "Cabin")
        let pantry = try store.addPlace(name: "Pantry")
        try store.addItem(name: "Jam", place: pantry)
        store.switchHome(to: first)
    }

    /// What the store screenshots show on top of the sample library: several chargers, a tin deep in the garage, and a trip
    /// that's nearly packed. `--store-demo`, or `--store-demo-before` for the one that writes the spare charger down.
    @MainActor static func addStoreThings(_ store: LocaliserStore, spareCharger: Bool) throws {
        guard !store.items.contains(where: { $0.name == "Phone charger" }) else { return }
        func add(_ name: String, _ path: String, aliases: String = "", isPrivate: Bool = false, daysAgo: Int) throws {
            let thing = try store.addItem(name: name, place: try store.place(forPath: path), aliases: aliases, isPrivate: isPrivate)
            let day = Calendar.current.date(byAdding: .day, value: -daysAgo, to: .now) ?? .now
            thing.createdAt = day; thing.confirmedAt = day
        }
        try add("Birth certificate", "Office › Filing cabinet", isPrivate: true, daysAgo: 200)
        try add("Sunglasses", "Hall closet", daysAgo: 120)
        try add("Tape measure", "Garage › Back wall › Blue tin", daysAgo: 90)
        try add("Spare batteries", "Garage › Back wall › Blue tin", daysAgo: 60)
        try add("Travel charger", "Office › Left drawer", daysAgo: 45)
        try add("Phone charger", "Bedroom › Drawer 3", daysAgo: 30)
        if spareCharger { try add("Spare charger", "Garage › Back wall › Blue tin", aliases: "USB-C adapter", daysAgo: 12) }
        if let first = store.currentHome, let cabin = store.homes.first(where: { $0.name == "Cabin" }) {
            store.switchHome(to: cabin)
            try add("Camera charger", "Pantry › Travel box", daysAgo: 70)
            store.switchHome(to: first)
        }
        guard let trip = store.trips.first else { return }
        for entry in trip.entries where entry.item?.name != "Base layers" { try store.pack(entry, count: entry.requiredCount) }
        if let locked = trip.tasks.first(where: { $0.title == "Lock doors" }) { try store.checkTask(locked, checked: true) }
        try store.save()
    }

    /// hereabouts://demo/item/<name> and hereabouts://demo/place/<name>: the link to the thing or place with that name.
    @MainActor static func link(for url: URL, in store: LocaliserStore) -> AppLink? {
        guard url.scheme == "hereabouts", url.host() == "demo" else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }
        guard parts.count == 2 else { return nil }
        switch parts[0] {
        case "item": return store.items.first { $0.name == parts[1] }.map { .item($0.id) }
        case "place": return store.places.first { $0.name == parts[1] }.map { .place($0.id) }
        default: return nil
        }
    }
}
#endif
