import Foundation

/// Splits a spoken sentence such as "the spare key's in the blue tin on the hall shelf" into the thing
/// ("Spare key") and the place, then finds that place among the notebook's places. Rules only; pure.
struct VoiceParser: Sendable {
    /// A place the notebook knows, by its path from the top: ["Hall", "Shelf", "Blue tin"].
    struct Candidate: Sendable, Equatable {
        var id: UUID
        var path: [String]
    }

    struct Result: Sendable, Equatable {
        var name: String
        /// The existing place, when exactly one fits every place word.
        var placeID: UUID?
        /// The place words as said, without "the" or "my", when no existing place fits.
        var unmatchedPlace: String?
        /// The places to make, outermost first, when no existing place fits every word: ["Back wall", "Blue tin"].
        var newPath: [String] = []
        /// The deepest existing place the new ones go inside, when it was recognised.
        var newPathParent: UUID?
        /// Places that fit equally well, for the person to choose from. With no new path they are the place itself;
        /// with one, they are where it goes.
        var placeChoices: [UUID] = []
    }

    var language: VoiceLanguage = .english

    /// The thing and the place, or nil when the sentence has no word like "in" or "on" to split at.
    func parse(_ sentence: String, places: [Candidate]) -> Result? {
        guard let (nameWords, placeWords) = split(sentence) else { return nil }
        let name = Self.capitalized(nameWords.joined(separator: " "))
        guard !name.isEmpty else { return nil }
        return result(name: name, placeWords: placeWords, places: places)
    }

    /// Finds the place for words already pulled apart (by the rules, or by the on-device model).
    func result(name: String, placeWords: [String], places: [Candidate]) -> Result {
        let segments = self.segments(placeWords)
        let said = placeWords.filter { !language.articles.contains($0) }.joined(separator: " ")
        let unmatched = said.isEmpty ? nil : said
        let whole = matches(segments.flatMap { $0 }, places: places)
        if whole.count == 1 { return Result(name: name, placeID: whole[0]) }
        // Two drawers fit "the drawer" equally: the person chooses, rather than a guess or a third drawer.
        if whole.count > 1 { return Result(name: name, unmatchedPlace: unmatched, placeChoices: whole) }
        // The inner parts are new. The outer ones may exist already: the most of them that match one place are kept,
        // and every level inside it is made, outermost first.
        let parts = segments.flatMap { roomFirst($0, places: places) }
        for cut in stride(from: 1, to: parts.count, by: 1) {
            let outer = matches(parts[cut...].flatMap { $0 }, places: places)
            guard !outer.isEmpty else { continue }
            return Result(name: name, unmatchedPlace: unmatched, newPath: levels(parts[..<cut]),
                          newPathParent: outer.count == 1 ? outer[0] : nil, placeChoices: outer.count > 1 ? outer : [])
        }
        return Result(name: name, unmatchedPlace: unmatched, newPath: levels(parts[...]))
    }

    /// "garage back wall" is the back wall in the garage: a room said first, in one breath with what's in it. The room is
    /// a top-level place the notebook has, or one of the language's own words for a room.
    private func roomFirst(_ words: [String], places: [Candidate]) -> [[String]] {
        for count in stride(from: words.count - 1, to: 0, by: -1) {
            let room = words.prefix(count).map(normal)
            let known = places.contains { $0.path.count == 1 && self.words($0.path[0]).filter { !language.articles.contains($0) }.map(normal) == room }
            if known || language.rooms.contains(room.joined(separator: " ")) { return [Array(words.dropFirst(count)), Array(words.prefix(count))] }
        }
        return [words]
    }

    /// Spoken innermost first; a path reads outermost first.
    private func levels(_ segments: ArraySlice<[String]>) -> [String] {
        segments.reversed().map { Self.capitalized($0.joined(separator: " ")) }
    }

    /// Whether what was said names this thing: its name or one of its other names, word for word, plurals aside.
    /// "Spare chargers" is the spare charger; "charger" isn't, so a different thing is never moved by mistake.
    func sameThing(_ spoken: String, name: String, aliases: String) -> Bool {
        let said = thingWords(spoken)
        guard !said.isEmpty else { return false }
        return ([name] + aliases.components(separatedBy: .newlines)).contains { thingWords($0) == said }
    }

    private func thingWords(_ text: String) -> [String] {
        words(text).filter { !language.articles.contains($0) }.map(normal)
    }

    // MARK: Splitting

