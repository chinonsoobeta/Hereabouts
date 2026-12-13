import CoreData

/// The widget, share sheet and controls run outside the app, so the notebook moves into a shared
/// App Group folder. Until the group exists (it needs the paid developer account) nothing calls `move`.
enum NotebookFile {
    enum Outcome: Equatable { case moved, alreadyThere, nothingToMove }

    static let movedKey = "notebookMovedToGroup"
    /// Read by the widget and share sheet to apply the free limits.
    static let proUnlockedKey = "proUnlocked"

    /// The App Group named by `HEREABOUTS_APP_GROUP`, or nil while it's empty (before enrolment).
    static var appGroup: String? {
        let name = (Bundle.main.object(forInfoDictionaryKey: "HereaboutsAppGroup") as? String)?.trimmingCharacters(in: .whitespaces) ?? ""
        return name.isEmpty || name.hasPrefix("$(") ? nil : name
    }

    static func sharedDefaults(group: String? = appGroup) -> UserDefaults? { group.flatMap(UserDefaults.init(suiteName:)) }

    /// Where the notebook lives in the group's folder, when there is a group and the phone grants it.
    static func groupStoreURL(group: String? = appGroup) -> URL? {
        guard let group, let folder = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else { return nil }
        return folder.appendingPathComponent("Library/Application Support/Localiser.sqlite")
    }

    /// The notebook to open. With an App Group, the first launch copies the notebook across and opens
    /// the copy; the launch after that removes the original. Without one, or if the copy fails, the
    /// notebook stays where it was.
    @MainActor static func location(legacy: URL, group: URL? = groupStoreURL(), defaults: UserDefaults = .standard) -> URL {
        guard let group else { return legacy }
        let files = FileManager.default
        if defaults.bool(forKey: movedKey) {
            // The copy is in use, so its counts may rightly differ from the original now. Only check it
            // still opens; if it's gone or damaged, go back to the original and keep it.
            guard files.fileExists(atPath: group.path), opens(group) else {
                let original = files.fileExists(atPath: legacy.path)
                // A missing copy means edits now go to the original. Clear the flag so a stale copy that
                // turns up later is replaced from the original, not trusted. A damaged copy keeps the flag.
                if original, !files.fileExists(atPath: group.path) { defaults.removeObject(forKey: movedKey) }
                return original ? legacy : group
            }
            try? removeOriginal(at: legacy)
            return group
        }
        // Without the flag, a copy already there is left from a move that failed before it was used.
        if files.fileExists(atPath: group.path), files.fileExists(atPath: legacy.path) { removeFiles(at: group) }
        do {
            switch try move(from: legacy, to: group) {
            case .moved, .alreadyThere, .nothingToMove: defaults.set(true, forKey: movedKey); return group
            }
        } catch { return legacy }
    }

    enum MoveError: LocalizedError {
        case countsDiffer(String)
        var errorDescription: String? {
            switch self { case .countsDiffer(let entity): String(localized: "Some \(entity) entries were missing from the copy. Your original notebook was kept.") }
        }
    }

    /// Copies the notebook at `source` to `destination`, photos kept outside the database included, and
    /// checks every kind of record arrived. The original stays put until `removeOriginal` is called on a
    /// later launch. Calling it again once the copy exists does nothing.
    @MainActor static func move(from source: URL, to destination: URL) throws -> Outcome {
        let files = FileManager.default
        if files.fileExists(atPath: destination.path) { return .alreadyThere }
        guard files.fileExists(atPath: source.path) else { return .nothingToMove }
        guard let model = LocaliserModel.shared else { throw LocaliserError.schemaUnavailable }
        // Opening the original first brings it up to the current model, so both sides count the same way.
        let before = try counts(at: source, model: model)
        try files.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
        try coordinator.replacePersistentStore(at: destination, destinationOptions: options, withPersistentStoreFrom: source, sourceOptions: options, type: .sqlite)
        let after = try counts(at: destination, model: model)
        if let missing = before.keys.sorted().first(where: { before[$0] != after[$0] }) {
            try? coordinator.destroyPersistentStore(at: destination, type: .sqlite, options: options)
            throw MoveError.countsDiffer(missing)
        }
        return .moved
    }

    /// Whether the notebook at `url` opens and can be read.
    @MainActor private static func opens(_ url: URL) -> Bool {
        guard let model = LocaliserModel.shared else { return false }
        return (try? counts(at: url, model: model)) != nil
    }

    /// Deletes a notebook's files and its photo folder without opening it, so a damaged copy goes too.
    private static func removeFiles(at url: URL) {
        let name = url.deletingPathExtension().lastPathComponent
        let folder = url.deletingLastPathComponent()
        for leftover in [url.path, url.path + "-wal", url.path + "-shm", folder.appendingPathComponent(".\(name)_SUPPORT").path] {
            try? FileManager.default.removeItem(atPath: leftover)
        }
    }

    /// On the launch after a move, once the copy has opened, the original goes.
    @MainActor static func removeOriginal(at source: URL) throws {
        guard FileManager.default.fileExists(atPath: source.path), let model = LocaliserModel.shared else { return }
        try NSPersistentStoreCoordinator(managedObjectModel: model).destroyPersistentStore(at: source, type: .sqlite, options: options)
        // Destroying empties the database but leaves its files, and the folder of photos beside it.
        removeFiles(at: source)
    }

