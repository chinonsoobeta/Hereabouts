import Foundation

enum ItemSearch {
    struct Entry {
        let item: Belonging
        let text: SearchText
        let archived: Bool
        let createdAt: Date
        let homeID: UUID?
        private let source: [String]
        /// `homeName` only where there are several homes: with one, every thing would match its name. Where nothing searched for
        /// has changed since `last`, its words are kept, so saving one thing doesn't split thousands of others again.
        init(_ item: Belonging, place: String? = nil, homeName: String = "", last: Entry? = nil) {
            self.item = item; archived = item.archived; createdAt = item.createdAt; homeID = item.home?.id
            let place = place ?? item.place?.path ?? ""
            source = [item.name, item.aliases, place, item.notes, item.lentTo, homeName]
            if let last, last.source == source { text = last.text }
            else { text = SearchText(name: item.name, aliases: item.aliases, place: place, notes: item.notes, person: item.lentTo, home: homeName) }
        }
    }

    /// A field's words with a space around each, so one look through the bytes finds a whole word (" tin "), the start of
    /// one (" ti") or letters inside one ("in"). A number is only ever found whole: Drawer 3 isn't Drawer 30 or 13.
    struct Field {
        fileprivate let bytes: [UInt8]
        init(_ words: [String]) { bytes = words.isEmpty ? [] : Array((" " + words.joined(separator: " ") + " ").utf8) }
        /// Each of several names on its own, so a phrase never runs from one into the next.
        init(names: [[String]]) { bytes = names.isEmpty ? [] : Array(("\n" + names.map { " " + $0.joined(separator: " ") + " \n" }.joined()).utf8) }
        fileprivate func has(_ needle: [UInt8]) -> Bool {
            guard !bytes.isEmpty, needle.count <= bytes.count else { return false }
            return bytes.withUnsafeBytes { hay in
                needle.withUnsafeBytes { needle in
                    var from = 0
                    while let found = memmem(hay.baseAddress! + from, hay.count - from, needle.baseAddress!, needle.count) {
                        let at = UnsafeRawPointer(found) - hay.baseAddress!
                        if !Self.cutsANumber(hay, at..<(at + needle.count)) { return true }
                        from = at + 1
                    }
                    return false
                }
            }
        }
        fileprivate func starts(with needle: [UInt8]) -> Bool {
            bytes.starts(with: needle) && !bytes.withUnsafeBytes { Self.cutsANumber($0, 0..<needle.count) }
        }
        private static func cutsANumber(_ bytes: UnsafeRawBufferPointer, _ range: Range<Int>) -> Bool {
            func digits(_ first: Int, _ second: Int) -> Bool { first >= 0 && second < bytes.count && (48...57).contains(bytes[first]) && (48...57).contains(bytes[second]) }
            return digits(range.lowerBound - 1, range.lowerBound) || digits(range.upperBound - 1, range.upperBound)
        }
    }

    struct SearchText {
        let name, aliases: Field
        /// The place itself ("Blue tin"), then everything it's inside ("Garage", "Back wall").
        let place, around: Field
        /// Who it's lent to, so searching "Sam" finds what Sam has.
        let person: Field
        let home, notes: Field
        /// The words a slip of the finger is allowed in: names, other names and places, never people, homes or notes.
        fileprivate let spelled: [[UInt16]]
        init(name: String, aliases: String, place: String, notes: String, person: String = "", home: String = "") {
            let names = split(name), others = aliases.components(separatedBy: .newlines).map { split($0) }.filter { !$0.words.isEmpty }
            let levels = place.components(separatedBy: " › ").map { split($0) }
            self.name = Field(names.words); self.aliases = Field(names: others.map(\.words))
            self.place = Field(levels.last?.words ?? []); around = Field(levels.dropLast().flatMap(\.words))
            self.person = Field(split(person).words); self.home = Field(split(home).words); self.notes = Field(split(notes).words)
            spelled = ([names] + others + levels).flatMap { $0.words + $0.joined }.filter { $0.count > 2 }.map { Array($0.utf16) }
        }
    }

    /// What's typed, ready to look for.
    struct Query {
        fileprivate struct Word {
            let whole, start, letters: [UInt8]
            /// Nil for a number or a short word: Drawer 3 is never Drawer 13, and a cat isn't a car.
            let spelling: [UInt16]?
            let hasDigit: Bool
            init(_ word: String) {
                whole = Array(" \(word) ".utf8); start = Array(" \(word)".utf8); letters = Array(word.utf8)
                hasDigit = word.unicodeScalars.contains { $0.properties.numericType != nil }
                spelling = hasDigit || word.count < 4 ? nil : Array(word.utf16)
            }
        }
        let isBlank: Bool
        fileprivate let words: [Word]
        fileprivate let exact, exactAlias, opening, phrase: [UInt8]
        init(_ text: String) {
            isBlank = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let all = split(text).words
            words = ItemSearch.meant(all).map(Word.init)
            let joined = all.joined(separator: " ")
            exact = Array(" \(joined) ".utf8); exactAlias = Array("\n \(joined) \n".utf8); opening = Array(" \(joined)".utf8); phrase = Array(joined.utf8)
        }
    }

    private static let smallWords: Set<String> = ["the", "my", "our", "your", "in", "on", "at"]

    /// "the drill in the garage" means drill and garage. On their own those small words are looked for like any other.
    private static func meant(_ words: [String]) -> [String] {
        let meant = words.filter { !smallWords.contains($0) }
        return meant.isEmpty ? words : meant
    }

