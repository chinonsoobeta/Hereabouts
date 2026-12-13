import AppIntents
import Foundation

/// Siri, Shortcuts and Spotlight actions all reach the notebook through these.
/// They run inside the app's process and use the same store the screens use.
@MainActor enum IntentLibrary {
    static var store: LocaliserStore?
    static func open() throws -> LocaliserStore {
        if let store { return store }
        let opened = try LocaliserStore()
        store = opened
        return opened
    }
}

enum HereaboutsIntentError: Error, CustomLocalizedStringResourceConvertible {
    case notFound, freeLimit, emptyName
    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .notFound: "That thing isn't in your notebook anymore."
        case .freeLimit: "You can save \(CreationKind.item.freeLimit) things for free. Open Hereabouts to get Unlimited, or archive a thing first."
        case .emptyName: "Give your thing a name."
        }
    }
}

// MARK: Entities

struct ThingEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Thing" }
    static var defaultQuery: ThingQuery { ThingQuery() }
    var id: UUID
    var name: String
    var path: String
    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: path.isEmpty ? "No place yet" : "\(path)")
    }
}

extension ThingEntity {
    /// A private thing can still be asked for by name, but its place isn't shown.
    @MainActor init(_ item: Belonging) { self.init(id: item.id, name: item.name, path: item.isPrivate ? String(localized: "Private") : item.place?.path ?? "") }
}

struct ThingQuery: EntityStringQuery {
    @MainActor func entities(for identifiers: [UUID]) async throws -> [ThingEntity] {
        let store = try IntentLibrary.open()
        return store.items.filter { identifiers.contains($0.id) && !$0.isDeleted }.map(ThingEntity.init)
    }
    @MainActor func entities(matching string: String) async throws -> [ThingEntity] {
        Self.matches(string, in: try IntentLibrary.open()).map(ThingEntity.init)
    }
    /// A private thing is only found by its whole name or another name, so "pass" or its place doesn't give it away.
    @MainActor static func matches(_ string: String, in store: LocaliserStore) -> [Belonging] {
        ItemSearch.results(query: string, entries: store.searchIndex, archived: false)
            .filter { !$0.isPrivate || isWholeName(string, of: $0) }
            .prefix(12).map { $0 }
    }
    /// Word for word, with only "my", "the" or "our" allowed in front of what was asked. The voice sheet reads past small words
    /// and plurals, which here would let "Vitamin" bring up "Vitamin A".
    @MainActor private static func isWholeName(_ asked: String, of item: Belonging) -> Bool {
        let asked = wordsAndSymbols(asked)
        let names = ([item.name] + item.aliases.components(separatedBy: .newlines)).map(wordsAndSymbols).filter { !$0.isEmpty }
        return names.contains(asked) || ["my", "the", "our"].contains(asked.first) && names.contains(Array(asked.dropFirst()))
    }
    /// A name's words, and the symbols search reads past, because "Blood type A" isn't all of "Blood type A+", nor "C" of "C++".
    /// A dash only counts on the end of something, as in "A-": between words or letters, as in "USB-C", it isn't said.
    private static func wordsAndSymbols(_ name: String) -> [String] {
        let name = Array(name.trimmingCharacters(in: .whitespacesAndNewlines))
        var found: [String] = [], words = ""
        for (at, character) in name.enumerated() {
            let sides = [at == 0 ? " " : name[at - 1], at == name.count - 1 ? " " : name[at + 1]]
            // Typed or pasted, a hyphen comes in many shapes.
            let dash = character == "−" || character.unicodeScalars.first?.properties.generalCategory == .dashPunctuation
            let silent = at > 0 && at + 1 < name.count && (sides.allSatisfy(\.isWhitespace) || sides.allSatisfy { $0.isLetter || $0.isNumber })
            guard "+*#&@%$=<>^~|".contains(character) || dash && !silent else { words.append(character); continue }
            found += ItemSearch.split(words).words + [dash ? "-" : String(character)]
            words = ""
        }
        return found + ItemSearch.split(words).words
    }
    @MainActor func suggestedEntities() async throws -> [ThingEntity] {
        try Self.shareable(in: IntentLibrary.open()).map(ThingEntity.init)
    }
    /// The names handed to Siri and the Shortcuts picker: most recently confirmed first, never private, archived or deleted.
    @MainActor static func shareable(in store: LocaliserStore, limit: Int = ShortcutParameters.cap) -> [Belonging] {
        Array(store.items.filter { !$0.archived && !$0.isDeleted && !$0.isPrivate }.sorted { $0.lastConfirmed > $1.lastConfirmed }.prefix(limit))
    }
}

/// Siri only knows the thing names it was last told. This tells it again after the notebook changes.
@MainActor final class ShortcutParameters {
    /// Xcode's App Intents notes say the system serves about 1,000 expanded phrases per language and truncates beyond that.
    /// Eight phrases take a thing, so 100 names use 800 of them and leave room for the rest.
    static let cap = 100
    /// The app's own debouncer. A test makes its own, so the test host's saves don't add to its count.
    static let shared = ShortcutParameters()
    static func schedule() { shared.schedule() }

