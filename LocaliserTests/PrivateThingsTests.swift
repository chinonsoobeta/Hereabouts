import CoreSpotlight
import XCTest
@testable import Localiser

@MainActor
final class PrivateThingsTests: XCTestCase {
    func testPrivateThingsStayOutOfSpotlight() throws {
        let store = try LocaliserStore(inMemory: true)
        let kettle = try store.addItem(name: "Kettle")
        let passport = try store.addItem(name: "Passport", isPrivate: true)
        XCTAssertEqual(Spotlight.indexable(store.items).map(\.id), [kettle.id])
        try store.editItem(kettle, name: "Kettle", place: nil, notes: "", aliases: "", photo: nil, isPrivate: true)
        XCTAssertTrue(Spotlight.indexable(store.items).isEmpty, "Switching to private leaves the index")
        try store.editItem(passport, name: "Passport", place: nil, notes: "", aliases: "", photo: nil)
        XCTAssertTrue(passport.isPrivate, "An edit that doesn't mention privacy leaves it alone")
    }

    func testSiriDoesNotSayWhereAPrivateThingIs() throws {
        let store = try LocaliserStore(inMemory: true)
        let drawer = try store.addPlace(name: "Drawer")
        let passport = try store.addItem(name: "Passport", place: drawer, isPrivate: true)
        let answer = FindThingIntent.answer(for: passport)
        XCTAssertEqual(answer, "That one's private. Open Hereabouts to see it.")
        XCTAssertFalse(answer.contains("Drawer"))
        XCTAssertEqual(ThingEntity(passport).path, "Private")
    }

    func testShortcutsPickerFindsAPrivateThingOnlyByName() throws {
        let store = try LocaliserStore(inMemory: true)
        let drawer = try store.addPlace(name: "Drawer")
        let passport = try store.addItem(name: "Passport", place: drawer, notes: "drawer", isPrivate: true)
        let kettle = try store.addItem(name: "Kettle", place: drawer)
        XCTAssertEqual(ThingQuery.matches("drawer", in: store).map(\.id), [kettle.id])
        let found = ThingQuery.matches("my Passport", in: store)
        XCTAssertEqual(found.map(\.id), [passport.id])
        for part in ["pass", "passp", "passprt", "port", ""] { XCTAssertFalse(ThingQuery.matches(part, in: store).contains(passport), "“\(part)” isn't its name") }
        XCTAssertEqual(ThingQuery.matches("kett", in: store).map(\.id), [kettle.id])
        XCTAssertEqual(found.map(ThingEntity.init).first?.path, "Private")
        // Words from different parts of a thing find it in the app. Outside it, none of a private thing's place, notes,
        // borrower or home may be what finds it.
        try store.lend(passport, to: "Sam", askBackOn: nil)
        XCTAssertEqual(ItemSearch.results(query: "drawer passport", entries: store.searchIndex, archived: false).map(\.id), [passport.id])
        for query in ["drawer passport", "passport drawer", "sam", "sam passport", "passport sam"] {
            XCTAssertTrue(ThingQuery.matches(query, in: store).isEmpty, query)
        }
        XCTAssertEqual(ThingQuery.matches("drawer kettle", in: store).map(\.id), [kettle.id])
    }

    /// Every word of a private name counts, small ones and plurals too: part of it never brings up the rest.
    func testPartOfAPrivateNameNeverBringsItUp() throws {
        let store = try LocaliserStore(inMemory: true)
        for name in ["Vitamin A", "Plan A", "Her diaries", "That book"] { try store.addItem(name: name, aliases: "The spare", isPrivate: true) }
        for part in ["vitamin", "the vitamin", "a vitamin", "vitamins", "plan", "my plan", "diaries", "diary", "her diary", "book", "my", "the", "spare"] {
            XCTAssertEqual(ThingQuery.matches(part, in: store).map(\.name), [], part)
        }
        for (whole, name) in [("Vitamin A", "Vitamin A"), ("my vitamin a", "Vitamin A"), ("the plan A", "Plan A"), ("her diaries", "Her diaries"), ("That book", "That book")] {
            XCTAssertEqual(ThingQuery.matches(whole, in: store).map(\.name), [name], whole)
        }
        XCTAssertEqual(ThingQuery.matches("the spare", in: store).count, 4, "Another name works the same way")
    }

    /// A symbol can be the whole difference between two names. What isn't said aloud, like a hyphen between words, isn't.
    func testASymbolMissingFromAPrivateNameDoesntBringItUp() throws {
        let store = try LocaliserStore(inMemory: true)
        for name in ["Blood type A+", "Blood type B-", "C++ notes", "Drill 90°", "USB-C cable", "Sam's letters, 1998 (old)", "Keys - spare"] { try store.addItem(name: name, isPrivate: true) }
        for part in ["blood type a", "blood type a-", "blood type b", "blood type b+", "c notes", "c+ notes", "c# notes", "drill 90", "keys"] {
            XCTAssertEqual(ThingQuery.matches(part, in: store).map(\.name), [], part)
        }
        try store.addItem(name: "Blood type O -", isPrivate: true)
        XCTAssertTrue(ThingQuery.matches("blood type o", in: store).isEmpty)
        XCTAssertEqual(ThingQuery.matches("blood type o-", in: store).map(\.name), ["Blood type O -"])
        // However the hyphen was typed or pasted: hyphen, non-breaking hyphen, figure dash, en dash, em dash, minus, full width.
        for dash in ["\u{2010}", "\u{2011}", "\u{2012}", "\u{2013}", "\u{2014}", "\u{2212}", "\u{FF0D}"] {
            let store = try LocaliserStore(inMemory: true)
            try store.addItem(name: "Blood type B\(dash)", isPrivate: true); try store.addItem(name: "USB\(dash)C cable", isPrivate: true)
            XCTAssertEqual(ThingQuery.matches("blood type b", in: store).map(\.name), [], dash)
            XCTAssertEqual(ThingQuery.matches("blood type b-", in: store).count, 1, dash)
            if dash != "\u{2212}" { XCTAssertEqual(ThingQuery.matches("usb c cable", in: store).count, 1, dash) }
        }
        for (whole, name) in [("my blood type A+", "Blood type A+"), ("Blood type B-", "Blood type B-"), ("c++ notes", "C++ notes"), ("drill 90°", "Drill 90°"),
                              ("usb c cable", "USB-C cable"), ("Sam’s letters 1998 old", "Sam's letters, 1998 (old)"), ("keys spare", "Keys - spare")] {
            XCTAssertEqual(ThingQuery.matches(whole, in: store).map(\.name), [name], whole)
        }
    }

