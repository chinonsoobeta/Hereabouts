import SwiftUI

/// A change that can be taken back for a little while. Each has its own id, so two alike get their full time.
struct Undoable: Equatable {
    enum Kind: Equatable { case deleted(String), moved(Int, to: String?) }
    let id = UUID()
    let kind: Kind
}

/// Things to move, and where to. Nil is no place.
struct PendingMove: Equatable {
    var ids: [UUID]
    var placeID: UUID?
    /// A typed place that isn't there yet, such as "Garage › Red box". It's made with the move, and Undo takes both back.
    var newPath: String?
}

/// Moving several things at once: one save, one Undo, and the same history each would get on its own.
@MainActor extension LocaliserStore {
    enum MoveBlock: Equatable { case gone, here, otherHome, packed(String) }

    /// Why a thing can't move to a place with others, or nil when it can. A packed thing stays with its trip, which needs to
    /// know where it goes back; on its own it can still be moved, as its page allows. A missing thing is found there, even
    /// where it was last. With `new`, where it's going is still to be made inside `place`, so nothing is there yet.
    func moveBlock(_ item: Belonging?, to place: Place?, new: Bool = false, alone: Bool = false) -> MoveBlock? {
        guard let item, !item.isDeleted, !item.archived else { return .gone }
        if let home = item.home, let target = place?.home, home != target { return .otherHome }
        if !new, item.place == place, !item.isMissing { return .here }
        if !alone, let trip = item.packedTrips.first { return .packed(trip.name) }
        return nil
    }

    /// What dropping things on a place asks for: all of them, so any that can't go there is said, not left behind quietly. Nil
    /// when they're all there already.
    func move(dropping ids: [UUID], on place: Place) -> PendingMove? {
        var seen: Set<UUID> = []
        let ids = ids.filter { seen.insert($0).inserted }
        guard ids.contains(where: { id in moveBlock(items.first { $0.id == id }, to: place) != .here }) else { return nil }
        return PendingMove(ids: ids, placeID: place.id)
    }

    /// Does what was asked, once anything missing has been asked about.
    func perform(_ move: PendingMove) throws {
        if let path = move.newPath {
            let (found, new) = try levels(ofPath: path, home: items.first { $0.id == move.ids.first }?.home)
            return try moveTogether(move.ids, to: found, adding: new)
        }
        let place = move.placeID.flatMap { id in places.first { $0.id == id } }
        if move.placeID != nil, place == nil { throw LocaliserError.selectionChanged }
        try moveTogether(move.ids, to: place)
    }

    /// All of them move, or none do; any already there are left as they are. Moving a missing thing says it was found. A lent
    /// thing stays lent: only where it's kept changes, and that isn't seeing it. `levels` are places to make inside `place`
    /// first, in the same change.
    func moveTogether(_ ids: [UUID], to place: Place?, adding levels: [String] = []) throws {
        let picked = ids.map { id in items.first { $0.id == id } }, home = picked.first??.home
        var things: [Belonging] = []
        for item in picked {
            switch moveBlock(item, to: place, new: !levels.isEmpty, alone: ids.count == 1) {
            case nil: if let item { things.append(item) }
            case .here: break
            case .packed(let trip): throw LocaliserError.packedMeanwhile(item?.name ?? "", trip)
            case .otherHome: throw LocaliserError.wrongHome
            case .gone: throw LocaliserError.selectionChanged
            }
        }
        guard !ids.isEmpty, Set(ids).count == ids.count else { throw LocaliserError.selectionChanged }
        // A new room has no home of its own to compare with yet: it goes in theirs, so they all have to share one.
        guard levels.isEmpty || things.allSatisfy({ $0.home == home }) else { throw LocaliserError.wrongHome }
        guard !things.isEmpty else { throw LocaliserError.alreadyThere }
        try undoably(.moved(things.count, to: levels.last ?? place?.name)) {
            let place = insertPlaces(levels, in: place, home: home)
            for item in things {
                let seen = item.lastConfirmed
                if item.isMissing { recordFind(item, at: place); continue }
                recordMove(item, to: place)
                if item.isLent { item.confirmedAt = seen }
            }
        }
    }
}

