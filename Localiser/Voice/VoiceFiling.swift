import Foundation

/// Where something said aloud goes: a place the notebook has, places to make inside one (or at the top), or no place yet.
enum VoiceTarget: Equatable, Sendable {
    case existing(UUID)
    /// Levels outermost first, made inside `parent` (the top level when nil) only when the person saves.
    case new(parent: UUID?, levels: [String])
    case none
}

/// Saves what the voice sheet heard: a new thing, or a move of one already written down. Nothing is made until the
/// person says so, so Cancel leaves no places behind. New places go through the typed-path code, which reuses any
/// level that already exists.
@MainActor enum VoiceFiling {
    /// The current home's places, as the parser reads them.
    static func candidates(in store: LocaliserStore) -> [VoiceParser.Candidate] {
        store.placesHere.map { VoiceParser.Candidate(id: $0.id, path: $0.path.components(separatedBy: " › ")) }
    }

    /// The parser's place, when it settled on one. With choices still to make, there's no target yet.
    static func target(for result: VoiceParser.Result) -> VoiceTarget {
        if let id = result.placeID { return .existing(id) }
        if !result.newPath.isEmpty, result.placeChoices.isEmpty { return .new(parent: result.newPathParent, levels: result.newPath) }
        return .none
    }

    /// The target once the person has picked one of the parser's choices.
    static func target(for result: VoiceParser.Result, choosing id: UUID) -> VoiceTarget {
        result.newPath.isEmpty ? .existing(id) : .new(parent: id, levels: result.newPath)
    }

    /// What a sentence typed as a name could mean, "the drill is on the garage shelf": the thing and where it goes, or up to
    /// three places when several fit. Read by the rules alone, in this home's places.
    static func readings(of sentence: String, in store: LocaliserStore) -> [(name: String, target: VoiceTarget)] {
        guard VoiceCapture.isAvailable(), sentence.split(whereSeparator: \.isWhitespace).count >= 3,
              let result = VoiceParser().parse(sentence, places: candidates(in: store)) else { return [] }
        let targets = result.placeChoices.isEmpty ? [target(for: result)] : result.placeChoices.prefix(3).map { target(for: result, choosing: $0) }
        return targets.filter { $0 != .none }.map { (result.name, $0) }
    }

    /// Things already in the notebook with this name or another name, in any home, archived ones included, so the
    /// person is asked before a second one is made. This home's come first, then the ones still in use.
    static func existing(named name: String, in store: LocaliserStore, parser: VoiceParser = VoiceParser()) -> [Belonging] {
        store.items.filter { !$0.isDeleted && $0.managedObjectContext != nil && parser.sameThing(name, name: $0.name, aliases: $0.aliases) }
            .sorted { first, second in
                let here = (first.home == store.currentHome, second.home == store.currentHome)
                if here.0 != here.1 { return here.0 }
                if first.archived != second.archived { return !first.archived }
                return first.lastConfirmed > second.lastConfirmed
            }
    }

    /// "Garage › Back wall › Blue tin", for the card, whether or not the last levels exist yet.
    static func path(of target: VoiceTarget, in store: LocaliserStore) -> String? {
        switch target {
        case .none: return nil
        case .existing(let id): return store.places.first { $0.id == id }?.path
        case .new(let parentID, let levels):
            let parent = parentID.flatMap { id in store.places.first { $0.id == id } }
            return ((parent.map { [$0.path] } ?? []) + levels).joined(separator: " › ")
        }
    }

    /// Finds or makes the place. New levels go in the parent's home, or the current one.
    static func resolve(_ target: VoiceTarget, in store: LocaliserStore) throws -> Place? {
        switch target {
        case .none: return nil
        case .existing(let id):
            guard let place = store.places.first(where: { $0.id == id }) else { throw CocoaError(.fileNoSuchFile) }
            return place
        case .new(let parentID, let levels):
            let parent = try parentID.map { id in
                guard let place = store.places.first(where: { $0.id == id }) else { throw CocoaError(.fileNoSuchFile) }
                return place
            }
            return try store.place(forPath: levels.joined(separator: " › "), under: parent, home: parent?.home ?? store.currentHome)
        }
    }

    /// A new thing. The free allowance is checked by the screen before this is called.
    @discardableResult
    static func writeDown(_ name: String, at target: VoiceTarget, in store: LocaliserStore) throws -> Belonging {
        try store.together { try store.addItem(name: name, place: resolve(target, in: store)) }
    }

    /// Only an archived thing comes back as one more on the free plan. Every other move works at the limit.
    static func moveAddsAThing(_ item: Belonging) -> Bool { item.archived }

    /// Moves a thing that was already written down, keeping its notes, other names, photo, dates and privacy.
    /// A missing thing is found there. A lent thing stays lent unless the person said it's back. An archived thing
    /// comes back into the notebook. A thing in another home moves into the place's home.
    static func move(_ item: Belonging, to target: VoiceTarget, itsBack: Bool, in store: LocaliserStore) throws {
        try store.together {
            let place = try resolve(target, in: store)
            if item.archived { try store.setArchived(item, false) }
            if itsBack, item.isLent { try store.gotBack(item) }
            if item.isMissing { try store.found(item, at: place); return }
            if let home = place?.home ?? store.currentHome, item.home != home {
                try store.moveThing(item, toHome: home, place: place)
            } else {
                try store.move(item, to: place)
            }
        }
    }
}