    /// A thing made private, or a notebook erased, while the list is on its way to Spotlight doesn't come back with it.
    func testAnOlderSpotlightUpdateCantBringAPrivateThingBack() async throws {
        let index = HeldIndex(), usual = Spotlight.system
        Spotlight.system = index
        defer { Spotlight.system = usual }
        let store = try LocaliserStore(inMemory: true)
        let passport = try store.addItem(name: "Passport"), kettle = try store.addItem(name: "Kettle")
        func makePrivate(_ item: Belonging, _ isPrivate: Bool = true) throws { try store.editItem(item, name: item.name, place: nil, notes: "", aliases: "", photo: nil, isPrivate: isPrivate) }

        Spotlight.update(store.items)
        await index.arrives(.clearing)
        try makePrivate(passport); Spotlight.update(store.items)
        await index.letGo()
        await index.arrives(.clearing)
        await index.letGo()
        await index.arrives(.adding)
        XCTAssertEqual(index.added, [[kettle.id.uuidString]], "The list with the passport in it is never sent")
        try makePrivate(kettle); Spotlight.update(store.items)
        await index.letGo()
        await index.arrives(.clearing)
        XCTAssertEqual(index.shown, [], "One already on its way is taken out again once it lands")
        await index.letGo()

        // Erased while a list is landing. The erase reaches the index first, so the list has to take itself out again.
        try makePrivate(kettle, false); Spotlight.update(store.items)
        await index.arrives(.clearing)
        await index.letGo()
        await index.arrives(.adding)
        Spotlight.clear()
        Spotlight.system = usual // What's still under way finishes in the index it started in, not in this one.
        await index.arrives(.clearing)
        await index.letGo(.clearing)
        await index.letGo(.adding)
        XCTAssertEqual(index.added.last, [kettle.id.uuidString])
        XCTAssertEqual(index.shown, [], "Nothing is left of an erased notebook")
    }

    func testRemindersLeaveThePrivateNameOut() throws {
        let store = try LocaliserStore(inMemory: true)
        let ring = try store.addItem(name: "Ring", isPrivate: true)
        let day = try XCTUnwrap(CalendarDay(.now).adding(days: 3))
        try store.lend(ring, to: "Alex", askBackOn: day)
        let deadline = try XCTUnwrap(store.deadlines.first)
        let input = try XCTUnwrap(deadline.reminderInput)
        XCTAssertEqual(input.itemName, ""); XCTAssertEqual(input.person, "")
        let planned = try XCTUnwrap(ReminderPlan.candidates([input], now: .now).first)
        XCTAssertEqual(planned.content(showingNames: true).body, "Ask for something back.")
        XCTAssertTrue(store.inventoryCSV().contains("\"Ring\""), "Exports still include it")
        XCTAssertTrue(store.inventoryCSV().hasPrefix("\"id\",\"name\",\"home\",\"place\",\"notes\",\"other names\",\"archived\",\"private\""))
    }
}

/// Stands in for the system's index, and holds each step up until it's told to let go.
@MainActor private final class HeldIndex: SpotlightIndex {
    enum Step { case clearing, adding }
    private(set) var shown: Set<String> = [], added: [[String]] = []
    private var held: [(step: Step, go: CheckedContinuation<Void, Never>)] = []

    private func hold(_ step: Step) async { await withCheckedContinuation { held.append((step, $0)) } }
    func arrives(_ step: Step, line: UInt = #line) async {
        for _ in 0..<250 where !held.contains(where: { $0.step == step }) { try? await Task.sleep(for: .milliseconds(20)) }
        XCTAssertTrue(held.contains { $0.step == step }, "Never got there", line: line)
    }
    /// Lets a step finish, or all of them, and what follows run.
    func letGo(_ step: Step? = nil) async {
        let going = held.filter { step == nil || $0.step == step }
        held.removeAll { step == nil || $0.step == step }
        for step in going { step.go.resume() }
        try? await Task.sleep(for: .milliseconds(50))
    }

    func deleteSearchableItems(withDomainIdentifiers domainIdentifiers: [String]) async throws { await hold(.clearing); shown = [] }
    func deleteSearchableItems(withIdentifiers identifiers: [String]) async throws { shown.subtract(identifiers) }
    func indexSearchableItems(_ items: [CSSearchableItem]) async throws {
        let ids = items.map(\.uniqueIdentifier)
        added.append(ids); await hold(.adding); shown.formUnion(ids)
    }
}