    /// A restore or an import saves many times in a row; the system hears about it once, a moment after the last save.
    let delay: Duration
    let update: @MainActor () -> Void
    private var pending: Task<Void, Never>?
    init(delay: Duration = .seconds(2), update: @escaping @MainActor () -> Void = { HereaboutsShortcuts.updateAppShortcutParameters() }) {
        self.delay = delay; self.update = update
    }
    func schedule() {
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            update()
        }
    }
}

struct PlaceEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Place" }
    static var defaultQuery: PlaceQuery { PlaceQuery() }
    var id: UUID
    var path: String
    /// With several homes, the home leads: "Mum's house › Hall › Drawer".
    var title: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(title)") }
    @MainActor init(_ place: Place, severalHomes: Bool) {
        id = place.id; path = place.path
        title = severalHomes ? place.home.map { "\($0.name) › \(place.path)" } ?? place.path : place.path
    }
}

struct PlaceQuery: EntityStringQuery {
    @MainActor func entities(for identifiers: [UUID]) async throws -> [PlaceEntity] {
        let store = try IntentLibrary.open()
        return store.places.filter { identifiers.contains($0.id) }.map { PlaceEntity($0, severalHomes: store.hasSeveralHomes) }
    }
    @MainActor func entities(matching string: String) async throws -> [PlaceEntity] {
        let needle = string.trimmingCharacters(in: .whitespacesAndNewlines)
        let store = try IntentLibrary.open()
        return store.places
            .filter { needle.isEmpty || $0.path.localizedStandardContains(needle) }
            .sorted { $0.path.count < $1.path.count }
            .prefix(12).map { PlaceEntity($0, severalHomes: store.hasSeveralHomes) }
    }
    @MainActor func suggestedEntities() async throws -> [PlaceEntity] {
        let store = try IntentLibrary.open()
        return store.places.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }.prefix(20).map { PlaceEntity($0, severalHomes: store.hasSeveralHomes) }
    }
}

// MARK: Intents

struct FindThingIntent: AppIntent {
    static var title: LocalizedStringResource { "Where is it?" }
    static var description: IntentDescription { IntentDescription("Find where you keep a thing in your notebook.") }
    @Parameter(title: "Thing", requestValueDialog: "Which thing?") var thing: ThingEntity

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = try IntentLibrary.open()
        guard let item = store.items.first(where: { $0.id == thing.id && !$0.isDeleted }) else { throw HereaboutsIntentError.notFound }
        // Read aloud, the path is a sentence; on screen it is the written path, as in the app (Dec 2026).
        let spoken = Self.answer(for: item, severalHomes: store.hasSeveralHomes, spoken: true)
        let written = Self.answer(for: item, severalHomes: store.hasSeveralHomes)
        return .result(dialog: IntentDialog(full: LocalizedStringResource(stringLiteral: spoken), supporting: LocalizedStringResource(stringLiteral: written)))
    }

    /// What Siri says. `spoken` reads the path innermost first ("Blue tin, in Back wall, in Garage") for a voice-only
    /// answer; otherwise it is written as the app writes it ("Garage › Back wall › Blue tin").
    @MainActor static func answer(for item: Belonging, severalHomes: Bool = false, spoken: Bool = false) -> String {
        if item.isPrivate { return String(localized: "That one's private. Open Hereabouts to see it.") }
        // With several homes, the home leads, as in PlaceEntity; aloud it comes last.
        let path = item.place.map { place in
            let home = severalHomes ? place.home?.name : nil
            return spoken ? spokenPath(place, home: home) : home.map { "\($0) › \(place.path)" } ?? place.path
        }
        if item.archived { return path.map { String(localized: "\(item.name) is archived. It was last in \($0).") } ?? String(localized: "\(item.name) is archived.") }
        if item.isMissing { return path.map { String(localized: "\(item.name) is marked missing. It was last in \($0).") } ?? String(localized: "\(item.name) is marked missing.") }
        // Lent: who has it and since when, not the shelf it usually lives on (owner's wording, 13 Nov).
        if item.isLent { return item.lentAt.map { String(localized: "You lent your \(item.name) to \(item.lentTo) on \($0.formatted(.dateTime.day().month(.wide))) and haven't received it back yet.") } ?? String(localized: "You lent your \(item.name) to \(item.lentTo) and haven't received it back yet.") }
        if let trip = item.packedTrips.first { return path.map { String(localized: "\(item.name) is packed for \(trip.name). You keep it in \($0).") } ?? String(localized: "\(item.name) is packed for \(trip.name).") }
        guard let path else { return String(localized: "You've saved \(item.name), but haven't added a place yet.") }
        // "You keep your keys in…" reads right for one thing or several, where "is" would not.
        return spoken ? String(localized: "You keep your \(spokenName(item.name)) in \(path).") : String(localized: "\(item.name) is in \(path).")
    }

    /// Each place inside the next, innermost first, the only relationship the notebook knows: "Blue tin, in Back wall,
    /// in Garage". Never "on" or "of", which would be a guess.
    @MainActor static func spokenPath(_ place: Place, home: String?) -> String {
        var levels: [String] = []
        var current: Place? = place
        while let node = current { levels.append(node.name); current = node.parent }
        if let home { levels.append(home) }
        return levels.dropFirst().reduce(levels[0]) { String(localized: "\($0), in \($1)") }
    }

    /// "spare keys" are, "passport" is: the last word ends as an English plural does. Only for the phrase the introduction
    /// shows; the other languages show one that reads right either way.
    static func soundsPlural(_ name: String) -> Bool {
        guard let last = name.split(separator: " ").last?.lowercased() else { return false }
        return VoiceLanguage.english.singular(last) != last
    }

    /// "spare keys" from "Spare keys", as it would be said; "IKEA box" keeps its capitals.
    static func spokenName(_ name: String) -> String {
        guard let first = name.first, name.dropFirst().first?.isLowercase ?? true else { return name }
        return first.lowercased() + name.dropFirst()
    }
}

