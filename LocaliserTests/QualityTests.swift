import XCTest
import CoreData
@testable import Localiser

/// Scores the voice parser and search against the fixtures in `Quality/` (see its README), and times search.
@MainActor final class QualityTests: XCTestCase {
    private struct CaptureFixture: Decodable {
        struct Sentence: Decodable { var text: String; var name: String; var place: String? }
        var threshold: Double
        var places: [String]
        var sentences: [Sentence]
    }

    private struct SearchFixture: Decodable {
        struct Thing: Decodable { var name: String; var aliases: String; var place: String; var notes: String }
        struct Pair: Decodable { var query: String; var expect: String }
        var threshold: Double
        var topN: Int
        var things: [Thing]
        var pairs: [Pair]
        var exact: Exact

        struct Exact: Decodable {
            struct Thing: Decodable { var name: String; var aliases: String?; var home: String; var place: String?; var notes: String?; var lentTo: String?; var archived: Bool? }
            struct Pair: Decodable { var query: String; var expect: [String]; var anyOrder: Bool? }
            var home: String
            var things: [Thing]
            var pairs: [Pair]
        }
    }

    private func fixture<T: Decodable>(_ name: String, as type: T.Type) throws -> T {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json"), "Missing fixture \(name).json")
        return try JSONDecoder().decode(T.self, from: Data(contentsOf: url))
    }

    func testCaptureSentencesThroughTheVoiceParser() throws {
        let fixture = try fixture("quality-capture", as: CaptureFixture.self)
        XCTAssertFalse(fixture.sentences.isEmpty)
        let places = fixture.places.map { VoiceParser.Candidate(id: UUID(), path: $0.components(separatedBy: " › ")) }
        let parser = VoiceParser()
        var right = 0
        var misses: [String] = []
        for sentence in fixture.sentences {
            let result = parser.parse(sentence.text, places: places)
            let place = result?.placeID.flatMap { id in places.first { $0.id == id } }?.path.joined(separator: " › ")
            if result?.name.lowercased() == sentence.name.lowercased() && place == sentence.place { right += 1 }
            else { misses.append("  \(sentence.text) -> \(result?.name ?? "nothing") / \(place ?? "no place"), wanted \(sentence.name) / \(sentence.place ?? "no place")") }
        }
        let score = Double(right) / Double(fixture.sentences.count)
        print("Quality capture: \(right) of \(fixture.sentences.count) right (\(Int(score * 100))%, needs \(Int(fixture.threshold * 100))%)" + (misses.isEmpty ? "" : "\n" + misses.joined(separator: "\n")))
        XCTAssertGreaterThanOrEqual(score, fixture.threshold, misses.joined(separator: "\n"))
    }

    func testSearchPairsFindTheExpectedThing() throws {
        let fixture = try fixture("quality-search", as: SearchFixture.self)
        XCTAssertFalse(fixture.pairs.isEmpty)
        let store = try LocaliserStore(inMemory: true)
        for thing in fixture.things {
            let place = thing.place.isEmpty ? nil : try store.place(forPath: thing.place)
            try store.addItem(name: thing.name, place: place, notes: thing.notes, aliases: thing.aliases)
        }
        var hits = 0
        var misses: [String] = []
        for pair in fixture.pairs {
            let found = ItemSearch.results(query: pair.query, entries: store.searchIndex, archived: false).prefix(fixture.topN).map(\.name)
            if found.contains(pair.expect) { hits += 1 }
            else { misses.append("  \"\(pair.query)\" -> \(found.isEmpty ? "nothing" : found.joined(separator: ", ")), wanted \(pair.expect)") }
        }
        let score = Double(hits) / Double(fixture.pairs.count)
        print("Quality search: \(hits) of \(fixture.pairs.count) found in the first \(fixture.topN) (\(Int(score * 100))%, needs \(Int(fixture.threshold * 100))%)" + (misses.isEmpty ? "" : "\n" + misses.joined(separator: "\n")))
        XCTAssertGreaterThanOrEqual(score, fixture.threshold, misses.joined(separator: "\n"))
    }

