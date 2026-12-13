import XCTest
import CoreData
@testable import Localiser

/// Moving several things at once: one save, one Undo, and nothing lost about any of them.
@MainActor
final class MoveThingsTests: XCTestCase {
    private var home: UUID?
    override func setUp() async throws { home = UserDefaults.standard.string(forKey: LocaliserStore.currentHomeKey).flatMap(UUID.init(uuidString:)) }
    override func tearDown() async throws { UserDefaults.standard.set(home?.uuidString, forKey: LocaliserStore.currentHomeKey) }

    func testSeveralThingsMoveTogetherAndUndoPutsEverythingBack() throws {
        let store = try LocaliserStore(inMemory: true)
        let office = try store.addPlace(name: "Office"), tin = try store.addPlace(name: "Blue tin")
        let charger = try store.addItem(name: "Charger", place: office), tape = try store.addItem(name: "Tape", place: office)
        let batteries = try store.addItem(name: "Batteries")
        let then = Date.now.addingTimeInterval(-86_400 * 40)
        for item in [charger, tape, batteries] { try store.confirm(item, on: then) }

        try store.moveTogether([charger, tape, batteries].map(\.id), to: tin)
        XCTAssertEqual(store.undoable?.kind, .moved(3, to: "Blue tin"))
        for item in [charger, tape, batteries] {
            XCTAssertEqual(item.place, tin); XCTAssertEqual(item.movements.count, 1); XCTAssertGreaterThan(item.lastConfirmed, then)
        }
        XCTAssertEqual(charger.movements.first?.fromPath, "Office"); XCTAssertEqual(batteries.movements.first?.toPath, "Blue tin")

        try store.undoLastChange()
        XCTAssertNil(store.undoable)
        XCTAssertEqual([charger, tape, batteries].map { $0.place?.name }, ["Office", "Office", nil])
        for item in [charger, tape, batteries] {
            XCTAssertEqual(item.lastConfirmed, then); XCTAssertTrue(item.movements.isEmpty, "Undo adds nothing to where it's been")
        }
        XCTAssertEqual(try store.context.count(for: NSFetchRequest<NSFetchRequestResult>(entityName: "Movement")), 0)
        XCTAssertFalse(store.context.hasChanges)
    }

    func testAnyOtherChangeEndsTheChanceToUndo() throws {
        let store = try LocaliserStore(inMemory: true)
        let tin = try store.addPlace(name: "Tin")
        let a = try store.addItem(name: "A"), b = try store.addItem(name: "B")
        try store.moveTogether([a.id, b.id], to: tin)
        try store.addPlace(name: "Shelf")
        XCTAssertNil(store.undoable)
        try store.undoLastChange()
        XCTAssertEqual(a.place, tin); XCTAssertEqual(b.place, tin)
    }

    func testALentThingStaysLentAndIsntCountedAsSeen() throws {
        let store = try LocaliserStore(inMemory: true)
        let shed = try store.addPlace(name: "Shed"), tin = try store.addPlace(name: "Tin")
        let drill = try store.addItem(name: "Drill", place: shed), saw = try store.addItem(name: "Saw", place: shed)
        let day = try XCTUnwrap(CalendarDay(.now).adding(days: 9)), lentOn = Date.now.addingTimeInterval(-86_400 * 3)
        try store.lend(drill, to: "Sam", askBackOn: day, on: lentOn)
        let seen = Date.now.addingTimeInterval(-86_400 * 5)
        drill.confirmedAt = seen
        try store.moveTogether([drill.id, saw.id], to: tin)
        XCTAssertEqual(drill.lentTo, "Sam"); XCTAssertEqual(drill.lentAt, lentOn); XCTAssertEqual(drill.openAskBack?.day, day)
        XCTAssertEqual(drill.place, tin); XCTAssertEqual(drill.lastConfirmed, seen)
        XCTAssertEqual(PickBar.lentNote([drill, saw]), "Drill stays with Sam. Only where you keep it changes.")
        XCTAssertNil(PickBar.lentNote([saw]))
    }

