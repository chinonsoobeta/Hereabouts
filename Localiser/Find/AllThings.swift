import SwiftUI

/// What All things is showing, kept in the window so a fold or a resize doesn't lose it.
struct AllThings: Equatable {
    /// One kind at a time. "Active" is everything that isn't archived.
    enum Filter: CaseIterable {
        case active, unplaced, missing, lent, packed, archived

        var name: String {
            switch self {
            case .active: String(localized: "All active things")
            case .unplaced: String(localized: "No place yet")
            case .missing: String(localized: "Missing")
            case .lent: String(localized: "Lent out")
            case .packed: String(localized: "Packed")
            case .archived: String(localized: "Archived")
            }
        }

        @MainActor func includes(_ item: Belonging) -> Bool {
            guard item.archived == (self == .archived) else { return false }
            return switch self {
            case .active, .archived: true
            case .unplaced: item.place == nil
            case .missing: item.isMissing
            case .lent: item.isLent
            case .packed: !item.packedTrips.isEmpty
            }
        }
    }

    var query = ""
    /// Nil follows the home the window is showing.
    var homeID: UUID?
    var everyHome = false
    var filter = Filter.active
    var picking = false
    var picked: Set<UUID> = []

    /// Whose things are listed. Nil is every home's.
    @MainActor func home(in store: LocaliserStore) -> HomeRecord? {
        everyHome ? nil : store.homes.first { $0.id == homeID } ?? store.currentHome
    }

    /// This home's things, or every home's, by name.
    @MainActor static func things(in store: LocaliserStore, home: HomeRecord?, _ filter: Filter) -> [Belonging] {
        store.items.filter { !$0.isDeleted && (home == nil || $0.home == home) && filter.includes($0) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// The letter a thing is listed under: its first, without an accent, or # for anything else.
    static func letter(_ name: String) -> String {
        guard let first = name.trimmingCharacters(in: .whitespacesAndNewlines).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current).first, first.isLetter else { return "#" }
        return String(first).uppercased()
    }
}

/// Everything in the notebook by name, for the thing whose name you can't quite remember. Picking several moves them together.
struct AllThingsView: View {
    @Environment(LocaliserStore.self) private var store
    @Environment(WindowState.self) private var ui
    /// False where the thing that's picked opens in the column beside instead.
    var opensHere = true
    @State private var list = Kept<[AnyHashable], [(letter: String, things: [Belonging])]>()
    @State private var counts = Kept<[AnyHashable], [AllThings.Filter: Int]>()
    /// Below this many the letters would only get in the way.
    static let indexedCount = 30

    private var home: HomeRecord? { ui.all.home(in: store) }