    /// Searches where a wrong answer misleads: what's found, its order, and nothing else.
    func testSearchesThatHaveToBeRight() throws {
        let fixture = try fixture("quality-search", as: SearchFixture.self).exact
        XCTAssertFalse(fixture.pairs.isEmpty)
        let store = try LocaliserStore(inMemory: true)
        let before = store.currentHomeID
        defer { store.currentHomeID = before; UserDefaults.standard.set(before?.uuidString, forKey: LocaliserStore.currentHomeKey) }
        var homes: [String: HomeRecord] = [:]
        for name in Set(fixture.things.map(\.home)).sorted() {
            if homes.isEmpty { let first = try XCTUnwrap(store.currentHome); try store.renameHome(first, to: name); homes[name] = first }
            else { homes[name] = try store.addHome(name: name) }
        }
        for thing in fixture.things {
            store.switchHome(to: try XCTUnwrap(homes[thing.home]))
            let place = try thing.place.map { try store.place(forPath: $0) }
            let item = try store.addItem(name: thing.name, place: place, notes: thing.notes ?? "", aliases: thing.aliases ?? "")
            if let person = thing.lentTo { try store.lend(item, to: person, askBackOn: nil) }
            if thing.archived == true { try store.setArchived(item, true) }
        }
        let looking = try XCTUnwrap(homes[fixture.home])
        store.switchHome(to: looking)
        for pair in fixture.pairs {
            let found = ItemSearch.results(query: pair.query, entries: store.searchIndex, archived: false, home: looking.id).map { item in
                fixture.things.filter { $0.name == item.name }.count > 1 ? "\(item.name), \(item.home?.name ?? "")" : item.name
            }
            if pair.anyOrder == true { XCTAssertEqual(found.sorted(), pair.expect.sorted(), "\"\(pair.query)\"") }
            else { XCTAssertEqual(found, pair.expect, "\"\(pair.query)\"") }
        }
    }

    func testOneSlipIsOneLetter() {
        func slip(_ a: String, _ b: String) -> Bool { ItemSearch.isOneSlip(Array(a), Array(b)) }
        for (a, b) in [("tent", "tent"), ("tnet", "tent"), ("drawr", "drawer"), ("drawerr", "drawer"), ("xrawer", "drawer"), ("rawer", "drawer"), ("drawre", "drawer"), ("drawe", "drawer")] {
            XCTAssertTrue(slip(a, b), "\(a) \(b)"); XCTAssertTrue(slip(b, a), "\(b) \(a)")
        }
        for (a, b) in [("tnte", "tent"), ("drwr", "drawer"), ("ttne", "tent"), ("kettle", "metals"), ("", "ab")] {
            XCTAssertFalse(slip(a, b), "\(a) \(b)"); XCTAssertFalse(slip(b, a), "\(b) \(a)")
        }
    }

    /// Punctuation, accents, hyphens and the shorter ways people type things.
    func testSearchReadsWordsTheWayPeopleTypeThem() {
        func finds(_ query: String, _ name: String, place: String = "", notes: String = "") -> Bool {
            ItemSearch.score(query: query, name: name, aliases: "", place: place, notes: notes) != nil
        }
        XCTAssertTrue(finds("wifi", "Wi-Fi router")); XCTAssertTrue(finds("wi-fi", "Wifi router")); XCTAssertTrue(finds("tshirt", "T-shirt"))
        XCTAssertTrue(finds("mums", "Mum's ring")); XCTAssertTrue(finds("mum ring", "Mum\u{2019}s ring")); XCTAssertTrue(finds("mum's", "Mum\u{2019}s ring"))
        XCTAssertTrue(finds("etagere", "Perceuse", place: "Garage \u{203A} L\u{2019}\u{E9}tag\u{E8}re"))
        XCTAssertTrue(finds("pack", "Backpack")); XCTAssertTrue(finds("hall pack", "Backpack", place: "Hall")); XCTAssertTrue(finds("room", "Soap", place: "Bathroom"))
        XCTAssertTrue(finds("my drill", "Drill")); XCTAssertTrue(finds("the", "Thermos"), "A small word on its own is the start of something")
        XCTAssertFalse(finds("cat", "Car"), "Three letters are too few to guess at"); XCTAssertFalse(finds("rack 3", "Drill", place: "Rack 13"))
        // A number is whole or it isn't that number, in a name as much as a place. Letters after it are still a start.
        for (typed, name) in [("3", "Box 13"), ("3", "Box 30"), ("box 3", "Box 30"), ("box 3", "Box 30 lid"), ("wd4", "WD40"), ("2", "12 candles"), ("٣", "Box ٣٠"), ("box ٣", "Box ١٣"), ("3", "Box ３０")] { XCTAssertFalse(finds(typed, name), "\(typed), \(name)") }
        for (typed, name) in [("3", "Box 3"), ("box 3", "Box 30 or Box 3"), ("wd", "WD40"), ("2x", "2x4 planks"), ("13", "Box 13"), ("٣", "Box ٣"), ("3", "Box ٣"), ("box 30", "Box ３０")] { XCTAssertTrue(finds(typed, name), "\(typed), \(name)") }
        XCTAssertFalse(finds("shelf 1", "Drill", place: "Shelf 12")); XCTAssertTrue(finds("shelf 12", "Drill", place: "Shelf 12"))
        XCTAssertFalse(finds("lapotp", "Case", notes: "Fits the laptop"), "Notes are matched as written")
        XCTAssertFalse(finds("+", "Drill")); XCTAssertTrue(finds("  ", "Drill"))
    }

