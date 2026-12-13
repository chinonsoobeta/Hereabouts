import XCTest
@testable import Localiser

@MainActor final class ShelfPhotoTests: XCTestCase {
    func testCleaningKeepsOrderAndDropsRepeatsAndBlanks() {
        XCTAssertEqual(ShelfReading.clean([" Drill ", "drill", "", "Spirit level.", "  "]), ["Drill", "Spirit level"])
        XCTAssertEqual(ShelfReading.clean(["Blue\nsuitcase"]), ["Blue suitcase"])
        XCTAssertEqual(ShelfReading.clean((1...20).map { "Box \($0)" }).count, 12)
    }

    func testNamesStartWithACapitalLikeTheyWouldInANotebook() {
        XCTAssertEqual(ShelfReading.clean(["laptop", "blue suitcase", "écharpe"]), ["Laptop", "Blue suitcase", "Écharpe"], "Only the first letter changes")
        XCTAssertEqual(ShelfReading.clean(["iPad", "eBook reader", "USB cable", "Tape measure"]), ["iPad", "eBook reader", "USB cable", "Tape measure"], "Names with their own capitals stay as they are")
        XCTAssertEqual(ShelfReading.clean(["drill", "Drill"]), ["Drill"], "Still one of each")
    }

    /// Names someone has edited are saved as they wrote them, or it says what's wrong: never shortened or left out quietly.
    func testEditedNamesFollowTheUsualRules() throws {
        let store = try LocaliserStore(inMemory: true)
        for fine in ["iPad", "drill.", "?", " Saw "] { XCTAssertNil(store.problem(withName: fine), fine) }
        XCTAssertEqual(store.problem(withName: "  "), "Enter a name.")
        XCTAssertEqual(store.problem(withName: String(repeating: "a", count: TextLimit.name + 1)), "Names can be up to 120 characters.")
        XCTAssertEqual(try store.addItems(named: ["drill.", "?"], place: nil).map(\.name), ["drill.", "?"])
    }

    func testFreePlanFitting() {
        XCTAssertEqual(ShelfReading.fitting(5, unlocked: false, activeItems: 17, freeLimit: 20), 3)
        XCTAssertEqual(ShelfReading.fitting(5, unlocked: false, activeItems: 25, freeLimit: 20), 0)
        XCTAssertEqual(ShelfReading.fitting(5, unlocked: false, activeItems: 0, freeLimit: 20), 5)
        XCTAssertEqual(ShelfReading.fitting(5, unlocked: true, activeItems: 25, freeLimit: 20), 5)
    }

    func testStandInReaderAndSavingTogether() async throws {
        let store = try LocaliserStore(inMemory: true)
        let shed = try store.addPlace(name: "Shed")
        let names = ShelfReading.clean(try await StandInShelfReader(result: ["Drill", "Saw", "Drill"]).names(in: Data()))
        try store.addItems(named: names, place: shed)
        XCTAssertEqual(store.items.filter { $0.place == shed }.map(\.name).sorted(), ["Drill", "Saw"])
    }

    func testSavingTogetherKeepsPrivate() throws {
        let store = try LocaliserStore(inMemory: true)
        let saved = try store.addItems(named: ["Ring", "Watch"], place: nil, isPrivate: true)
        XCTAssertEqual(saved.map(\.isPrivate), [true, true])
        XCTAssertEqual(try store.addItems(named: ["Mug"], place: nil).map(\.isPrivate), [false])
    }

    /// If one thing can't be saved, none are, so trying again doesn't write the first ones down twice.
    func testSavingTogetherIsAllOrNothing() throws {
        let store = try LocaliserStore(inMemory: true)
        XCTAssertThrowsError(try store.addItems(named: ["Drill", "Saw", "", "Tape"], place: nil))
        XCTAssertEqual(store.items.map(\.name), [])
        XCTAssertFalse(store.context.hasChanges)
        try store.addItems(named: ["Charger", "Charger"], place: nil)
        XCTAssertEqual(store.items.map(\.name), ["Charger", "Charger"], "Two ticked rows are two things")
    }

    func testReaderFailureIsThrown() async {
        do {
            _ = try await StandInShelfReader(failure: PhotoError.unreadable).names(in: Data())
            XCTFail("Expected a failure")
        } catch {}
    }
}