    func words(_ text: String, keepCase: Bool = false) -> [String] {
        let cleaned = text.replacingOccurrences(of: "\u{2019}", with: "'")
        let lowered = keepCase ? cleaned : cleaned.lowercased()
        return lowered.split { !($0.isLetter || $0.isNumber || $0 == "'" || $0 == "-") }
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "'-")) }
            .filter { !$0.isEmpty }
    }

    /// The name words and the place words.
    func split(_ sentence: String) -> ([String], [String])? {
        let original = words(sentence, keepCase: true)
        var tokens = original.map { $0.lowercased() }
        let (afterLeads, moved) = dropLeadIns(tokens)
        let start = tokens.count - afterLeads.count
        tokens = dropTrailers(afterLeads)
        let cased = Array(original[start..<(start + tokens.count)])
        let extra = moved ? language.movePrepositions : []
        // The first preposition after at least one word of name.
        var index = 1
        while index < tokens.count {
            if let length = preposition(at: index, in: tokens, extra: extra) {
                let place = Array(tokens[(index + length)...])
                let name = cleanName(Array(cased[..<index]))
                guard !name.isEmpty, !place.isEmpty else { return nil }
                return (name, place)
            }
            index += 1
        }
        return nil
    }

    /// The words after any openings, and whether one of them said the thing moved.
    private func dropLeadIns(_ tokens: [String]) -> ([String], moved: Bool) {
        var tokens = tokens
        var moved = false
        let moves = Set(language.moveLeadIns)
        let leads = (language.leadIns + language.moveLeadIns).map { ($0, $0.split(separator: " ").map(String.init)) }.sorted { $0.1.count > $1.1.count }
        var changed = true
        while changed {
            changed = false
            for (lead, words) in leads where tokens.count > words.count && Array(tokens.prefix(words.count)) == words {
                tokens.removeFirst(words.count); changed = true
                if moves.contains(lead) { moved = true }
                break
            }
        }
        return (tokens, moved)
    }

    private func dropTrailers(_ tokens: [String]) -> [String] {
        var tokens = tokens
        let trails = language.trailers.map { $0.split(separator: " ").map(String.init) }.sorted { $0.count > $1.count }
        var changed = true
        while changed {
            changed = false
            for trail in trails where tokens.count > trail.count + 2 && Array(tokens.suffix(trail.count)) == trail {
                tokens.removeLast(trail.count); changed = true; break
            }
        }
        return tokens
    }

    /// How many words the preposition at `index` takes up, or nil if none starts there.
    private func preposition(at index: Int, in tokens: [String], extra: [String] = []) -> Int? {
        for phrase in (language.prepositions + extra).map({ $0.split(separator: " ").map(String.init) }).sorted(by: { $0.count > $1.count }) {
            guard index + phrase.count <= tokens.count, Array(tokens[index..<(index + phrase.count)]) == phrase else { continue }
            return phrase.count
        }
        return nil
    }

    private func cleanName(_ words: [String]) -> [String] {
        var words = words
        while let last = words.last?.lowercased(), language.linking.contains(last) || language.nameEndings.contains(last) { words.removeLast() }
        if var last = words.last {
            for ending in language.joinedLinking where last.lowercased().hasSuffix(ending) && last.count > ending.count {
                last = String(last.dropLast(ending.count)); break
            }
            words[words.count - 1] = last
        }
        while let first = words.first?.lowercased(), language.articles.contains(first) || language.linking.contains(first) { words.removeFirst() }
        return words
    }

    /// The place words broken at prepositions and possessives, innermost first:
    /// "blue tin on the hall shelf" → [blue tin], [hall shelf]; "my car's glovebox" → [glovebox], [car].
    func segments(_ words: [String]) -> [[String]] {
        var chunks: [[String]] = [[]]
        var index = 0
        while index < words.count {
            if let length = preposition(at: index, in: words) { chunks.append([]); index += length; continue }
            if language.placeBreaks.contains(words[index]) { chunks.append([]); index += 1; continue }
            if !language.articles.contains(words[index]) && !language.linking.contains(words[index]) { chunks[chunks.count - 1].append(words[index]) }
            index += 1
        }
        // Spoken order is already innermost first; a possessive turns that round within a chunk.
        var result: [[String]] = []
        for chunk in chunks {
            if let owner = chunk.lastIndex(where: { $0.hasSuffix(language.possessive) && $0.count > language.possessive.count }), owner < chunk.count - 1 {
                result.append(Array(chunk[(owner + 1)...]))
                var outer = Array(chunk[...owner])
                outer[owner] = String(outer[owner].dropLast(language.possessive.count))
                result.append(outer)
            } else { result.append(chunk) }
        }
        return result.filter { !$0.isEmpty }
    }

    // MARK: Matching

    /// The one place whose own name is among the words and whose path covers all of them.
    func match(_ words: [String], places: [Candidate]) -> UUID? {
        let found = matches(words, places: places)
        return found.count == 1 ? found[0] : nil
    }

    /// Every place that fits the words. One whose whole path was said wins; otherwise the words leave something out, and
    /// which place was meant is the person's to say, however short its path.
    func matches(_ words: [String], places: [Candidate]) -> [UUID] {
        let wanted = Set(words.map(normal))
        guard !wanted.isEmpty else { return [] }
        let fits = places.compactMap { place -> (UUID, Int)? in
            guard let own = place.path.last else { return nil }
            let ownWords = Set(self.words(own).filter { !language.articles.contains($0) && !language.prepositions.contains($0) }.map(normal))
            let pathWords = Set(place.path.flatMap { self.words($0) }.map(normal))
            guard !ownWords.isEmpty, ownWords.isSubset(of: wanted), wanted.isSubset(of: pathWords) else { return nil }
            return (place.id, pathWords.count - wanted.count)
        }
        let exact = fits.filter { $0.1 == 0 }
        return (exact.isEmpty ? fits : exact).map(\.0)
    }

    private func normal(_ word: String) -> String {
        var word = word
        if word.hasSuffix(language.possessive), word.count > language.possessive.count { word = String(word.dropLast(language.possessive.count)) }
        return language.singular(word)
    }

    static func capitalized(_ text: String) -> String {
        guard let first = text.first else { return text }
        return first.uppercased() + text.dropFirst()
    }
}