    var body: some View {
        @Bindable var ui = ui
        let filter = ui.all.filter
        let key: [AnyHashable] = [store.revision, home?.id, filter]
        let sections = list(key) { sections(filter) }
        let counts = counts([store.revision, home?.id]) {
            Dictionary(uniqueKeysWithValues: AllThings.Filter.allCases.map { filter in (filter, store.items.filter { !$0.isDeleted && (home == nil || $0.home == home) && filter.includes($0) }.count) })
        }
        let count = counts[filter] ?? 0
        let searching = !ui.all.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let matches = searching ? matches(filter) : []
        let shown = searching ? matches.count : count
        // A thing deleted or archived meanwhile drops out of the count, and the bar says so. One that has been packed stays, with why it can't go.
        let chosen = ui.all.picking ? store.items.filter { ui.all.picked.contains($0.id) && !$0.isDeleted && !$0.archived } : []
        SheetList {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 10) { choices(counts) }
                        VStack(alignment: .leading, spacing: 10) { choices(counts) }
                    }
                    Text(shown == 1 ? "1 thing" : "\(shown) things").font(.wbLabel).textCase(.uppercase).foregroundStyle(Theme.secondary)
                        .accessibilityIdentifier("all.count")
                }.plainRow()
            }
            if searching {
                Section { ForEach(matches) { row($0, chosen: chosen) } }
            } else {
                ForEach(sections, id: \.letter) { section in
                    Section {
                        ForEach(section.things) { row($0, chosen: chosen) }
                    } header: {
                        if !section.letter.isEmpty { Text(section.letter).font(.wbLabel).foregroundStyle(Theme.purpleInk).textCase(nil) }
                    }
                    .sectionIndexLabel(section.letter.isEmpty ? nil : Text(section.letter))
                }
            }
        }
        .groundBackground()
        .overlay { if shown == 0 { empty(searching, filter) } }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if ui.all.picking {
                PickBar(picked: chosen.count, leftOut: ui.all.picked.count - chosen.count, note: PickBar.lentNote(chosen)) { ui.all.picked = [] } move: { ui.all.picked = Set(chosen.map(\.id)); ui.choosingMove = true }
            }
        }
        .searchable(text: $ui.all.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Find a thing")
        .navigationTitle("All things").navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: Binding(get: { opensHere ? ui.selectedItem.flatMap { id in store.items.first { $0.id == id } } : nil }, set: { if opensHere { ui.selectedItem = $0?.id } })) { ItemDetailView(item: $0) }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if ui.all.picking { Button("Done") { ui.all.picking = false; ui.all.picked = [] }.accessibilityIdentifier("all.donePicking") }
                // Archived things come back one at a time, from their own pages.
                else if filter != .archived { Button("Select") { ui.all.picking = true }.disabled(count == 0).accessibilityIdentifier("all.select") }
            }
        }
        .onChange(of: filter) { _, now in
            if now == .archived { ui.all.picking = false; ui.all.picked = [] }
            ui.dropExcluded(in: store)
        }
        .onChange(of: home?.id) { _, _ in ui.dropExcluded(in: store) }
    }

    private func sections(_ filter: AllThings.Filter) -> [(letter: String, things: [Belonging])] {
        let things = AllThings.things(in: store, home: home, filter)
        guard things.count >= Self.indexedCount else { return things.isEmpty ? [] : [("", things)] }
        var sections: [(letter: String, things: [Belonging])] = []
        // Gathered by letter, not cut where it changes: names starting with a digit or a symbol can sort either side of the letters.
        var at: [String: Int] = [:]
        for thing in things {
            let letter = AllThings.letter(thing.name)
            if let index = at[letter] { sections[index].things.append(thing) } else { at[letter] = sections.count; sections.append((letter, [thing])) }
        }
        return sections
    }

    private func matches(_ filter: AllThings.Filter) -> [Belonging] {
        ItemSearch.results(query: ui.all.query, entries: store.searchIndex, archived: filter == .archived, home: store.currentHome?.id)
            .filter { (home == nil || $0.home == home) && filter.includes($0) }
    }

    @ViewBuilder private func choices(_ counts: [AllThings.Filter: Int]) -> some View {
        @Bindable var ui = ui
        if store.hasSeveralHomes {
            Menu {
                Picker("Home", selection: Binding(get: { ui.all.everyHome ? nil : home?.id }, set: { ui.all.everyHome = $0 == nil; ui.all.homeID = $0; ui.all.picked = [] })) {
                    Text("All homes").tag(UUID?.none)
                    ForEach(store.homes) { Text($0.name).tag(Optional($0.id)) }
                }
            } label: { chip(home?.name ?? String(localized: "All homes")) }
            .accessibilityIdentifier("all.home")
        }
        Menu {
            Picker("Show", selection: $ui.all.filter) {
                ForEach(AllThings.Filter.allCases, id: \.self) { Text("\($0.name) (\((counts[$0] ?? 0).formatted()))").tag($0) }
            }
        } label: { chip(ui.all.filter.name) }
        .accessibilityIdentifier("all.filter")
    }

    private func chip(_ title: String) -> some View {
        HStack(spacing: 6) {
            Text(title).fixedSize(horizontal: false, vertical: true)
            Image(systemName: "chevron.down").font(.footnote.weight(.semibold)).accessibilityHidden(true)
        }
        .font(.wbBody.weight(.bold)).foregroundStyle(Theme.purpleInk)
        .padding(.horizontal, 14).frame(minHeight: 44)
        .background(Theme.mist, in: RoundedRectangle(cornerRadius: 6))
    }

    @ViewBuilder private func row(_ item: Belonging, chosen: [Belonging]) -> some View {
        if ui.all.picking {
            PickRow(item: item, query: ui.all.query, showsHome: home == nil, picked: ui.all.picked.contains(item.id), note: note(item, chosen: chosen)) {
                ui.all.picked.formSymmetricDifference([item.id])
            }
            .thingDraggable(item, with: ui.all.picked.contains(item.id) ? chosen : [])
        } else {
            Button { ui.selectedItem = item.id } label: {
                HStack(spacing: 12) {
                    ItemRow(item: item, query: ui.all.query, showsHome: home == nil)
                    if opensHere { Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.secondary).accessibilityHidden(true) }
                }.contentShape(Rectangle())
            }
            .buttonStyle(.plain).thingDraggable(item)
            .listRowBackground(!opensHere && ui.selectedItem == item.id ? Theme.highlighter : Theme.sheet)
            .accessibilityAddTraits(!opensHere && ui.selectedItem == item.id ? .isSelected : [])
        }
    }

    /// Why a thing can't be picked: its trip has it, or it isn't in the same home as the ones picked already.
    private func note(_ item: Belonging, chosen: [Belonging]) -> String? {
        if let first = chosen.first, first.home != item.home { return String(localized: "Move things from one home at a time") }
        return item.packedTrips.isEmpty ? nil : String(localized: "Unpack it from the trip first")
    }

    @ViewBuilder private func empty(_ searching: Bool, _ filter: AllThings.Filter) -> some View {
        if searching { ContentUnavailableView.search(text: ui.all.query) } else {
            switch filter {
            case .active: LibraryEmptyState(title: String(localized: "Nothing here yet"), systemImage: "shippingbox", description: String(localized: "Write down a thing and where you keep it."))
            case .unplaced: LibraryEmptyState(title: String(localized: "Everything has a place"), systemImage: "checkmark.circle", description: "")
            case .missing: LibraryEmptyState(title: String(localized: "Nothing's missing"), systemImage: "checkmark.circle", description: "")
            case .lent: LibraryEmptyState(title: String(localized: "Nothing lent out"), systemImage: "arrow.uturn.right", description: "")
            case .packed: LibraryEmptyState(title: String(localized: "Nothing's packed"), systemImage: "suitcase", description: "")
            case .archived: LibraryEmptyState(title: String(localized: "Nothing's archived"), systemImage: "archivebox", description: "")
            }
        }
    }
}

/// All things on a wide screen: the thing you pick opens in the column beside when there's room, and over the list when there isn't.
struct WideAllThingsView: View {
    var body: some View {
        GeometryReader { geometry in
            let split = geometry.size.width >= WidePlaceView.splitWidth
            HStack(spacing: 0) {
                NavigationStack { AllThingsView(opensHere: !split) }
                    .frame(minWidth: split ? WidePlaceView.thingsWidth : 0, maxWidth: split ? WidePlaceView.thingsWidth : .infinity)
                if split { Divider(); PickedThingView().frame(maxWidth: .infinity) }
            }
        }
    }
}

/// The thing picked in the column beside this one.
struct PickedThingView: View {
    @Environment(LocaliserStore.self) private var store
    @Environment(WindowState.self) private var ui

    var body: some View {
        if let picked = ui.selectedItem.flatMap({ id in store.items.first { $0.id == id } }) {
            NavigationStack { ItemDetailView(item: picked) }.id(picked.id)
        } else {
            LibraryEmptyState(title: String(localized: "Pick a thing"), systemImage: "shippingbox", description: String(localized: "It opens here."))
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.ground)
        }
    }
}
