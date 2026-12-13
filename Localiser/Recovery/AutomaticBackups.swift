import Foundation

/// One backup file saved by `AutomaticBackups`, dated by its name.
struct SavedBackup: Identifiable, Equatable, Sendable {
    /// The backup's real name. For a placeholder this file isn't on the phone yet.
    let url: URL
    let date: Date
    /// iCloud Drive shows a file that isn't downloaded as a hidden `.name.icloud` stand-in.
    var isPlaceholder = false
    var id: URL { url }
    /// Kept on the phone itself, because iCloud Drive was off.
    var isLocal: Bool { url.deletingLastPathComponent().standardizedFileURL == AutomaticBackups.localFolder.standardizedFileURL }
    /// The file that is actually in the folder.
    var fileURL: URL { isPlaceholder ? AutomaticBackups.placeholderURL(for: url) : url }
}

/// A weekly copy of the notebook, free for everyone. It writes the same file "Back up everything" makes, to the app's
/// iCloud Drive folder, or to the phone when iCloud Drive is off, and keeps the newest five. An empty notebook is never
/// backed up, and after a sudden shrink the last full backup is kept as well. The folder, clock and file writer are
/// passed in so all of it can be tested without iCloud.
// @unchecked only because UserDefaults isn't marked Sendable; Apple documents it as safe from any thread, and every other property is Sendable.
struct AutomaticBackups: @unchecked Sendable {
    static let enabledKey = "automaticBackupsOn"
    static let lastKey = "automaticBackupLast"
    static let attemptKey = "automaticBackupAttempt"
    /// When the last automatic backup failed to save; cleared by the next one that works. Settings shows it (M64 audit).
    static let failedKey = "automaticBackupFailed"
    /// What the last automatic backup holds, in words. Settings shows it.
    static let contentsKey = "automaticBackupContents"
    /// Whether the last automatic backup is on the phone itself, because iCloud Drive was off. Settings says which.
    static let localKey = "automaticBackupIsLocal"
    /// The photos chosen under "Photos in your backups", which the automatic backups carry too.
    static let filesKey = "backupFileIDs"
    static let keep = 5
    static let interval: TimeInterval = 7 * 86_400
    /// A try that failed isn't repeated until the next day.
    static let retryGap: TimeInterval = 86_400
    static let container = "iCloud.dev.hereabouts.app"
    private static let prefix = "Hereabouts backup "

    enum Outcome { case skipped, wrote(URL), failed(Error) }

    var folder: URL
    var now: @Sendable () -> Date = { .now }
    var defaults: UserDefaults = .standard
    var write: @Sendable (Data, URL) throws -> Void = { try $0.write(to: $1, options: .atomic) }

    var enabled: Bool {
        get { defaults.object(forKey: Self.enabledKey) as? Bool ?? true }
        nonmutating set { defaults.set(newValue, forKey: Self.enabledKey) }
    }
    var lastBackup: Date? { date(forKey: Self.lastKey) }
    var lastFailure: Date? { date(forKey: Self.failedKey) }
    private func date(forKey key: String) -> Date? {
        let time = defaults.double(forKey: key)
        return time > 0 ? Date(timeIntervalSince1970: time) : nil
    }

    /// Due when a week has passed since the last backup, and never twice in a day.
    func isDue() -> Bool {
        let current = now()
        // A date ahead of the clock means the clock was wrong when it was stored, so it doesn't count.
        if let last = lastBackup, last <= current, current.timeIntervalSince(last) < Self.interval { return false }
        if let attempt = date(forKey: Self.attemptKey), attempt <= current, current.timeIntervalSince(attempt) < Self.retryGap { return false }
        return true
    }

    /// Writes a backup if the switch is on, one is due and there is something to back up. Older backups are only pruned
    /// once the new one has landed. The notebook is read here, on the main actor; encoding, writing and pruning happen
    /// on a background task. The attempt is marked before anything suspends, so a second call at launch finds it and skips.
    @MainActor func runIfDue(store: LocaliserStore) async -> Outcome {
        guard enabled, isDue() else { return .skipped }
        return await run(store: store)
    }

    /// Writes a backup now, whether or not one is due: "Back up now" in Settings.
    @MainActor func run(store: LocaliserStore) async -> Outcome {
        guard !Self.isEmpty(store) else { return .skipped }
        let current = now()
        defaults.set(current.timeIntervalSince1970, forKey: Self.attemptKey)
        let backup: LibraryBackup
        do { backup = try store.backup(attachmentIDs: Self.savedSelection(in: defaults)) } catch {
            defaults.set(current.timeIntervalSince1970, forKey: Self.failedKey)
            return .failed(error)
        }
        let maker = self
        return await Task.detached { maker.save(backup, at: current) }.value
    }