/// Keeps a list until what it was made from changes, so ticking one thing doesn't sort thousands of them again.
@MainActor final class Kept<Key: Equatable, Value> {
    private var made: (key: Key, value: Value)?
    func callAsFunction(_ key: Key, _ make: () -> Value) -> Value {
        if let made, made.key == key { return made.value }
        let value = make()
        made = (key, value)
        return value
    }
}

extension View {
    /// Moves what's asked for as soon as it's set. Anything missing is asked about first, because moving it marks it as found.
    func movesThings(_ move: Binding<PendingMove?>, done: @escaping () -> Void = {}) -> some View { modifier(MovesThings(move: move, done: done)) }
}

private struct MovesThings: ViewModifier {
    @Environment(LocaliserStore.self) private var store
    @Binding var move: PendingMove?
    let done: () -> Void
    @State private var error: String?

    private var missing: [Belonging] { move.map { move in store.items.filter { move.ids.contains($0.id) && $0.isMissing } } ?? [] }

    func body(content: Content) -> some View {
        content
            .onChange(of: move) { _, asked in if let asked, missing.isEmpty { perform(asked) } }
            .confirmationDialog(title, isPresented: Binding(get: { !missing.isEmpty }, set: { if !$0 { move = nil } }), titleVisibility: .visible) {
                if let move {
                    let found = move.ids.filter { id in !missing.contains { $0.id == id } }
                    Button(move.ids.count == 1 ? String(localized: "Yes, I found it") : String(localized: "Yes, move all \(move.ids.count)")) { perform(move) }
                    if !found.isEmpty { Button(String(localized: "Leave out what's missing")) { perform(PendingMove(ids: found, placeID: move.placeID, newPath: move.newPath)) } }
                }
            } message: { Text(message) }
            .alert("Couldn't update", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("OK") { error = nil } } message: { Text(error ?? "") }
    }

    private var title: String {
        missing.count == 1 ? String(localized: "Did you find \u{201C}\(missing[0].name)\u{201D}?") : String(localized: "Did you find these \(missing.count) things?")
    }

    private var message: String {
        let marked = missing.count == 1 ? String(localized: "It's marked missing. Moving it also marks it as found.")
            : String(localized: "They're marked missing. Moving them also marks them as found.")
        return missing.count == 1 ? marked : marked + "\n\n" + missing.map(\.name).joined(separator: "\n")
    }

    /// Given the whole move, not read from `move`: closing the question clears that.
    private func perform(_ asked: PendingMove) {
        move = nil
        do { try store.perform(asked); done() } catch { self.error = error.plainMessage() }
    }
}

/// A thing in a list where several can be picked. One that can't go says why, and isn't a button unless it's picked already,
/// so it can still be left out.
struct PickRow: View {
    let item: Belonging
    var query = ""
    var showsHome = false
    let picked: Bool
    var note: String?
    let toggle: () -> Void

    var body: some View {
        if note == nil || picked {
            Button(action: toggle) { row(picked ? "checkmark.circle.fill" : "circle", picked ? Theme.purpleInk : Theme.pencil).contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .accessibilityAddTraits(picked ? .isSelected : [])
                .accessibilityIdentifier("pick.thing")
        } else {
            row("circle.slash", Theme.pencil).accessibilityElement(children: .combine)
        }
    }

    private func row(_ symbol: String, _ color: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.title3).foregroundStyle(color).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                ItemRow(item: item, query: query, showsHome: showsHome)
                if let note { Text(note).font(.wbCaption).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true) }
            }
        }
    }
}

