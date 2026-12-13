import SwiftUI

@MainActor extension LocaliserStore {
    /// Splits "Garage › Shelf 2", "Garage > Shelf 2" or "Garage / Shelf 2" into levels.
    static func pathComponents(_ text: String) -> [String] {
        text.components(separatedBy: CharacterSet(charactersIn: "›>/"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// Finds or creates each level of a typed path under `parent`, reusing places that already exist. New levels are saved
    /// together, or none are.
    @discardableResult
    func place(forPath text: String, under parent: Place? = nil, home: HomeRecord? = nil) throws -> Place {
        let (found, new) = try levels(ofPath: text, under: parent, home: home)
        guard let place = insertPlaces(new, in: found, home: home) else { throw LocaliserError.nameRequired }
        if !new.isEmpty { try save() }
        return place
    }

    /// How a typed path meets the notebook: the deepest level that's already there, or `parent` when even the first is new, and
    /// the levels still to make. Every name is checked.
    func levels(ofPath text: String, under parent: Place? = nil, home: HomeRecord? = nil) throws -> (found: Place?, new: [String]) {
        let parts = try Self.pathComponents(text).map(requiredName)
        guard !parts.isEmpty else { throw LocaliserError.nameRequired }
        var found = parent, new = parts[...]
        while let part = new.first, let existing = duplicatePlace(named: part, parent: found, home: home) { found = existing; new.removeFirst() }
        return (found, Array(new))
    }

    /// Makes places one inside the next, without saving them. The deepest, or `place` when there are none to make.
    func insertPlaces(_ names: [String], in place: Place?, home: HomeRecord?) -> Place? {
        names.reduce(place) { insertPlace(named: $1, in: $0, home: home) }
    }
}

/// A form row that opens the place chooser. It reads like the Name field above it: the chosen place leads, and
/// until one is chosen the row says "Place" in grey, as a placeholder would (beta feedback, 12 Nov).
struct PlacePicker: View {
    @Environment(LocaliserStore.self) private var store
    @Binding var selection: UUID?
    var excluded: Place? = nil
    var title = String(localized: "Place")
    /// What "no place" is called here: a thing without a place yet, or a place that isn't inside another.
    var noneTitle = String(localized: "No place yet")
    /// Offered first in the chooser, under "Recent".
    var recent: [Place] = []
    /// Whose places to offer. The current home when nil.
    var home: HomeRecord? = nil
    /// A place that will be made on saving, shown as the choice until then.
    var proposed: String? = nil
    /// Keeps the title on the left and the place small on the right, for a row whose "None" alone wouldn't say what it's for.
    var labelled = false
    var body: some View {
        let _ = store.revision
        let path = store.places.first { $0.id == selection }?.path ?? proposed
        NavigationLink {
            PlaceChooser(selection: $selection, excluded: excluded, noneTitle: noneTitle, suggested: recent, suggestedTitle: String(localized: "Recent"), home: home)
        } label: {
            if labelled {
                HStack(spacing: 12) {
                    Text(title).foregroundStyle(Theme.ink)
                    Spacer(minLength: 8)
                    if let path {
                        PlaceBreadcrumb(path: path).multilineTextAlignment(.trailing)
                    } else {
                        Text(noneTitle).font(.wbCaption).foregroundStyle(Theme.secondary)
                    }
                }
            } else if let path {
                PlaceBreadcrumb(path: path, font: .body).frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text(title).foregroundStyle(Theme.secondary).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .accessibilityLabel(title)
        .accessibilityValue(path ?? noneTitle)
        .accessibilityIdentifier("place.picker")
    }
}

/// Pick an existing place, or type a new one (or a whole path) and create it in one step.
struct PlaceChooser: View {
    @Environment(LocaliserStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Binding var selection: UUID?
    var excluded: Place? = nil
    var noneTitle = String(localized: "No place yet")
    /// Shown first when nothing is typed, as "Try here first". Used by "Found it".
    var suggested: [Place] = []
    var suggestedTitle = String(localized: "Try here first")
    var title = String(localized: "Choose a place")
    /// Whose places to offer, and where a typed place is made. The current home when nil.
    var home: HomeRecord? = nil
    /// Given a typed path that isn't there yet, for a caller that makes it along with its own change. Otherwise it's made at once.
    var typedNew: ((String) -> Void)? = nil
    @State private var query = ""
    @State private var error: String?

    private var candidates: [Place] {
        let allowed = scope.filter { place in excluded.map { !place.isWithin($0) } ?? true }
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return allowed }
        return allowed.filter { $0.path.localizedStandardContains(text) }
    }
    private var typed: [String] { LocaliserStore.pathComponents(query) }
    private var exactMatch: Place? {
        let wanted = typed.joined(separator: " › ")
        return scope.first { $0.path.localizedCaseInsensitiveCompare(wanted) == .orderedSame }
    }
    private var duplicateName: Place? {
        guard typed.count == 1, exactMatch == nil else { return nil }
        return scope.first { $0.name.localizedCaseInsensitiveCompare(typed[0]) == .orderedSame }
    }
    private var scopeHome: HomeRecord? { home ?? store.currentHome }
    private var scope: [Place] { store.places.filter { scopeHome == nil || $0.home == scopeHome } }

    var body: some View {
        let _ = store.revision
        SheetList {
            if !typed.isEmpty, exactMatch == nil {
                Section {
                    Button {
                        create()
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Create \u{201C}\(typed.joined(separator: " › "))\u{201D}").font(.wbItem).foregroundStyle(Theme.purpleInk)
                                if typed.count > 1 { Text("Add any missing places along the way").font(.wbCaption).foregroundStyle(Theme.secondary) }
                            }
                        } icon: { Image(systemName: "plus.circle.fill").foregroundStyle(Theme.purple) }
                    }
                    .accessibilityIdentifier("place.create")
                    if let duplicateName {
                        Label("You already have \u{201C}\(duplicateName.path)\u{201D}. Tap it below if that's the one.", systemImage: "exclamationmark.triangle")
                            .font(.wbCaption).foregroundStyle(Theme.warning)
                    }
                }
            }
            if query.isEmpty, !suggested.isEmpty {
                Section(suggestedTitle) {
                    ForEach(suggested) { place in row(title: place.path, detail: nil, id: place.id) }
                }
            }
            Section {
                row(title: noneTitle, detail: noneTitle == String(localized: "None") || noneTitle == String(localized: "Top level") ? String(localized: "A place that isn't inside another") : String(localized: "Not sure yet"), id: nil)
                ForEach(candidates) { place in row(title: place.name, detail: place.parent?.path, id: place.id, depth: depth(of: place)) }
            } footer: {
                if scope.isEmpty { Text("Type a place above, like Kitchen or Garage › Shelf 2.").foregroundStyle(Theme.secondary) }
            }
        }
        .groundBackground()
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Find or add a place")
        .onSubmit(of: .search) { if !typed.isEmpty { create() } }
        .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
        .alert("Couldn't add that place", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("OK") { error = nil } } message: { Text(error ?? "") }
    }

    private func depth(of place: Place) -> Int {
        query.isEmpty ? place.path.components(separatedBy: " › ").count - 1 : 0
    }

    private func row(title: String, detail: String?, id: UUID?, depth: Int = 0) -> some View {
        Button { choose(id) } label: {
            HStack(spacing: 10) {
                Image(systemName: id == nil ? "questionmark.circle" : PlaceTile.symbol(for: title)).foregroundStyle(Theme.purpleInk).frame(width: 24).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.wbBody).foregroundStyle(Theme.ink)
                    if let detail, !detail.isEmpty, !query.isEmpty || id == nil { Text(detail).font(.wbCaption).foregroundStyle(Theme.secondary) }
                }
                Spacer(minLength: 8)
                if selection == id { Image(systemName: "checkmark").foregroundStyle(Theme.purple).accessibilityHidden(true) }
            }
            .padding(.leading, CGFloat(min(depth, 4)) * 18)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(id == nil ? noneTitle : (store.places.first { $0.id == id }?.path ?? title))
        .accessibilityAddTraits(selection == id ? .isSelected : [])
    }

    private func choose(_ id: UUID?) { selection = id; dismiss() }

    /// Chooses the typed path, creating any levels that don't exist yet. A path that would end inside the place
    /// being edited is refused before anything is created, so nothing is left behind.
    private func create() {
        do {
            let (found, new) = try store.levels(ofPath: query, home: scopeHome)
            if let excluded, found?.isWithin(excluded) == true { throw LocaliserError.placeCycle }
            if let typedNew, !new.isEmpty { typedNew(query); dismiss(); return }
            choose(try store.place(forPath: query, home: scopeHome).id)
        } catch { self.error = error.plainMessage() }
    }
}