    func testAMissingThingIsFoundByMovingItAndUndoLosesItAgain() throws {
        let store = try LocaliserStore(inMemory: true)
        let hall = try store.addPlace(name: "Hall"), tin = try store.addPlace(name: "Tin")
        let tape = try store.addItem(name: "Tape measure", place: hall), glue = try store.addItem(name: "Glue", place: hall)
        let lost = Date.now.addingTimeInterval(-86_400 * 2)
        try store.markMissing(tape, on: lost)
        try store.moveTogether([tape.id, glue.id], to: tin)
        XCTAssertFalse(tape.isMissing); XCTAssertEqual(tape.movements.map(\.kind), [.found]); XCTAssertEqual(glue.movements.map(\.kind), [.moved])
        try store.undoLastChange()
        XCTAssertEqual(tape.missingSince, lost); XCTAssertEqual(tape.place, hall); XCTAssertTrue(tape.movements.isEmpty)
    }

    /// Finding a thing where it was last is still finding it, alone or with others.
    func testAMissingThingIsFoundWhereItAlreadyWas() throws {
        let store = try LocaliserStore(inMemory: true)
        let hall = try store.addPlace(name: "Hall"), drawer = try store.addPlace(name: "Drawer")
        let passport = try store.addItem(name: "Passport", place: drawer), charger = try store.addItem(name: "Charger", place: hall)
        let lost = Date.now.addingTimeInterval(-86_400 * 2)
        for others in [[], [charger.id]] {
            try store.markMissing(passport, on: lost)
            XCTAssertEqual(MoveThingsSheet.offered(in: store, for: drawer).movable.contains(passport), true, "It can be picked in its own place")
            try store.perform(try XCTUnwrap(store.move(dropping: [passport.id] + others, on: drawer)))
            XCTAssertFalse(passport.isMissing); XCTAssertEqual(passport.movements.map(\.kind), [.found]); XCTAssertEqual(passport.place, drawer)
            XCTAssertEqual(store.undoable?.kind, .moved(1 + others.count, to: "Drawer"))
            try store.undoLastChange()
            XCTAssertEqual(passport.missingSince, lost); XCTAssertTrue(passport.movements.isEmpty); XCTAssertEqual(charger.place, hall)
        }
    }

    /// A typed place is made with the move: nothing is left behind if the move doesn't happen, and Undo takes both back.
    func testANewPlaceIsMadeWithTheMoveAndGoesWithUndo() throws {
        let store = try LocaliserStore(inMemory: true)
        let flat = try XCTUnwrap(store.currentHome)
        let garage = try store.addPlace(name: "Garage"), hall = try store.addPlace(name: "Hall")
        let drill = try store.addItem(name: "Drill", place: hall), hammer = try store.addItem(name: "Hammer")
        let cabin = try store.addHome(name: "Cabin")
        let move = PendingMove(ids: [drill.id, hammer.id], newPath: "garage > New shelf > Red box")
        XCTAssertThrowsError(try store.perform(PendingMove(ids: [drill.id, UUID()], newPath: move.newPath)))
        XCTAssertThrowsError(try store.perform(PendingMove(ids: [drill.id], newPath: " > ")))
        XCTAssertEqual(Set(store.places), [garage, hall], "A move that can't happen makes no places"); XCTAssertFalse(store.context.hasChanges)

        try store.perform(move)
        let box = try XCTUnwrap(drill.place)
        XCTAssertEqual(box.path, "Garage › New shelf › Red box"); XCTAssertEqual(hammer.place, box)
        XCTAssertEqual(store.undoable?.kind, .moved(2, to: "Red box"))
        XCTAssertEqual([box.home, drill.home], [flat, flat], "It's made in their home, not the one on screen"); XCTAssertNotEqual(flat, cabin)
        XCTAssertEqual(store.places.count, 4)

        try store.undoLastChange()
        XCTAssertEqual(drill.place, hall); XCTAssertNil(hammer.place); XCTAssertTrue(drill.movements.isEmpty)
        XCTAssertEqual(Set(store.places), [garage, hall]); XCTAssertFalse(store.context.hasChanges)

        try store.perform(PendingMove(ids: [drill.id], newPath: "Garage"))
        XCTAssertEqual(drill.place, garage, "One that's already there is used"); XCTAssertEqual(store.places.count, 2)
    }

