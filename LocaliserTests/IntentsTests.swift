import XCTest
@testable import Localiser

@MainActor
final class IntentsTests: XCTestCase {
    nonisolated override func tearDown() async throws {
        await MainActor.run { IntentLibrary.store = nil }
        try await super.tearDown()
    }

    func testWhereIsAnswersFromTheNotebook() throws {
        let store = try LocaliserStore(inMemory: true)
        IntentLibrary.store = store
        let hall = try store.addPlace(name: "Hall closet")
        let shelf = try store.addPlace(name: "Top shelf", parent: hall)
        let passport = try store.addItem(name: "Passport", place: shelf)
        let loose = try store.addItem(name: "Torch", place: nil)
        XCTAssertEqual(FindThingIntent.answer(for: passport), "Passport is in Hall closet › Top shelf.")
        XCTAssertEqual(FindThingIntent.answer(for: loose), "You've saved Torch, but haven't added a place yet.")
        try store.setArchived(passport, true)
        XCTAssertEqual(FindThingIntent.answer(for: passport), "Passport is archived. It was last in Hall closet › Top shelf.")
        try store.setArchived(loose, true)
        XCTAssertEqual(FindThingIntent.answer(for: loose), "Torch is archived.")
    }

    /// Siri says the path aloud innermost first, joined the way the notebook nests places ("in"), never with "›" and
    /// never with words it can't know, such as "on" or "of". The screen keeps the written path (Dec 2026).
    func testSpokenAnswersReadAsSentences() throws {
        let store = try LocaliserStore(inMemory: true)
        let garage = try store.addPlace(name: "Garage")
        let wall = try store.addPlace(name: "Back wall", parent: garage)
        let tin = try store.addPlace(name: "Blue tin", parent: wall)
        let charger = try store.addItem(name: "Spare charger", place: tin)
        let box = try store.addItem(name: "IKEA box", place: garage)
        XCTAssertEqual(FindThingIntent.answer(for: charger, spoken: true), "You keep your spare charger in Blue tin, in Back wall, in Garage.")
        XCTAssertEqual(FindThingIntent.answer(for: charger), "Spare charger is in Garage › Back wall › Blue tin.", "The written answer is unchanged")
        XCTAssertEqual(FindThingIntent.answer(for: box, spoken: true), "You keep your IKEA box in Garage.", "Capitals that mean something stay")
        try store.lend(charger, to: "Sam", askBackOn: nil, on: Date(timeIntervalSince1970: 1_800_000_000))
        XCTAssertFalse(FindThingIntent.answer(for: charger, spoken: true).contains("›"))
        try store.gotBack(charger)
        try store.markMissing(charger)
        XCTAssertEqual(FindThingIntent.answer(for: charger, spoken: true), "Spare charger is marked missing. It was last in Blue tin, in Back wall, in Garage.")
        charger.missingSince = nil
        let cabin = try store.addHome(name: "Cabin")
        let porch = try store.addPlace(name: "Porch", home: cabin)
        let lamp = try store.addItem(name: "Lamp", place: porch)
        XCTAssertEqual(FindThingIntent.answer(for: lamp, severalHomes: true, spoken: true), "You keep your lamp in Porch, in Cabin.")
        XCTAssertEqual(FindThingIntent.answer(for: lamp, severalHomes: true), "Lamp is in Cabin › Porch.")
        charger.isPrivate = true
        XCTAssertEqual(FindThingIntent.answer(for: charger, spoken: true), "That one's private. Open Hereabouts to see it.", "Private stays private aloud too")
    }

    func testThingQueryMatchesNamesAndAliasesButNotArchived() async throws {
        let store = try LocaliserStore(inMemory: true)
        IntentLibrary.store = store
        _ = try store.addItem(name: "Passports (family)", aliases: "travel documents")
        let old = try store.addItem(name: "Old passport")
        try store.setArchived(old, true)
        let byName = try await ThingQuery().entities(matching: "passport")
        XCTAssertEqual(byName.map(\.name), ["Passports (family)"])
        let byAlias = try await ThingQuery().entities(matching: "travel")
        XCTAssertEqual(byAlias.map(\.name), ["Passports (family)"])
    }

    func testSiriGetsEveryShareableThingMostRecentlyConfirmedFirst() async throws {
        let store = try LocaliserStore(inMemory: true)
        IntentLibrary.store = store
        for index in 0..<30 { _ = try store.addItem(name: "Thing \(index)") }
        _ = try store.addItem(name: "Secret", isPrivate: true)
        let old = try store.addItem(name: "Old")
        try store.setArchived(old, true)
        let gone = try store.addItem(name: "Gone")
        try store.deleteItem(gone)
        let first = try XCTUnwrap(store.items.first { $0.name == "Thing 0" })
        try store.confirm(first, on: .now.addingTimeInterval(60))
        let names = try await ThingQuery().suggestedEntities().map(\.name)
        XCTAssertEqual(names.count, 30, "More than the old 12, and not the private, archived or deleted ones")
        XCTAssertEqual(names.first, "Thing 0", "Most recently confirmed leads")
        for left in ["Secret", "Old", "Gone"] { XCTAssertFalse(names.contains(left), left) }
    }