    /// With one home its name isn't searched, or every thing would match it.
    func testAHomesNameIsOnlySearchedWhenThereAreSeveral() throws {
        let store = try LocaliserStore(inMemory: true)
        let before = store.currentHomeID
        defer { store.currentHomeID = before; UserDefaults.standard.set(before?.uuidString, forKey: LocaliserStore.currentHomeKey) }
        let first = try XCTUnwrap(store.currentHome)
        try store.renameHome(first, to: "Flat")
        let kettle = try store.addItem(name: "Kettle")
        func found(_ query: String) -> [UUID] { ItemSearch.results(query: query, entries: store.searchIndex, archived: false).map(\.id) }
        XCTAssertEqual(found("flat"), [])
        try store.addHome(name: "Cabin")
        let lamp = try store.addItem(name: "Lamp")
        XCTAssertEqual(found("flat"), [kettle.id]); XCTAssertEqual(found("cabin"), [lamp.id])
        try store.renameHome(first, to: "Apartment")
        XCTAssertEqual(found("flat"), []); XCTAssertEqual(found("apartment kettle"), [kettle.id])
    }

    /// After a save, words that didn't change are kept. What's found has to match an index made from nothing.
    func testTheIndexKeptBetweenSavesMatchesANewOne() throws {
        let store = try LocaliserStore(inMemory: true)
        let garage = try store.addPlace(name: "Garage"), shelf = try store.addPlace(name: "Shelf", parent: garage)
        let charger = try store.addItem(name: "Charger", place: shelf, notes: "USB"), drill = try store.addItem(name: "Drill", place: garage), tape = try store.addItem(name: "Tape")
        func check(_ what: String, _ expected: [String: [String]]) {
            let fresh = store.items.map { ItemSearch.Entry($0, homeName: store.hasSeveralHomes ? $0.home?.name ?? "" : "") }
            for (query, names) in expected {
                let found = ItemSearch.results(query: query, entries: store.searchIndex, archived: false).map(\.name)
                XCTAssertEqual(Set(found), Set(names), "\(what): \(query)")
                XCTAssertEqual(found, ItemSearch.results(query: query, entries: fresh, archived: false).map(\.name), "\(what): \(query)")
            }
        }
        check("to begin with", ["garage": ["Charger", "Drill"], "shelf": ["Charger"], "usb": ["Charger"]])
        try store.editPlace(garage, name: "Workshop", parent: nil)
        check("a place renamed", ["garage": [], "workshop": ["Charger", "Drill"]])
        try store.editItem(charger, name: "Lead", place: shelf, notes: "", aliases: "Cable", photo: nil)
        check("a thing renamed", ["charger": [], "usb": [], "cable": ["Lead"]])
        try store.lend(drill, to: "Sam", askBackOn: nil)
        check("lent", ["sam": ["Drill"]])
        try store.gotBack(drill)
        check("back", ["sam": []])
        try store.moveTogether([drill.id, tape.id], to: shelf)
        check("moved", ["shelf": ["Lead", "Drill", "Tape"]])
        try store.undoLastChange()
        check("and put back", ["shelf": ["Lead"]])
        try store.together { try store.addItem(name: "Glue", place: store.place(forPath: "Cellar › Crate")) }
        check("new places and a thing together", ["crate": ["Glue"], "cellar": ["Glue"]])
        let cabin = try store.addHome(name: "Cabin")
        try store.move(tape, to: store.addPlace(name: "Hook", home: cabin))
        check("a second home", ["cabin": ["Tape"], "hook": ["Tape"]])
        try store.deleteItem(tape)
        check("deleted", ["cabin": [], "tape": []])
    }

    func testSearchSpeedOverAThousandThings() throws {
        let store = try LocaliserStore(inMemory: true)
        let rooms = ["Kitchen", "Garage", "Attic", "Study", "Cellar"]
        let places = try rooms.map { try store.addPlace(name: $0) }
        let words = ["drill", "kettle", "lantern", "passport", "charger", "blanket", "tripod", "ladder", "teapot", "compass"]
        for number in 0..<1_000 {
            let item = NSEntityDescription.insertNewObject(forEntityName: "Belonging", into: store.context) as! Belonging
            item.id = UUID(); item.name = "\(words[number % words.count]) \(number)"; item.notes = ""; item.aliases = ""
            item.createdAt = .now; item.confirmedAt = .now; item.archived = false; item.place = places[number % places.count]; item.home = store.currentHome
        }
        try store.save()
        XCTAssertEqual(store.searchIndex.count, 1_000)
        XCTAssertEqual(ItemSearch.results(query: "lantern 502", entries: store.searchIndex, archived: false).first?.name, "lantern 502")
        measure {
            for query in ["lantern", "kettle 7", "garage ladder", "tripod 99", "pasport"] {
                _ = ItemSearch.results(query: query, entries: store.searchIndex, archived: false)
            }
        }
    }
}