    /// Packed things stay with their trip, and things in another home stay there. One that can't go stops the rest.
    func testAllOfThemMoveOrNoneDo() throws {
        let store = try LocaliserStore(inMemory: true)
        let flat = try XCTUnwrap(store.currentHome)
        let hall = try store.addPlace(name: "Hall"), tin = try store.addPlace(name: "Tin")
        let hat = try store.addItem(name: "Hat", place: hall), scarf = try store.addItem(name: "Scarf", place: hall), here = try store.addItem(name: "Here", place: tin)
        let old = try store.addItem(name: "Old", place: hall)
        try store.setArchived(old, true)
        let kit = try store.addKit(name: "Ski")
        try store.setKitEntry(kit: kit, name: "", item: scarf, unit: 1, perNight: false, condition: .always)
        let trip = try store.addTrip(TripDetails(name: "Ski trip", start: CalendarDay(.now), end: CalendarDay(.now)), kit: kit)
        try store.pack(try XCTUnwrap(trip.entries.first), count: 1)
        try store.addHome(name: "Cabin")
        let lamp = try store.addItem(name: "Lamp")
        store.switchHome(to: flat)

        XCTAssertNil(store.moveBlock(hat, to: tin))
        XCTAssertEqual(store.moveBlock(scarf, to: tin), .packed("Ski trip")); XCTAssertNil(store.moveBlock(scarf, to: tin, alone: true), "Its own page still moves it")
        XCTAssertEqual(store.moveBlock(here, to: tin), .here); XCTAssertEqual(store.moveBlock(lamp, to: tin), .otherHome); XCTAssertEqual(store.moveBlock(old, to: tin), .gone)
        for (bad, why) in [(scarf.id, LocaliserError.packedMeanwhile("Scarf", "Ski trip")), (lamp.id, .wrongHome), (old.id, .selectionChanged), (hat.id, .selectionChanged), (UUID(), .selectionChanged)] {
            XCTAssertThrowsError(try store.moveTogether([hat.id, bad], to: tin)) { XCTAssertEqual($0 as? LocaliserError, why) }
        }
        XCTAssertThrowsError(try store.moveTogether([], to: tin))
        XCTAssertThrowsError(try store.moveTogether([here.id], to: tin)) { XCTAssertEqual($0 as? LocaliserError, .alreadyThere) }
        XCTAssertEqual(hat.place, hall); XCTAssertTrue(hat.movements.isEmpty); XCTAssertNil(store.undoable)
        // What's dropped goes whole or not at all, and the one in the way is named.
        XCTAssertNil(store.move(dropping: [here.id], on: tin), "Nothing to do for one already there")
        let dropped = try XCTUnwrap(store.move(dropping: [hat.id, scarf.id, here.id], on: tin))
        XCTAssertEqual(dropped.ids, [hat.id, scarf.id, here.id])
        XCTAssertThrowsError(try store.perform(dropped)) {
            XCTAssertEqual(($0 as? LocaliserError)?.errorDescription, "Scarf is packed for Ski trip, so nothing was moved. Unpack it, or leave it out.")
        }
        XCTAssertEqual(hat.place, hall); XCTAssertNil(store.undoable)

        let offered = MoveThingsSheet.offered(in: store, for: tin)
        XCTAssertEqual(offered.movable.map(\.name), ["Hat"])
        XCTAssertEqual(offered.staying.map(\.item.name), ["Here", "Scarf"])
        XCTAssertEqual(offered.staying.map(\.why), ["Already here", "Unpack it from the trip first"])

        try store.moveTogether([here.id, hat.id], to: tin)
        XCTAssertEqual(store.undoable?.kind, .moved(1, to: "Tin"), "One already there isn't moved, or counted")
        XCTAssertTrue(here.movements.isEmpty)
    }