    func testSiriNamesStopAtTheCap() throws {
        let store = try LocaliserStore(inMemory: true)
        for index in 0..<(ShortcutParameters.cap + 5) { _ = try store.addItem(name: "Thing \(index)") }
        XCTAssertEqual(ThingQuery.shareable(in: store).count, ShortcutParameters.cap)
        XCTAssertEqual(ThingQuery.shareable(in: store, limit: 3).count, 3)
    }

    func testTurningAThingPrivateTakesItOutOfWhatSiriIsTold() throws {
        let store = try LocaliserStore(inMemory: true)
        let ring = try store.addItem(name: "Ring")
        XCTAssertEqual(ThingQuery.shareable(in: store).map(\.id), [ring.id])
        try store.editItem(ring, name: "Ring", place: nil, notes: "", aliases: "", photo: nil, isPrivate: true)
        XCTAssertTrue(ThingQuery.shareable(in: store).isEmpty)
    }

    func testSiriIsToldOnceAfterABurstOfChanges() async throws {
        var calls = 0
        // Its own instance, so the app running as the test host can't add calls.
        let parameters = ShortcutParameters(delay: .milliseconds(100)) { calls += 1 }
        for _ in 0..<200 { parameters.schedule() }
        XCTAssertEqual(calls, 0, "Nothing is sent in the middle of the burst")
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertEqual(calls, 1)
        parameters.schedule()
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertEqual(calls, 2, "A later change is sent again")
    }

    func testAddThingWritesItDownInTheChosenPlace() async throws {
        let store = try LocaliserStore(inMemory: true)
        IntentLibrary.store = store
        let garage = try store.addPlace(name: "Garage")
        let intent = AddThingIntent()
        intent.name = "Drill"
        intent.place = PlaceEntity(garage, severalHomes: false)
        _ = try await intent.perform()
        XCTAssertEqual(store.items.first?.name, "Drill")
        XCTAssertEqual(store.items.first?.place?.id, garage.id)
    }

    func testAddThingStopsAtTheFreeAllowance() async throws {
        let store = try LocaliserStore(inMemory: true)
        IntentLibrary.store = store
        for index in 0..<CreationKind.item.freeLimit { _ = try store.addItem(name: "Thing \(index)") }
        let intent = AddThingIntent()
        intent.name = "One too many"
        do {
            _ = try await intent.perform()
            XCTFail("Should stop at the free allowance")
        } catch let error as HereaboutsIntentError {
            XCTAssertEqual(error, .freeLimit)
        }
        XCTAssertEqual(store.activeItemCount, CreationKind.item.freeLimit)
    }
    func testMissingAnswerAndPrivacyPrecedence() throws {
        let store = try LocaliserStore(inMemory: true)
        let drawer = try store.addPlace(name: "Drawer")
        let item = try store.addItem(name: "Passport", place: drawer)
        try store.markMissing(item)
        XCTAssertEqual(FindThingIntent.answer(for: item), "Passport is marked missing. It was last in Drawer.")
        item.place = nil
        XCTAssertEqual(FindThingIntent.answer(for: item), "Passport is marked missing.")
        item.archived = true
        XCTAssertEqual(FindThingIntent.answer(for: item), "Passport is archived.")
        item.isPrivate = true
        XCTAssertEqual(FindThingIntent.answer(for: item), "That one's private. Open Hereabouts to see it.")
    }

    func testPlaceChoicesNameTheHomeWhenThereAreSeveral() throws {
        let store = try LocaliserStore(inMemory: true)
        let hall = try store.addPlace(name: "Hall")
        XCTAssertEqual(PlaceEntity(hall, severalHomes: store.hasSeveralHomes).title, "Hall")
        let boat = try store.addHome(name: "The boat")
        let deck = try store.addPlace(name: "Deck", home: boat)
        let entity = PlaceEntity(deck, severalHomes: store.hasSeveralHomes)
        XCTAssertEqual(entity.title, "The boat › Deck")
        XCTAssertEqual(entity.path, "Deck")
    }

    func testSiriTipsAreShownOnceEach() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "SiriTipsTests.\(UUID().uuidString)"))
        XCTAssertTrue(SiriTip.allCases.allSatisfy { $0.isShown(in: defaults) }, "Both start out showing")
        SiriTip.whereIs.dismiss(in: defaults)
        XCTAssertFalse(SiriTip.whereIs.isShown(in: defaults))
        XCTAssertTrue(SiriTip.writeDown.isShown(in: defaults), "Dismissing one leaves the other")
        SiriTip.writeDown.dismiss(in: defaults)
        XCTAssertFalse(SiriTip.writeDown.isShown(in: defaults))
        XCTAssertNotEqual(SiriTip.whereIs.key, SiriTip.writeDown.key)
    }
}
