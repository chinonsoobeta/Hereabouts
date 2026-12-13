import CoreSpotlight
import UniformTypeIdentifiers

/// What's asked of the system's index.
@MainActor protocol SpotlightIndex {
    func deleteSearchableItems(withDomainIdentifiers domainIdentifiers: [String]) async throws
    func deleteSearchableItems(withIdentifiers identifiers: [String]) async throws
    func indexSearchableItems(_ items: [CSSearchableItem]) async throws
}
extension CSSearchableIndex: SpotlightIndex {}

/// Puts item names, aliases and places in Spotlight so a search outside the app finds them.
/// Only names and place paths are indexed; notes, photos and documents are not. Private things stay out.
@MainActor enum Spotlight {
    static let domain = "dev.hereabouts.items"
    private static var pending: Task<Void, Never>?
    private static var lastSignature = 0
    private static var shown: Set<String> = []
    /// A test puts in its own, to hold it up while something is made private.
    static var system: any SpotlightIndex = CSSearchableIndex.default()

    static func index(_ store: LocaliserStore) {
        guard store.isUserLibrary else { return }
        update(store.items)
    }

    static func update(_ items: [Belonging]) {
        let entries = indexable(items).map { (id: $0.id, name: $0.name, aliases: $0.aliases, path: $0.place?.path ?? "") }
        var hasher = Hasher()
        for entry in entries { hasher.combine(entry.id); hasher.combine(entry.name); hasher.combine(entry.aliases); hasher.combine(entry.path) }
        let signature = hasher.finalize()
        guard signature != lastSignature else { return }
        lastSignature = signature
        // What was just made private, archived or deleted goes at once. The rest waits for the changes to settle.
        let names = Set(entries.map(\.id.uuidString)), gone = shown.subtracting(names), system = system
        shown = names
        if !gone.isEmpty { Task { try? await system.deleteSearchableItems(withIdentifiers: Array(gone)) } }
        let earlier = pending
        earlier?.cancel()
        pending = Task {
            // One at a time: the update before this one has stopped writing first.
            await earlier?.value
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            let items = entries.map { entry in
                let attributes = CSSearchableItemAttributeSet(contentType: .content)
                attributes.title = entry.name
                attributes.contentDescription = entry.path.isEmpty ? String(localized: "No place yet") : entry.path
                attributes.keywords = entry.aliases.split(whereSeparator: \.isNewline).map(String.init)
                return CSSearchableItem(uniqueIdentifier: entry.id.uuidString, domainIdentifier: domain, attributeSet: attributes)
            }
            do {
                try await system.deleteSearchableItems(withDomainIdentifiers: [domain])
                // Something changed meanwhile, so this list is out of date. The next update writes the new one.
                guard !Task.isCancelled else { return }
                if !items.isEmpty { try await system.indexSearchableItems(items) }
            } catch { lastSignature = 0 } // Tried again after the next change, or the next time the app opens.
            // Made private, archived, deleted or erased while the list was being written.
            let late = names.subtracting(shown)
            if !late.isEmpty { try? await system.deleteSearchableItems(withIdentifiers: Array(late)) }
        }
    }

    /// What Spotlight may show: current things, never private ones.
    static func indexable(_ items: [Belonging]) -> [Belonging] { items.filter { !$0.archived && !$0.isDeleted && !$0.isPrivate } }

    static func clear() {
        pending?.cancel()
        lastSignature = 0; shown = []
        let system = system
        Task { try? await system.deleteSearchableItems(withDomainIdentifiers: [domain]) }
    }
}
