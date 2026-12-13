import XCTest
@testable import Localiser

final class VoiceParserTests: XCTestCase {
    private struct Practice: Decodable {
        struct Sentence: Decodable { var text: String; var name: String; var place: String? }
        var places: [String]
        var sentences: [Sentence]
    }

    private func practice() throws -> (Practice, [VoiceParser.Candidate]) {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "voice-practice", withExtension: "json"))
        let practice = try JSONDecoder().decode(Practice.self, from: Data(contentsOf: url))
        let places = practice.places.map { VoiceParser.Candidate(id: UUID(), path: $0.components(separatedBy: " › ")) }
        return (practice, places)
    }

    func testPracticeSentences() throws {
        let (practice, places) = try practice()
        XCTAssertEqual(practice.sentences.count, 50)
        let parser = VoiceParser()
        var right = 0
        var misses: [String] = []
        for sentence in practice.sentences {
            let result = parser.parse(sentence.text, places: places)
            let place = result?.placeID.flatMap { id in places.first { $0.id == id } }?.path.joined(separator: " › ")
            if result?.name.lowercased() == sentence.name.lowercased() && place == sentence.place { right += 1 }
            else { misses.append("\(sentence.text) → \(result?.name ?? "nil") / \(place ?? "nil")") }
            if sentence.place == nil { XCTAssertNil(place, "An unknown place is never filled in: \(sentence.text)") }
        }
        print("Voice practice: \(right) of \(practice.sentences.count) right.\n" + misses.joined(separator: "\n"))
        XCTAssertGreaterThanOrEqual(Double(right) / Double(practice.sentences.count), 0.9, misses.joined(separator: "\n"))
    }

    func testUnknownPlaceSuggestsANewOneInsideWhatMatched() throws {
        let (_, places) = try practice()
        let shelf = try XCTUnwrap(places.first { $0.path == ["Garage", "Shelf"] })
        let result = try XCTUnwrap(VoiceParser().parse("I put the old phone chargers in the red box on the garage shelf", places: places))
        XCTAssertNil(result.placeID)
        XCTAssertEqual(result.newPath, ["Red box"])
        XCTAssertEqual(result.newPathParent, shelf.id)
        XCTAssertEqual(result.unmatchedPlace, "red box on garage shelf")
    }

    // MARK: Moves, full paths and things already written down (Dec 2026)

    private func candidates(_ paths: [String]) -> [VoiceParser.Candidate] {
        paths.map { VoiceParser.Candidate(id: UUID(), path: $0.components(separatedBy: " › ")) }
    }
    private func id(_ path: String, in places: [VoiceParser.Candidate]) throws -> UUID {
        try XCTUnwrap(places.first { $0.path.joined(separator: " › ") == path }?.id, path)
    }

    func testMovePhrasings() throws {
        let places = candidates(["Basement", "Safe", "Hall", "Hall › Drawer"])
        let parser = VoiceParser()
        let cases: [(String, String, String)] = [
            ("I moved the drill to the basement", "Drill", "Basement"),
            ("I've moved the drill to the basement", "Drill", "Basement"),
            ("the passport is now in the safe", "Passport", "Safe"),
            ("the drill is back in the safe", "Drill", "Safe"),
            ("my passport's back in the safe", "Passport", "Safe"),
            ("I put the spare keys in the hall drawer", "Spare keys", "Hall › Drawer"),
        ]
        for (sentence, name, place) in cases {
            let result = try XCTUnwrap(parser.parse(sentence, places: places), sentence)
            XCTAssertEqual(result.name, name, sentence)
            XCTAssertEqual(result.placeID, try id(place, in: places), sentence)
        }
        // "to" only splits after a word like "moved", so a name with "to" in it stays whole.
        let tickets = try XCTUnwrap(parser.parse("the tickets to Rome are in the hall drawer", places: places))
        XCTAssertEqual(tickets.name, "Tickets to Rome")
        XCTAssertEqual(tickets.placeID, try id("Hall › Drawer", in: places))
        // "back" ends a name only before the place: "the back wall" is still a place.
        let wall = candidates(["Garage", "Garage › Back wall"])
        let charger = try XCTUnwrap(parser.parse("the charger is on the back wall of the garage", places: wall))
        XCTAssertEqual(charger.placeID, try id("Garage › Back wall", in: wall))
    }

    /// Every level that's missing is offered, under the deepest one that exists, outermost first.
    func testAFullNestedPathFromSpeech() throws {
        let sentence = "the spare charger is in the blue tin on the back wall of the garage"
        let parser = VoiceParser()

        let none = try XCTUnwrap(parser.parse(sentence, places: []))
        XCTAssertNil(none.placeID)
        XCTAssertEqual(none.newPath, ["Garage", "Back wall", "Blue tin"])
        XCTAssertNil(none.newPathParent)

        let garageOnly = candidates(["Garage"])
        let partial = try XCTUnwrap(parser.parse(sentence, places: garageOnly))
        XCTAssertEqual(partial.newPath, ["Back wall", "Blue tin"])
        XCTAssertEqual(partial.newPathParent, try id("Garage", in: garageOnly))

        let wall = candidates(["Garage", "Garage › Back wall"])
        let deeper = try XCTUnwrap(parser.parse(sentence, places: wall))
        XCTAssertEqual(deeper.newPath, ["Blue tin"])
        XCTAssertEqual(deeper.newPathParent, try id("Garage › Back wall", in: wall))

        let all = candidates(["Garage", "Garage › Back wall", "Garage › Back wall › Blue tin"])
        let existing = try XCTUnwrap(parser.parse(sentence, places: all))
        XCTAssertEqual(existing.placeID, try id("Garage › Back wall › Blue tin", in: all))
        XCTAssertEqual(existing.newPath, [])
    }

    /// The same place said the short way round, "on the garage back wall", at every stage of what exists already.
    func testARoomSaidFirstIsItsOwnLevel() throws {
        let sentence = "the spare charger is in the blue tin on the garage back wall"
        let parser = VoiceParser()
        let none = try XCTUnwrap(parser.parse(sentence, places: []))
        XCTAssertEqual(none.newPath, ["Garage", "Back wall", "Blue tin"])
        let garageOnly = candidates(["Garage", "Kitchen", "Kitchen › Back wall"])
        let partial = try XCTUnwrap(parser.parse(sentence, places: garageOnly))
        XCTAssertEqual(partial.newPath, ["Back wall", "Blue tin"])
        XCTAssertEqual(partial.newPathParent, try id("Garage", in: garageOnly), "Not the kitchen's back wall")
        let wall = candidates(["Garage", "Garage › Back wall"])
        let deeper = try XCTUnwrap(parser.parse(sentence, places: wall))
        XCTAssertEqual(deeper.newPath, ["Blue tin"])
        XCTAssertEqual(deeper.newPathParent, try id("Garage › Back wall", in: wall))
        // A room of the person's own works the same way, and a hall closet stays one place.
        let studio = candidates(["Studio"])
        let easel = try XCTUnwrap(parser.parse("the brushes are in the studio cabinet", places: studio))
        XCTAssertEqual(easel.newPath, ["Cabinet"]); XCTAssertEqual(easel.newPathParent, try id("Studio", in: studio))
        XCTAssertEqual(try XCTUnwrap(parser.parse("the coats are in the hall closet", places: [])).newPath, ["Hall closet"])
    }

    /// Two places with the same name: the person chooses. Nothing is guessed and no duplicate is offered first.
    func testTheSameNameInTwoRoomsAsksWhich() throws {
        let places = candidates(["Kitchen", "Kitchen › Drawer", "Bedroom", "Bedroom › Drawer"])
        let parser = VoiceParser()
        let vague = try XCTUnwrap(parser.parse("the batteries are in the drawer", places: places))
        XCTAssertNil(vague.placeID)
        XCTAssertEqual(Set(vague.placeChoices), Set([try id("Kitchen › Drawer", in: places), try id("Bedroom › Drawer", in: places)]))
        XCTAssertEqual(vague.newPath, [])
        // A longer path to one of them isn't a reason to pick the other.
        let longer = candidates(["Kitchen", "Kitchen › Drawer", "Main bedroom", "Main bedroom › Drawer"])
        XCTAssertEqual(try XCTUnwrap(parser.parse("the batteries are in the drawer", places: longer)).placeChoices.count, 2)
        let clear = try XCTUnwrap(parser.parse("the batteries are in the kitchen drawer", places: places))
        XCTAssertEqual(clear.placeID, try id("Kitchen › Drawer", in: places))
        XCTAssertEqual(clear.placeChoices, [])
        // A new tin inside one of the two drawers: which drawer is asked, and the tin is made inside the one chosen.
        let tin = try XCTUnwrap(parser.parse("the batteries are in the red tin in the drawer", places: places))
        XCTAssertEqual(tin.newPath, ["Red tin"])
        XCTAssertNil(tin.newPathParent)
        XCTAssertEqual(tin.placeChoices.count, 2)
    }

    func testTheSameThingByNameOtherNameOrPlural() {
        let parser = VoiceParser()
        XCTAssertTrue(parser.sameThing("spare charger", name: "Spare charger", aliases: ""))
        XCTAssertTrue(parser.sameThing("Spare chargers", name: "spare charger", aliases: ""))
        XCTAssertTrue(parser.sameThing("the spare charger", name: "Spare charger", aliases: ""))
        XCTAssertTrue(parser.sameThing("ID", name: "Passport", aliases: "Travel ID\nID"))
        XCTAssertFalse(parser.sameThing("drill", name: "Cordless drill", aliases: ""), "Part of a name isn't the same thing")
        XCTAssertFalse(parser.sameThing("charger", name: "Spare charger", aliases: ""))
    }

    // MARK: Filing what was said

    @MainActor func testWritingDownMakesTheWholePathOnlyWhenSaved() throws {
        let store = try LocaliserStore(inMemory: true)
        let garage = try store.addPlace(name: "Garage")
        let before = store.places.count
        let result = try XCTUnwrap(VoiceParser().parse("the spare charger is in the blue tin on the back wall of the garage", places: VoiceFiling.candidates(in: store)))
        let target = VoiceFiling.target(for: result)
        XCTAssertEqual(target, .new(parent: garage.id, levels: ["Back wall", "Blue tin"]))
        XCTAssertEqual(VoiceFiling.path(of: target, in: store), "Garage › Back wall › Blue tin")
        XCTAssertEqual(store.places.count, before, "Nothing is made until it's saved, so Cancel leaves no places behind")
        let item = try VoiceFiling.writeDown(result.name, at: target, in: store)
        XCTAssertEqual(item.place?.path, "Garage › Back wall › Blue tin")
        XCTAssertEqual(store.places.count, before + 2)
        // Saying it again reuses the places it made rather than making them twice.
        let again = try VoiceFiling.writeDown("Torch", at: target, in: store)
        XCTAssertEqual(again.place?.id, item.place?.id)
        XCTAssertEqual(store.places.count, before + 2)
    }

    /// If the thing can't be saved, neither are the places it was going to.
    @MainActor func testAFailedSaveLeavesNoPlacesBehind() throws {
        let store = try LocaliserStore(inMemory: true)
        let before = store.places.count
        XCTAssertThrowsError(try VoiceFiling.writeDown(String(repeating: "x", count: TextLimit.name + 1), at: .new(parent: nil, levels: ["Garage", "Back wall"]), in: store))
        XCTAssertEqual(store.places.count, before)
        XCTAssertFalse(store.context.hasChanges)
    }

    @MainActor func testMovingAThingKeepsWhatItKnows() throws {
        let store = try LocaliserStore(inMemory: true)
        let kitchen = try store.addPlace(name: "Kitchen")
        let garage = try store.addPlace(name: "Garage")
        let charger = try store.addItem(name: "Spare charger", place: kitchen, notes: "USB-C", aliases: "Phone charger", photo: Data([1, 2, 3]), isPrivate: true)
        XCTAssertEqual(VoiceFiling.existing(named: "spare chargers", in: store).map(\.id), [charger.id])
        XCTAssertEqual(VoiceFiling.existing(named: "phone charger", in: store).map(\.id), [charger.id], "Another name counts")
        try VoiceFiling.move(charger, to: .existing(garage.id), itsBack: false, in: store)
        XCTAssertEqual(charger.place?.id, garage.id)
        XCTAssertEqual(charger.notes, "USB-C"); XCTAssertEqual(charger.aliases, "Phone charger")
        XCTAssertEqual(charger.photo, Data([1, 2, 3])); XCTAssertTrue(charger.isPrivate)
        XCTAssertEqual(store.items.count, 1, "A move is never a second thing")
        XCTAssertEqual(charger.movements.sorted { $0.date < $1.date }.last?.toPath, "Garage")
    }

    @MainActor func testMovingRespectsLentMissingAndArchived() throws {
        let store = try LocaliserStore(inMemory: true)
        let safe = try store.addPlace(name: "Safe")
        let shed = try store.addPlace(name: "Shed")
        let drill = try store.addItem(name: "Drill", place: shed)
        try store.lend(drill, to: "Sam", askBackOn: nil)
        try VoiceFiling.move(drill, to: .existing(safe.id), itsBack: false, in: store)
        XCTAssertTrue(drill.isLent, "Changing where it lives doesn't say it's back")
        XCTAssertEqual(drill.place?.id, safe.id)
        try VoiceFiling.move(drill, to: .existing(safe.id), itsBack: true, in: store)
        XCTAssertFalse(drill.isLent, "\"It's back\" ends the loan")

        let keys = try store.addItem(name: "Keys", place: shed)
        try store.markMissing(keys)
        try VoiceFiling.move(keys, to: .existing(safe.id), itsBack: false, in: store)
        XCTAssertFalse(keys.isMissing, "Saying where it is finds it")
        XCTAssertEqual(keys.place?.id, safe.id)

        let tent = try store.addItem(name: "Tent", place: shed)
        try store.setArchived(tent, true)
        XCTAssertTrue(VoiceFiling.moveAddsAThing(tent), "An archived thing comes back as one more on the free plan")
        XCTAssertFalse(VoiceFiling.moveAddsAThing(keys), "Moving never needs room on the free plan")
        try VoiceFiling.move(tent, to: .existing(safe.id), itsBack: false, in: store)
        XCTAssertFalse(tent.archived)
    }

    @MainActor func testMovingIntoThisHomeFromAnother() throws {
        let store = try LocaliserStore(inMemory: true)
        let first = try XCTUnwrap(store.currentHome)
        let attic = try store.addPlace(name: "Attic")
        let lamp = try store.addItem(name: "Lamp", place: attic)
        let cabin = try store.addHome(name: "Cabin")
        XCTAssertEqual(store.currentHome, cabin)
        let porch = try store.addPlace(name: "Porch")
        XCTAssertEqual(VoiceFiling.existing(named: "lamp", in: store).map(\.id), [lamp.id], "Things in every home are recognised")
        try VoiceFiling.move(lamp, to: .existing(porch.id), itsBack: false, in: store)
        XCTAssertEqual(lamp.home, cabin)
        XCTAssertEqual(lamp.place?.id, porch.id)
        XCTAssertNotEqual(lamp.home, first)
    }

    func testNoSplitGivesNothing() {
        XCTAssertNil(VoiceParser().parse("passport", places: []))
        XCTAssertNil(VoiceParser().parse("", places: []))
    }

    func testEnglishOnlyForNow() {
        XCTAssertTrue(VoiceCapture.isAvailable(for: Locale(identifier: "en_US")))
        // Cancel while the phone is still getting ready (the microphone question, a speech download) means the start that was
        // waiting never turns the microphone on afterwards (M64 audit).
        var attempts = VoiceCapture.Attempts()
        let first = attempts.begin()
        XCTAssertTrue(attempts.isCurrent(first))
        attempts.cancel()
        XCTAssertFalse(attempts.isCurrent(first), "A start cancelled while it waited doesn't carry on")
        let second = attempts.begin()
        XCTAssertTrue(attempts.isCurrent(second))
        XCTAssertFalse(attempts.isCurrent(first))
        XCTAssertTrue(VoiceCapture.isAvailable(for: Locale(identifier: "en_GB")))
        XCTAssertFalse(VoiceCapture.isAvailable(for: Locale(identifier: "fr_FR")))
        XCTAssertFalse(VoiceCapture.isAvailable(for: Locale(identifier: "es_ES")))
    }

    func testSayLink() {
        XCTAssertEqual(AppLink(url: URL(string: "hereabouts://say")!), .say)
        XCTAssertEqual(AppLink.say.url.absoluteString, "hereabouts://say")
    }

    /// A sentence typed as a new thing's name gets the same reading, only as something to pick.
    @MainActor func testATypedSentenceIsReadLikeASpokenOne() throws {
        let store = try LocaliserStore(inMemory: true)
        let shelf = try store.place(forPath: "Garage › Shelf")
        for path in ["Office › Drawer", "Bedroom › Drawer"] { try store.place(forPath: path) }
        func read(_ sentence: String) -> [String] { VoiceFiling.readings(of: sentence, in: store).map { "\($0.name): \(VoiceFiling.path(of: $0.target, in: store) ?? "-")" } }
        XCTAssertEqual(read("the drill is on the garage shelf"), ["Drill: Garage › Shelf"])
        XCTAssertEqual(VoiceFiling.readings(of: "the drill is on the garage shelf", in: store).first?.target, .existing(shelf.id))
        XCTAssertEqual(read("passport in the bedroom drawer"), ["Passport: Bedroom › Drawer"])
        XCTAssertEqual(Set(read("passport in the drawer")), ["Passport: Bedroom › Drawer", "Passport: Office › Drawer"], "Either could be meant, so both are offered")
        XCTAssertEqual(read("tape in the blue tin in the garage"), ["Tape: Garage › Blue tin"])
        XCTAssertEqual(VoiceFiling.readings(of: "tape in the blue tin in the garage", in: store).first?.target, .new(parent: shelf.parent?.id, levels: ["Blue tin"]), "Made only when it's saved")
        XCTAssertEqual(store.places.count, 6)
        for name in ["Drill", "Spare charger", "Salt and pepper shakers", "in the garage", ""] { XCTAssertEqual(read(name), [], name) }
        try store.addHome(name: "Cabin")
        XCTAssertEqual(read("the drill is on the garage shelf"), ["Drill: Garage › Shelf"], "The cabin has no garage yet, so it would be a new one")
        XCTAssertNotEqual(VoiceFiling.readings(of: "the drill is on the garage shelf", in: store).first?.target, .existing(shelf.id), "Never a place in another home")
    }
}