struct AddThingIntent: AppIntent {
    static var title: LocalizedStringResource { "Write a thing down" }
    static var description: IntentDescription { IntentDescription("Add a thing and its place to your notebook.") }
    @Parameter(title: "Thing", requestValueDialog: "What are you writing down?") var name: String
    @Parameter(title: "Place", requestValueDialog: "Where do you keep it?") var place: PlaceEntity?

    static var parameterSummary: some ParameterSummary { Summary("Write \(\.$name) down in \(\.$place)") }

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = try IntentLibrary.open()
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw HereaboutsIntentError.emptyName }
        let pro = ProAccess()
        await pro.refresh()
        guard pro.allows(.item, count: store.activeItemCount) else { throw HereaboutsIntentError.freeLimit }
        let chosen = place.flatMap { entity in store.places.first { $0.id == entity.id } }
        let item = try store.addItem(name: name, place: chosen)
        return .result(dialog: IntentDialog(stringLiteral: chosen.map { String(localized: "Written down: \(item.name), in \($0.path).") } ?? String(localized: "Written down: \(item.name). Add a place in Hereabouts when you know it.")))
    }
}

struct FoundThingIntent: AppIntent {
    static var title: LocalizedStringResource { "I found it" }
    static var description: IntentDescription { IntentDescription("Save where you found a thing. Leave the place blank if you found it where you keep it.") }
    @Parameter(title: "Thing", requestValueDialog: "What did you find?") var thing: ThingEntity
    @Parameter(title: "Place", requestValueDialog: "Where was it?") var place: PlaceEntity?

    static var parameterSummary: some ParameterSummary { Summary("Found \(\.$thing) in \(\.$place)") }

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = try IntentLibrary.open()
        guard let item = store.items.first(where: { $0.id == thing.id && !$0.isDeleted }) else { throw HereaboutsIntentError.notFound }
        let chosen = place.flatMap { entity in store.places.first { $0.id == entity.id } } ?? item.place
        try store.found(item, at: chosen)
        return .result(dialog: IntentDialog(stringLiteral: item.isPrivate ? String(localized: "Noted.") : Movement.foundSentence(chosen)))
    }
}

struct HereaboutsShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: FindThingIntent(), phrases: [
            "Ask \(.applicationName) where something is",
            "Where is \(\.$thing) in \(.applicationName)",
            "Where's \(\.$thing) in \(.applicationName)",
            "Where is my \(\.$thing) in \(.applicationName)",
            "Where are my \(\.$thing) in \(.applicationName)",
            "Where's my \(\.$thing) in \(.applicationName)",
            "Find \(\.$thing) in \(.applicationName)",
            "Find my \(\.$thing) in \(.applicationName)",
        ], shortTitle: "Where is it?", systemImageName: "magnifyingglass")
        AppShortcut(intent: AddThingIntent(), phrases: [
            "Write something down in \(.applicationName)",
            "Add a thing to \(.applicationName)",
        ], shortTitle: "Write it down", systemImageName: "square.and.pencil")
        AppShortcut(intent: PutAwayIntent(), phrases: [
            "Put something away in \(.applicationName)",
            "\(.applicationName) put away",
        ], shortTitle: "Put away", systemImageName: "tray.and.arrow.down")
        AppShortcut(intent: FoundThingIntent(), phrases: [
            "Tell \(.applicationName) I found something",
            "I found \(\.$thing) in \(.applicationName)",
        ], shortTitle: "I found it", systemImageName: "sparkle.magnifyingglass")
    }
}