    private static var options: [String: NSObject] {
        [NSPersistentHistoryTrackingKey: true as NSNumber,
         NSMigratePersistentStoresAutomaticallyOption: true as NSNumber,
         NSInferMappingModelAutomaticallyOption: true as NSNumber]
    }

    /// Records of each kind, plus the photos and scans stored with them.
    private static func counts(at url: URL, model: NSManagedObjectModel) throws -> [String: Int] {
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
        let store = try coordinator.addPersistentStore(type: .sqlite, at: url, options: options)
        defer { try? coordinator.remove(store) }
        let entityNames = model.entities.compactMap(\.name)
        let context = NSManagedObjectContext(.privateQueue)
        context.persistentStoreCoordinator = coordinator
        return try context.performAndWait {
            var result: [String: Int] = [:]
            for name in entityNames {
                result[name] = try context.count(for: NSFetchRequest<NSManagedObject>(entityName: name))
            }
            let photos = NSFetchRequest<NSManagedObject>(entityName: "Belonging"); photos.predicate = NSPredicate(format: "photo != nil")
            result["photo"] = try context.count(for: photos)
            let scans = NSFetchRequest<NSManagedObject>(entityName: "ScanRecord"); scans.predicate = NSPredicate(format: "data != nil")
            result["scan"] = try context.count(for: scans)
            return result
        }
    }
}

/// Each part of Hereabouts that reads the notebook (the app, and later the widget and share sheet)
/// remembers how far through the change history it has read. History is only trimmed behind all of them.
struct HistoryLedger {
    var defaults: UserDefaults = .standard
    private static let datesKey = "historyReadDates"
    private static func tokenKey(_ reader: String) -> String { "historyToken.\(reader)" }

    func token(for reader: String) -> NSPersistentHistoryToken? {
        defaults.data(forKey: Self.tokenKey(reader)).flatMap { try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSPersistentHistoryToken.self, from: $0) }
    }

    func record(_ token: NSPersistentHistoryToken, at date: Date, for reader: String) {
        if let data = try? NSKeyedArchiver.archivedData(withRootObject: token, requiringSecureCoding: true) { defaults.set(data, forKey: Self.tokenKey(reader)) }
        var dates = defaults.dictionary(forKey: Self.datesKey) as? [String: Date] ?? [:]
        dates[reader] = date
        defaults.set(dates, forKey: Self.datesKey)
    }

    /// Drops a reader's saved place, so its next read starts from the beginning.
    func forget(_ reader: String) {
        defaults.removeObject(forKey: Self.tokenKey(reader))
        var dates = defaults.dictionary(forKey: Self.datesKey) as? [String: Date] ?? [:]
        dates[reader] = nil
        defaults.set(dates, forKey: Self.datesKey)
    }

    /// The point every reader has reached, or nil before any has read.
    var everyoneRead: Date? { (defaults.dictionary(forKey: Self.datesKey) as? [String: Date])?.values.min() }
}

@MainActor extension LocaliserStore {
    /// Brings in what another process (the widget, the share sheet) saved to the notebook since this
    /// reader last looked. Returns how many outside changes arrived.
    @discardableResult func mergeOutsideChanges(reader: String = LocaliserStore.appAuthor, ledger: HistoryLedger = HistoryLedger()) throws -> Int {
        let saved = ledger.token(for: reader)
        let transactions: [NSPersistentHistoryTransaction]
        do { transactions = try history(after: saved) }
        catch where saved != nil {
            // The saved place is from another notebook file, or that stretch of history was trimmed. Read it all again.
            ledger.forget(reader)
            transactions = try history(after: nil)
        }
        guard let last = transactions.last else { return 0 }
        let outside = transactions.filter { $0.author != reader }
        for transaction in outside { context.mergeChanges(fromContextDidSave: transaction.objectIDNotification()) }
        ledger.record(last.token, at: last.timestamp, for: reader)
        // What another process changed may be the very things Undo would put back, so the chance to undo ends here.
        if !outside.isEmpty { forgetUndo(); try refresh() }
        return outside.count
    }

    private func history(after token: NSPersistentHistoryToken?) throws -> [NSPersistentHistoryTransaction] {
        let request = NSPersistentHistoryChangeRequest.fetchHistory(after: token)
        request.resultType = .transactionsAndChanges
        return (try context.execute(request) as? NSPersistentHistoryResult)?.result as? [NSPersistentHistoryTransaction] ?? []
    }

    /// Brings what's on screen up to date. If that fails the screen keeps what it had, and Settings says so
    /// in the app's own words.
    func catchUp(mergingOutside: Bool = false, ledger: HistoryLedger = HistoryLedger()) {
        do {
            if mergingOutside { try mergeOutsideChanges(ledger: ledger) }
            try refresh()
        } catch { isStale = true }
    }

    /// The trim cutoff: a week back, but never past a reader that hasn't caught up.
    static func historyCutoff(now: Date = .now, ledger: HistoryLedger = HistoryLedger()) -> Date {
        let week = Calendar.current.date(byAdding: .day, value: -7, to: now) ?? now
        return min(week, ledger.everyoneRead ?? week)
    }
}