    /// Only homes, which every notebook has: nothing worth a backup, and nothing to push good backups out with.
    @MainActor static func isEmpty(_ store: LocaliserStore) -> Bool {
        store.items.isEmpty && store.places.isEmpty && store.kits.isEmpty && store.trips.isEmpty
    }

    private func save(_ backup: LibraryBackup, at current: Date) -> Outcome {
        do {
            let data = try backup.encoded()
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent(Self.fileName(for: current, tag: String(UUID().uuidString.prefix(Self.tagLength))))
            try Self.coordinate(writing: url, .forReplacing) { try write(data, $0) }
            defaults.set(current.timeIntervalSince1970, forKey: Self.lastKey)
            defaults.set(backup.contents, forKey: Self.contentsKey)
            defaults.set(folder.standardizedFileURL == Self.localFolder.standardizedFileURL, forKey: Self.localKey)
            defaults.removeObject(forKey: Self.failedKey)
            prune(after: backup, at: url)
            return .wrote(url)
        } catch {
            defaults.set(current.timeIntervalSince1970, forKey: Self.failedKey)
            return .failed(error)
        }
    }

    /// Keeps the one just written and the newest four others, and beyond them the fullest older one while it holds more than
    /// twice what the notebook does now. One dated over a day ahead was made while a clock was wrong, so it's the first to
    /// go: sorted by its date, it would push out every good one until that day came. Things are counted on their own as well
    /// as everything together, so losing most of them still counts when there are many places and years of history. The files
    /// themselves are compared, so good backups also outlast a reinstall, or a nearly empty notebook on another device that
    /// saves to the same folder. One that can't be read yet is left for another week.
    private func prune(after backup: LibraryBackup, at url: URL) {
        func size(_ file: LibraryBackup) -> [Int] { [file.records.count { $0.entity == "Belonging" }, file.records.count] }
        let written = size(backup), tomorrow = now().addingTimeInterval(86_400)
        let others = saved().filter { $0.url.lastPathComponent != url.lastPathComponent }
        let newestFirst = others.filter { $0.date <= tomorrow } + others.filter { $0.date > tomorrow }
        let older = newestFirst.dropFirst(Self.keep - 1).compactMap { old in (try? Self.read(old)).map { (old, size($0)) } }
        let fullest = written.indices.compactMap { by in older.filter { $0.1[by] > written[by] * 2 }.max { $0.1[by] < $1.1[by] }?.0 }
        for (old, _) in older where !fullest.contains(old) {
            try? Self.coordinate(writing: old.fileURL, .forDeleting) { try FileManager.default.removeItem(at: $0) }
        }
    }