/// How many are picked, a way to start over, and the button that moves them.
struct PickBar: View {
    let picked: Int
    /// Picked, but archived, deleted or packed since, so it won't go with the rest.
    var leftOut = 0
    /// Anything worth knowing before the move, like a thing that stays lent.
    var note: String?
    let clear: () -> Void
    let move: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            ForEach([left, note].compactMap { $0 }, id: \.self) {
                Text($0).font(.wbCaption).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            }
            if picked + leftOut > 0 {
                Button("Clear selection", action: clear).font(.wbBody).foregroundStyle(Theme.purpleInk).frame(minHeight: 44).accessibilityIdentifier("pick.clear")
            }
            Button(action: move) {
                Text(picked == 0 ? String(localized: "Pick things to move") : picked == 1 ? String(localized: "Move 1 thing") : String(localized: "Move \(picked) things"))
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .buttonStyle(PrimaryButtonStyle()).disabled(picked == 0).accessibilityIdentifier("pick.move")
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
        .frame(maxWidth: FindView.readingWidth).frame(maxWidth: .infinity)
        .background(Theme.ground)
    }

    private var left: String? {
        leftOut == 0 ? nil : leftOut == 1 ? String(localized: "1 thing you picked can't move now, so it's left out.")
            : String(localized: "\(leftOut) things you picked can't move now, so they're left out.")
    }

    /// "Cordless drill stays with Sam. Only where you keep it changes."
    static func lentNote(_ things: [Belonging]) -> String? {
        let lent = things.filter { $0.isLent && !$0.isMissing }
        guard let first = lent.first else { return nil }
        return lent.count == 1 ? String(localized: "\(first.name) stays with \(first.lentTo). Only where you keep it changes.")
            : String(localized: "\(lent.count) of these stay lent out. Only where you keep them changes.")
    }
}

/// "Move things here": everything this home has, to pick from and move to one place together.
struct MoveThingsSheet: View {
    @Environment(LocaliserStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let place: Place
    @State private var query = ""
    @State private var picked: Set<UUID> = []
    @State private var move: PendingMove?
    @State private var list = Kept<Int, (movable: [Belonging], staying: [(item: Belonging, why: String)])>()

    /// Things that can come here, by name, then the ones that can't and why.
    static func offered(in store: LocaliserStore, for place: Place) -> (movable: [Belonging], staying: [(item: Belonging, why: String)]) {
        let things = store.items.filter { !$0.archived && !$0.isDeleted && $0.home == place.home }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        return (things.filter { store.moveBlock($0, to: place) == nil }, things.compactMap { item in
            switch store.moveBlock(item, to: place) {
            case .here: (item, String(localized: "Already here"))
            case .packed: (item, String(localized: "Unpack it from the trip first"))
            default: nil
            }
        })
    }

    var body: some View {
        let offered = list(store.revision) { Self.offered(in: store, for: place) }
        let matches = query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil
            : ItemSearch.results(query: query, entries: store.searchIndex, archived: false, home: place.home?.id)
        let canMove = Set(offered.movable), found = matches.map { Set($0) }
        let movable = matches.map { $0.filter(canMove.contains) } ?? offered.movable
        let staying = offered.staying.filter { found?.contains($0.item) ?? true }
        // Only what can still go. A thing deleted or packed meanwhile drops out of the count, and the bar says so.
        let chosen = offered.movable.filter { picked.contains($0.id) }
        SheetList {
            Section {
                ForEach(movable) { item in
                    PickRow(item: item, query: query, picked: picked.contains(item.id)) { picked.formSymmetricDifference([item.id]) }
                }
            } header: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("To").font(.wbCaption).foregroundStyle(Theme.pencil)
                    PlaceBreadcrumb(path: place.path, font: .wbBody)
                }
                .textCase(nil).accessibilityElement(children: .combine)
            }
            if !staying.isEmpty {
                Section { ForEach(staying, id: \.item.id) { PickRow(item: $0.item, query: query, picked: false, note: $0.why) {} } }
                header: { Text("These stay where they are").foregroundStyle(Theme.secondary) }
            }
        }
        .groundBackground()
        .overlay { if movable.isEmpty, staying.isEmpty { ContentUnavailableView.search(text: query) } }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PickBar(picked: chosen.count, leftOut: picked.count - chosen.count, note: PickBar.lentNote(chosen)) { picked = [] } move: { move = PendingMove(ids: chosen.map(\.id), placeID: place.id) }
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Find a thing")
        .movesThings($move) { dismiss() }
        .navigationTitle("Move things here").navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
    }
}