    func testPrivateThingsStayPrivateAndThingsCanLoseTheirPlace() throws {
        let store = try LocaliserStore(inMemory: true)
        let safe = try store.addPlace(name: "Safe")
        let passport = try store.addItem(name: "Passport", place: safe, isPrivate: true), ring = try store.addItem(name: "Ring", place: safe)
        try store.moveTogether([passport.id, ring.id], to: nil)
        XCTAssertNil(passport.place); XCTAssertTrue(passport.isPrivate); XCTAssertEqual(store.undoable?.kind, .moved(2, to: nil))
        XCTAssertNotNil(passport.home)
        XCTAssertEqual(UndoToast.text(.moved(2, to: nil)), "Moved 2 things. They have no place now.")
        XCTAssertEqual(UndoToast.text(.moved(1, to: "Tin")), "Moved 1 thing to Tin.")
        XCTAssertGreaterThan(UndoToast.seconds(.moved(2, to: nil), assisted: false), UndoToast.seconds(.deleted("Ring"), assisted: false))
        XCTAssertEqual(UndoToast.seconds(.deleted("Ring"), assisted: true), 10)
    }

    /// Moving what's already written down is never a new thing, so a full free notebook moves all 25, and 50 is no different.
    func testAFullNotebookMovesAndUndoesAllOfIt() throws {
        for count in [CreationKind.item.freeLimit, 50] {
            let store = try LocaliserStore(inMemory: true)
            let hall = try store.addPlace(name: "Hall"), tin = try store.addPlace(name: "Tin")
            for number in 0..<count { try store.addItem(name: "Thing \(number)", place: hall) }
            try store.moveTogether(store.items.map(\.id), to: tin)
            XCTAssertEqual(tin.activeItemCount, count); XCTAssertEqual(hall.activeItemCount, 0)
            try store.undoLastChange()
            XCTAssertEqual(hall.activeItemCount, count); XCTAssertTrue(store.items.allSatisfy { $0.movements.isEmpty })
        }
    }

    // MARK: Where is it, and All things

    /// The answer first, then where it's kept when that's somewhere else: missing, lent, packed, then its place.
    func testWhereaboutsAnswersInOneOrder() throws {
        let store = try LocaliserStore(inMemory: true)
        let garage = try store.addPlace(name: "Garage"), wall = try store.addPlace(name: "Back wall", parent: garage)
        let goggles = try store.addItem(name: "Ski goggles", place: wall), spare = try store.addItem(name: "Spare")
        XCTAssertEqual(goggles.whereabouts.now, "Garage › Back wall"); XCTAssertNil(goggles.whereabouts.kept)
        XCTAssertEqual(spare.whereabouts.now, "No place yet")
        let kit = try store.addKit(name: "Ski")
        for item in [goggles, spare] { try store.setKitEntry(kit: kit, name: "", item: item, unit: 1, perNight: false, condition: .always) }
        let trip = try store.addTrip(TripDetails(name: "Ski trip", start: CalendarDay(.now), end: CalendarDay(.now)), kit: kit)
        for entry in trip.entries { try store.pack(entry, count: 1) }
        XCTAssertEqual(goggles.whereabouts.now, "Packed for Ski trip"); XCTAssertEqual(goggles.whereabouts.kept, "Usually in Garage › Back wall")
        XCTAssertEqual(spare.whereabouts.now, "Packed for Ski trip"); XCTAssertNil(spare.whereabouts.kept)
        try store.lend(goggles, to: "Sam", askBackOn: nil)
        XCTAssertTrue(goggles.whereabouts.now.hasPrefix("With Sam since ")); XCTAssertEqual(goggles.whereabouts.kept, "Usually in Garage › Back wall")
        try store.markMissing(goggles)
        XCTAssertTrue(goggles.whereabouts.now.hasPrefix("Missing since ")); XCTAssertEqual(goggles.whereabouts.kept, "Last in Garage › Back wall")
        XCTAssertTrue(FindThingIntent.answer(for: goggles).contains("is marked missing"), "Siri answers in the same order")
    }