    /// iCloud Drive files are changed through a file coordinator, so a sync in progress isn't cut across.
    private static func coordinate(writing url: URL, _ options: NSFileCoordinator.WritingOptions, _ body: (URL) throws -> Void) throws {
        var coordinationError: NSError?
        var result: Result<Void, Error> = .success(())
        NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: url, options: options, error: &coordinationError) { safe in
            result = Result { try body(safe) }
        }
        if let coordinationError { throw coordinationError }
        try result.get()
    }

    /// The backups in this folder, newest first.
    func saved() -> [SavedBackup] { Self.saved(in: folder) }
    static func saved(in folder: URL) -> [SavedBackup] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        var found: [String: SavedBackup] = [:]
        for name in names {
            guard let date = Self.date(fromFileName: name) else { continue }
            let placeholder = realName(ofPlaceholder: name)
            let real = placeholder ?? name
            // A downloaded file wins over its placeholder.
            if placeholder != nil, found[real] != nil { continue }
            found[real] = SavedBackup(url: folder.appendingPathComponent(real), date: date, isPlaceholder: placeholder != nil)
        }
        return found.values.sorted { $0.date > $1.date }
    }

    /// Reads a saved backup, with the same size limit as a file chosen by hand. A backup that is still in iCloud is
    /// downloaded first; the coordinated read waits for it. The read happens off the main thread.
    static func load(_ saved: SavedBackup) async throws -> LibraryBackup {
        try await Task.detached { try read(saved) }.value
    }
    private static func read(_ saved: SavedBackup) throws -> LibraryBackup {
        let downloading = LocaliserError.invalidBackup(String(localized: "This backup is still downloading from iCloud. Try again in a moment."))
        if saved.isPlaceholder { try? FileManager.default.startDownloadingUbiquitousItem(at: saved.url) }
        var coordinationError: NSError?
        var result: Result<Data, Error> = .failure(downloading)
        NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: saved.url, options: [], error: &coordinationError) { safe in
            result = Result {
                let size = try safe.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                guard size <= LibraryBackup.maximumBytes else { throw LocaliserError.invalidBackup(String(localized: "Choose a backup under 200 MB.")) }
                return try Data(contentsOf: safe)
            }
        }
        let data: Data
        do {
            if let coordinationError { throw coordinationError }
            data = try result.get()
        } catch let error as LocaliserError { throw error }
        catch { throw saved.isPlaceholder ? downloading : error }
        return try LibraryBackup.decoded(data)
    }

    // MARK: Names, so files sort by date

    private static var nameFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd'T'HHmmss'Z'"
        return formatter
    }
    /// A few letters after the time, so two phones saving to the same folder in the same second never replace each other's.
    private static let tagLength = 8
    static func fileName(for date: Date, tag: String = "") -> String { prefix + nameFormatter.string(from: date) + (tag.isEmpty ? "" : " " + tag) + ".json" }
    /// iCloud Drive's stand-in for a file that isn't downloaded: ".Hereabouts backup ….json.icloud".
    static func realName(ofPlaceholder name: String) -> String? {
        guard name.hasPrefix("."), name.hasSuffix(".icloud") else { return nil }
        return String(name.dropFirst().dropLast(".icloud".count))
    }
    static func placeholderURL(for url: URL) -> URL {
        url.deletingLastPathComponent().appendingPathComponent("." + url.lastPathComponent + ".icloud")
    }
    /// The date in a backup's name, whether it is the real file or its placeholder. Ones from before December 2026 have no tag.
    static func date(fromFileName rawName: String) -> Date? {
        let name = realName(ofPlaceholder: rawName) ?? rawName
        guard name.hasPrefix(prefix), name.hasSuffix(".json") else { return nil }
        let parts = name.dropFirst(prefix.count).dropLast(".json".count).split(separator: " ", omittingEmptySubsequences: false)
        guard let stamp = parts.first, parts.count == 1 || parts.count == 2 && parts[1].count == tagLength && parts[1].allSatisfy(\.isHexDigit) else { return nil }
        return nameFormatter.date(from: String(stamp))
    }

    // MARK: Photos chosen for backups

    static func savedSelection(in defaults: UserDefaults = .standard) -> Set<UUID> {
        Set((defaults.stringArray(forKey: filesKey) ?? []).compactMap(UUID.init(uuidString:)))
    }
    static func saveSelection(_ ids: Set<UUID>, in defaults: UserDefaults = .standard) {
        defaults.set(ids.map(\.uuidString).sorted(), forKey: filesKey)
    }

    // MARK: Where backups live

    /// The app's iCloud Drive folder, or the phone when iCloud Drive isn't available. Looking up the container can take a while.
    static func resolveFolder() async -> URL {
        let cloud = await Task.detached { cloudFolder() }.value
        return cloud ?? localFolder
    }
    /// Where this notebook's backups go. A test or demo one never writes beside the real one's.
    @MainActor static func folder(for store: LocaliserStore) async -> URL {
        store.isUserLibrary ? await resolveFolder() : FileManager.default.temporaryDirectory.appendingPathComponent("Backups")
    }
    static var localFolder: URL {
        URL.applicationSupportDirectory.appendingPathComponent("Backups", isDirectory: true)
    }
    private static func cloudFolder() -> URL? {
        FileManager.default.url(forUbiquityContainerIdentifier: container)?
            .appendingPathComponent("Documents", isDirectory: true).appendingPathComponent("Backups", isDirectory: true)
    }
    /// Saved backups from iCloud Drive and from the phone, newest first. A test or demo notebook only lists its own.
    @MainActor static func savedEverywhere(for store: LocaliserStore) async -> [SavedBackup] {
        guard store.isUserLibrary else { return saved(in: await folder(for: store)) }
        let cloud = await Task.detached { cloudFolder() }.value
        return ([cloud, localFolder].compactMap { $0 }.flatMap { saved(in: $0) }).sorted { $0.date > $1.date }
    }
}