    /// What to mark in a result: the whole of what was typed where it appears, otherwise each of its words.
    static func marks(for query: String, in text: String) -> [String] {
        let whole = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !whole.isEmpty else { return [] }
        if text.range(of: whole, options: [.caseInsensitive, .diacriticInsensitive]) != nil { return [whole] }
        return meant(split(whole).words).filter { $0.count > 1 }
    }

    /// The things that fit, best first. Equal ones put the home being looked at first, then the newest.
    static func results(query: String, entries: [Entry], archived: Bool, home: UUID? = nil) -> [Belonging] {
        let query = Query(query)
        return entries.compactMap { entry -> (entry: Entry, score: Int, here: Bool)? in
            guard entry.archived == archived, let score = score(query, entry.text) else { return nil }
            // The index can briefly hold an item deleted this pass; skip it so views never read a faulted id.
            guard !entry.item.isDeleted, entry.item.managedObjectContext != nil else { return nil }
            return (entry, score, !query.isBlank && home != nil && entry.homeID == home)
        }.sorted {
            if $0.score != $1.score { return $0.score > $1.score }
            if $0.here != $1.here { return $0.here }
            return $0.entry.createdAt > $1.entry.createdAt
        }.map(\.entry.item)
    }

    static func normalized(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Lower-cased words without accents or punctuation, so "USB-C", "usb c" and "Garage › Shelf" all come apart the same way.
    /// `joined` has the ones a hyphen held together as one word too, so "wifi" finds "Wi-Fi".
    static func split(_ text: String) -> (words: [String], joined: [String]) {
        var words: [String] = [], joined: [String] = []
        for part in plainDigits(normalized(text)).split(whereSeparator: \.isWhitespace) {
            // "Mum's" is one word, found by "mum", "mums" and "mum's"; "l'étagère" is two.
            let owned = part.hasSuffix("'s") || part.hasSuffix("’s")
            let pieces = (owned ? part.dropLast(2) + "s" : part).unicodeScalars.split { scalar in
                switch scalar.value {
                case 48...57, 65...90, 97...122: false
                case ..<128: true
                default: CharacterSet.punctuationCharacters.contains(scalar)
                }
            }.map(String.init)
            words += pieces
            if pieces.count > 1, part.contains("-") { joined.append(pieces.joined()) }
        }
        return (words, joined)
    }

    /// "٣" as "3", so a number is whole, and found, whichever digits it's written in.
    private static func plainDigits(_ text: String) -> String {
        guard text.unicodeScalars.contains(where: { !$0.isASCII && $0.properties.numericType == .decimal }) else { return text }
        return text.unicodeScalars.map { $0.properties.numericType == .decimal ? String(Int($0.properties.numericValue ?? 0)) : String($0) }.joined()
    }

    static func score(query: String, name: String, aliases: String, place: String, notes: String) -> Int? {
        score(Query(query), SearchText(name: name, aliases: aliases, place: place, notes: notes))
    }

    /// Nil when a word typed fits nowhere on the thing. The whole of what's typed, found in a name, always beats its words
    /// found here and there.
    private static func score(_ query: Query, _ text: SearchText) -> Int? {
        guard !query.isBlank else { return 0 }
        guard !query.words.isEmpty else { return nil }
        if text.name.bytes == query.exact { return 1000 }
        if text.aliases.has(query.exactAlias) { return 950 }
        if text.name.starts(with: query.opening) { return 900 }
        if text.name.has(query.phrase) { return 850 }
        if text.aliases.has(query.phrase) { return 800 }
        var total = 0
        for word in query.words {
            guard let points = points(word, text) else { return nil }
            total += points
        }
        return total * 7 / query.words.count
    }

    private static func points(_ word: Query.Word, _ text: SearchText) -> Int? {
        if text.name.has(word.whole) { return 100 }
        if text.aliases.has(word.whole) { return 90 }
        if text.name.has(word.start) { return 80 }
        if text.person.has(word.start) { return 75 }
        if text.place.has(word.whole) { return 70 }
        if text.around.has(word.whole) { return 60 }
        if text.home.has(word.start) { return 55 }
        if text.aliases.has(word.start) || text.place.has(word.start) || text.around.has(word.start) { return 50 }
        // Inside a longer word: "pack" in Backpack, "room" in Bathroom.
        if word.letters.count > 1, !word.hasDigit, text.name.has(word.letters) || text.aliases.has(word.letters) || text.place.has(word.letters) || text.around.has(word.letters) { return 40 }
        if let spelling = word.spelling, text.spelled.contains(where: { isOneSlip($0, spelling) }) { return 35 }
        if text.notes.has(word.start) { return 20 }
        return nil
    }

    /// The same word, or one letter wrong, missing, extra or swapped with the next.
    static func isOneSlip<Letter: Equatable>(_ a: [Letter], _ b: [Letter]) -> Bool {
        guard abs(a.count - b.count) <= 1 else { return false }
        let shorter = min(a.count, b.count)
        var at = 0
        while at < shorter, a[at] == b[at] { at += 1 }
        if a.count > b.count { return a[(at + 1)...].elementsEqual(b[at...]) }
        if b.count > a.count { return b[(at + 1)...].elementsEqual(a[at...]) }
        guard at < a.count else { return true }
        if a[(at + 1)...].elementsEqual(b[(at + 1)...]) { return true }
        return at + 1 < a.count && a[at] == b[at + 1] && a[at + 1] == b[at] && a[(at + 2)...].elementsEqual(b[(at + 2)...])
    }
}