    func testAllThingsListsOneKindAtATimeByName() throws {
        let store = try LocaliserStore(inMemory: true)
        let flat = try XCTUnwrap(store.currentHome)
        let hall = try store.addPlace(name: "Hall")
        let kettle = try store.addItem(name: "kettle", place: hall), adapter = try store.addItem(name: "Adapter"), drill = try store.addItem(name: "Drill", place: hall)
        let old = try store.addItem(name: "Old radio", place: hall)
        try store.setArchived(old, true); try store.lend(drill, to: "Sam", askBackOn: nil); try store.markMissing(kettle)
        let cabin = try store.addHome(name: "Cabin")
        let lamp = try store.addItem(name: "Lamp")
        func names(_ filter: AllThings.Filter, _ home: HomeRecord?) -> [String] { AllThings.things(in: store, home: home, filter).map(\.name) }
        XCTAssertEqual(names(.active, flat), ["Adapter", "Drill", "kettle"]); XCTAssertEqual(names(.active, nil), ["Adapter", "Drill", "kettle", "Lamp"])
        XCTAssertEqual(names(.active, cabin), [lamp.name]); XCTAssertEqual(names(.unplaced, flat), [adapter.name]); XCTAssertEqual(names(.missing, flat), ["kettle"])
        XCTAssertEqual(names(.lent, flat), ["Drill"]); XCTAssertEqual(names(.archived, flat), ["Old radio"]); XCTAssertEqual(names(.packed, nil), [])
        XCTAssertEqual(AllThings.letter("Étagère"), "E"); XCTAssertEqual(AllThings.letter("  kettle"), "K"); XCTAssertEqual(AllThings.letter("3-way plug"), "#"); XCTAssertEqual(AllThings.letter(""), "#")
    }

    /// A thing from another home stays open in All things, and is put down anywhere else.
    func testAPickedThingStaysWhereItsListIs() throws {
        let store = try LocaliserStore(inMemory: true)
        let flat = try XCTUnwrap(store.currentHome)
        try store.addHome(name: "Cabin")
        let lamp = try store.addItem(name: "Lamp")
        store.switchHome(to: flat)
        let ui = WindowState()
        ui.wide = true
        ui.destination = .allThings; ui.selectedItem = lamp.id
        ui.dropStaleSelection(in: store); XCTAssertEqual(ui.selectedItem, lamp.id)
        // It closes when the list is changed to one it isn't in, and stays through anything that isn't a change of list.
        ui.all.everyHome = true
        ui.dropExcluded(in: store); XCTAssertEqual(ui.selectedItem, lamp.id)
        ui.all.filter = .missing
        ui.dropExcluded(in: store); XCTAssertNil(ui.selectedItem)
        ui.all = AllThings(); ui.selectedItem = lamp.id
        ui.dropExcluded(in: store); XCTAssertNil(ui.selectedItem, "The list is the flat's")
        ui.selectedItem = lamp.id
        ui.destination = .places
        ui.dropStaleSelection(in: store); XCTAssertNil(ui.selectedItem)
        for open in [{ ui.choosingMove = true }, { ui.movePick = PendingMove(ids: [lamp.id]) }, { ui.moving = PendingMove(ids: [lamp.id]) }] {
            XCTAssertFalse(ui.sheetOpen); open(); XCTAssertTrue(ui.sheetOpen)
            ui.choosingMove = false; ui.movePick = nil; ui.moving = nil
        }
    }
}
