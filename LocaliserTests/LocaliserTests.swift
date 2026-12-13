import XCTest
import CoreData
import UIKit
import PDFKit
import SQLite3
import StoreKit
import StoreKitTest
import UserNotifications
@testable import Localiser

@MainActor
final class LocaliserTests: XCTestCase {
    func testLifetimePurchaseRestoreRefundAndCreationLimitsPreserveLibrary() async throws {
        if #unavailable(iOS 27) { throw XCTSkip("iOS 26.5's local StoreKit test service rejects configuration (SKInternalErrorDomain 3). Verify this test on iOS 27; signed-device sandbox purchase testing remains required.") }
        let file = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "Localiser", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: file)
        session.resetToDefaultState(); session.disableDialogs = true; session.clearTransactions()
        defer { session.clearTransactions(); session.resetToDefaultState() }
        let pro = ProAccess()
        let changes = Task { await pro.observeTransactions() }
        defer { changes.cancel() }
        await pro.refresh(); await pro.loadProduct()
        let product = try XCTUnwrap(pro.product, "StoreKit did not load the local test product; do not enter an Apple account.")
        XCTAssertEqual(product.id, ProPlan.lifetime.productID, "Unlimited is the one thing for sale")
        XCTAssertEqual(product.type, .nonConsumable)
        XCTAssertFalse(pro.unlocked)
        XCTAssertEqual(CreationKind.item.freeLimit, 25)
        XCTAssertTrue(pro.allows(.item, count: 24)); XCTAssertFalse(pro.allows(.item, count: 25))
        XCTAssertTrue(pro.allows(.home, count: 1)); XCTAssertFalse(pro.allows(.home, count: 2))
        XCTAssertTrue(pro.allows(.kit, count: 0)); XCTAssertFalse(pro.allows(.kit, count: 1))
        let store = try LocaliserStore(inMemory: true)
        let item = try store.addItem(name: "Keep after refund")
        await pro.purchase()
        XCTAssertTrue(pro.unlocked, pro.message ?? "No purchase message")
        XCTAssertEqual(pro.message, "You have Hereabouts Unlimited.")
        XCTAssertEqual(pro.standing?.plan, .lifetime)
        XCTAssertTrue(pro.allows(.item, count: 500))
        let restored = ProAccess()
        await restored.restorePurchases()
        XCTAssertTrue(restored.unlocked, restored.message ?? "No restore message")
        let transaction = try XCTUnwrap(session.allTransactions().first)
        try session.refundTransaction(identifier: transaction.identifier)
        for _ in 0..<50 {
            if !pro.unlocked { break }
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertFalse(pro.unlocked)
        XCTAssertEqual(store.items.first?.id, item.id)
        XCTAssertTrue(store.inventoryCSV().contains(item.name))
        XCTAssertEqual(try store.backup().records.filter { $0.entity != "Home" }.count, 1)
        try store.editItem(item, name: "Editable after refund", place: nil, notes: "", aliases: "", photo: nil)
        XCTAssertEqual(item.name, "Editable after refund")
    }

    func testCanceledFailedAndPendingPurchasesDoNotUnlock() async throws {
        if #unavailable(iOS 27) { throw XCTSkip("iOS 26.5's local StoreKit test service rejects configuration (SKInternalErrorDomain 3). Verify this test on iOS 27; signed-device sandbox purchase testing remains required.") }
        let file = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "Localiser", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: file)
        session.resetToDefaultState(); session.disableDialogs = true; session.clearTransactions()
        defer { session.clearTransactions(); session.resetToDefaultState() }
        let pro = ProAccess()
        // Until the App Store answers, the Unlimited screen shows a spinner rather than "Unlimited isn't available".
        XCTAssertFalse(pro.productChecked)
        await pro.loadProduct()
        XCTAssertTrue(pro.productChecked)
        _ = try XCTUnwrap(pro.product, "StoreKit did not load the local test product; do not enter an Apple account.")
        try await session.setSimulatedError(.generic(.userCancelled), forAPI: .purchase)
        await pro.purchase()
        XCTAssertFalse(pro.unlocked); XCTAssertFalse(pro.busy); XCTAssertNotNil(pro.message)
        try await session.setSimulatedError(.generic(.networkError(URLError(.notConnectedToInternet))), forAPI: .purchase)
        await pro.purchase()
        XCTAssertFalse(pro.unlocked); XCTAssertFalse(pro.busy); XCTAssertNotNil(pro.message)
        try await session.setSimulatedError(nil, forAPI: .purchase)
        session.askToBuyEnabled = true
        await pro.purchase()
        XCTAssertFalse(pro.unlocked)
        XCTAssertEqual(pro.message, "Waiting for approval. You can keep using the free notebook.")
    }

    func testBackupRoundTripPreservesFilesDatesHistoryAndPacking() throws {
        let source = try LocaliserStore(inMemory: true)
        let room = try source.addPlace(name: "Bedroom")
        let drawer = try source.addPlace(name: "Drawer", parent: room)
        let item = try source.addItem(name: "Passport", place: room, notes: "Travel", aliases: "ID", photo: Data([1, 2]))
        try source.move(item, to: drawer)
        let day = try XCTUnwrap(CalendarDay(stored: "2028-07-14"))
        try source.setDeadline(item: item, kind: .askBack, day: day, source: "Confirmed", leadDays: 180, hour: 9, enabled: true, confirmed: true)
        let kit = try source.addKit(name: "Travel")
        try source.setKitEntry(kit: kit, name: "", item: item, unit: 1, perNight: false, condition: .always)
        let trip = try source.addTrip(TripDetails(name: "Trip", start: day, end: day), kit: kit)
        try source.pack(try XCTUnwrap(trip.entries.first), count: 1)
        try source.checkTask(try XCTUnwrap(trip.tasks.first), checked: true)
        let file = try LibraryBackup.decoded(source.backup(attachmentIDs: [item.id]).encoded())
        XCTAssertEqual(Set(file.records.map(\.entity)).count, 11)
        let restored = try LocaliserStore(inMemory: true)
        try restored.restore(file)
        XCTAssertEqual(restored.items.first?.id, item.id)
        XCTAssertEqual(restored.items.first?.place?.path, "Bedroom › Drawer")
        XCTAssertEqual(restored.items.first?.photo, Data([1, 2]))
        XCTAssertEqual(restored.items.first?.movements.count, 1)
        XCTAssertEqual(restored.deadlines.first?.dayString, day.stored)
        XCTAssertEqual(restored.trips.first?.entries.first?.packedCount, 1)
        XCTAssertEqual(restored.trips.first?.tasks.filter(\.checked).count, 1)
        XCTAssertEqual(restored.items.first?.packedTrips.first?.id, trip.id)
        XCTAssertFalse(restored.container is NSPersistentCloudKitContainer)
        let dateOnly = try source.backup()
        XCTAssertFalse(dateOnly.records.contains { $0.attributes.values.contains { if case .data = $0 { true } else { false } } })
        try restored.resetLibrary()
        XCTAssertEqual(try restored.backup().records.map(\.entity), ["Home"], "Erasing leaves one empty home")
        try restored.restore(dateOnly)
        XCTAssertNil(restored.items.first?.photo)
    }

    func testMalformedBackupsRejectBeforeMutationAndDoNotOverwrite() throws {
        let source = try LocaliserStore(inMemory: true)
        let parent = try source.addPlace(name: "Room")
        let child = try source.addPlace(name: "Drawer", parent: parent)
        try source.addItem(name: "Keys", place: child)
        let good = try source.backup()
        let target = try LocaliserStore(inMemory: true)
        var bad = good
        bad.records.append(good.records[0])
        XCTAssertThrowsError(try target.restore(bad))
        XCTAssertTrue(try target.backup().records.filter { $0.entity != "Home" }.isEmpty)
        bad = good
        let index = try XCTUnwrap(bad.records.firstIndex { $0.entity == "Belonging" })
        bad.records[index].relationships["place"] = [UUID()]
        XCTAssertThrowsError(try target.restore(bad))
        XCTAssertTrue(target.items.isEmpty)
        bad = good
        let p = try XCTUnwrap(bad.records.firstIndex { $0.id == parent.id })
        let c = try XCTUnwrap(bad.records.firstIndex { $0.id == child.id })
        bad.records[p].relationships["parent"] = [child.id]
        bad.records[c].relationships["children"] = [parent.id]
        XCTAssertThrowsError(try target.restore(bad))
        XCTAssertTrue(target.places.isEmpty)
        bad = good; bad.records[index].attributes["name"] = .integer(42)
        XCTAssertThrowsError(try target.restore(bad))
        bad = good; bad.version = LibraryBackup.currentVersion + 1
        XCTAssertThrowsError(try target.restore(bad))
        XCTAssertThrowsError(try LibraryBackup.decoded(Data("broken".utf8))) { XCTAssertEqual($0 as? LocaliserError, .invalidBackup(LibraryBackup.notABackup)) }
        XCTAssertThrowsError(try LibraryBackup.decoded(Data(#"{"version":99,"records":[{"future":true}]}"#.utf8))) { XCTAssertEqual($0 as? LocaliserError, .invalidBackup(LibraryBackup.newerVersion)) }
        XCTAssertThrowsError(try LibraryBackup.decoded(good.encoded().prefix(200))) { XCTAssertEqual($0 as? LocaliserError, .invalidBackup(LibraryBackup.damaged)) }
        bad = good; bad.version = LibraryBackup.currentVersion + 1
        XCTAssertThrowsError(try target.restore(bad)) { XCTAssertEqual($0 as? LocaliserError, .invalidBackup(LibraryBackup.newerVersion)) }
        let existing = try target.addItem(name: "Keep me")
        XCTAssertThrowsError(try target.restore(good)) { XCTAssertEqual($0 as? LocaliserError, .libraryNotEmpty) }
        XCTAssertEqual(target.items.map(\.id), [existing.id])
        // Erase and restore is all or nothing: a bad file leaves the current library untouched.
        XCTAssertThrowsError(try target.restore(bad, replacingExisting: true))
        XCTAssertEqual(target.items.map(\.id), [existing.id])
        try target.restore(good, replacingExisting: true)
        XCTAssertEqual(target.items.map(\.name), ["Keys"])
        XCTAssertEqual(target.items.first?.place?.path, "Room › Drawer")
    }

    func testBackupsFromBeforeV5StillRestore() throws {
        let source = try LocaliserStore(inMemory: true)
        let kit = try source.addKit(name: "Weekend")
        try source.setKitEntry(kit: kit, name: "Socks", item: nil, unit: 1, perNight: true, condition: .always)
        var file = try source.backup()
        for index in file.records.indices { for key in LocaliserStore.laterFields { file.records[index].attributes[key] = nil } }
        let target = try LocaliserStore(inMemory: true)
        try target.restore(file)
        let entry = try XCTUnwrap(target.kits.first?.entries.first)
        XCTAssertTrue(entry.perNight); XCTAssertFalse(entry.perDay); XCTAssertFalse(entry.unlinked)
    }

    func testFreeTierCountsActiveItems() throws {
        let store = try LocaliserStore(inMemory: true)
        try store.addItem(name: "Drill")
        let old = try store.addItem(name: "Old phone")
        try store.setArchived(old, true)
        XCTAssertEqual(store.activeItemCount, 1)
    }

    func testTextLimitsAndDuplicatePlaceWarning() throws {
        let store = try LocaliserStore(inMemory: true)
        XCTAssertThrowsError(try store.addItem(name: String(repeating: "a", count: 121)))
        XCTAssertNoThrow(try store.addItem(name: String(repeating: "a", count: 120)))
        XCTAssertThrowsError(try store.addItem(name: "Notes", notes: String(repeating: "n", count: 5_001)))
        XCTAssertThrowsError(try store.addItem(name: "Aliases", aliases: String(repeating: "x", count: 1_001)))
        XCTAssertEqual(store.items.count, 1)
        let garage = try store.addPlace(name: "Garage")
        XCTAssertEqual(store.duplicatePlace(named: " garage ", parent: nil), garage)
        XCTAssertNil(store.duplicatePlace(named: "Garage", parent: garage))
        XCTAssertNil(store.duplicatePlace(named: "Garage", parent: nil, excluding: garage))
    }

    func testDeletingAnItemCanBeUndone() throws {
        let store = try LocaliserStore(inMemory: true)
        let drawer = try store.addPlace(name: "Drawer")
        let item = try store.addItem(name: "Passport", place: drawer)
        let id = item.id
        try store.move(item, to: nil)
        try store.setDeadline(item: item, kind: .askBack, day: XCTUnwrap(CalendarDay(stored: "2030-01-01")), source: "", leadDays: 0, hour: 9, enabled: true, confirmed: true)
        let kit = try store.addKit(name: "Travel")
        try store.setKitEntry(kit: kit, name: "", item: item, unit: 1, perNight: false, condition: .always)
        try store.deleteItem(item)
        XCTAssertEqual(store.undoable?.kind, .deleted("Passport"))
        XCTAssertTrue(store.items.isEmpty)
        XCTAssertEqual(kit.entries.first?.unlinked, true)
        try store.undoLastChange()
        XCTAssertNil(store.undoable)
        let back = try XCTUnwrap(store.items.first)
        XCTAssertEqual(back.id, id)
        XCTAssertEqual(back.deadlines.count, 1); XCTAssertEqual(back.movements.count, 1)
        XCTAssertEqual(kit.entries.first?.item, back); XCTAssertEqual(kit.entries.first?.unlinked, false)
        // Any other change closes the undo window.
        try store.deleteItem(back)
        try store.addPlace(name: "Shelf")
        XCTAssertNil(store.undoable)
        try store.undoLastChange()
        XCTAssertTrue(store.items.isEmpty)
        // A fresh store reading the same data agrees.
        XCTAssertEqual(try store.context.count(for: NSFetchRequest<NSFetchRequestResult>(entityName: "Belonging")), 0)
    }

    // MARK: When the file fails partway

    /// A notebook on disk, and a second way into its file, so a test can make one step of a change fail.
    private func breakableNotebook() throws -> (store: LocaliserStore, run: @Sendable (String) throws -> Void) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("Notebook.sqlite")
        return (try LocaliserStore(url: url), { sql in
            struct Refused: Error { let why: String }
            var file: OpaquePointer?
            defer { sqlite3_close(file) }
            guard sqlite3_open(url.path, &file) == SQLITE_OK, sqlite3_busy_timeout(file, 5000) == SQLITE_OK,
                  sqlite3_exec(file, sql, nil, nil, nil) == SQLITE_OK else { throw Refused(why: String(cString: sqlite3_errmsg(file))) }
        })
    }
    /// Adding a row to this table fails from now on, because it also asks for a table that isn't there.
    private static func refusing(_ table: String) -> String { "CREATE TRIGGER refuse BEFORE INSERT ON \(table) BEGIN INSERT INTO nowhere VALUES (1); END" }

    func testAnEraseThatCantFinishErasesNothing() throws {
        let (store, run) = try breakableNotebook()
        try store.addHome(name: "The boat")
        try store.addItem(name: "Rope", place: try store.addPlace(name: "Locker"))
        try run(Self.refusing("ZHOME"))
        XCTAssertThrowsError(try store.resetLibrary())
        XCTAssertEqual(store.items.map(\.name), ["Rope"], "Saying it didn't work has to mean nothing went")
        XCTAssertEqual(store.homes.count, 2); XCTAssertEqual(store.places.count, 1)
        XCTAssertFalse(store.context.hasChanges, "Nothing is left waiting for the next save")
        XCTAssertEqual(try store.context.count(for: NSFetchRequest<NSFetchRequestResult>(entityName: "Belonging")), 1)
        XCTAssertEqual(store.currentHome?.name, "The boat"); XCTAssertEqual(UserDefaults.standard.string(forKey: Home.nameKey), "The boat")
        try run("DROP TRIGGER refuse")
        try store.resetLibrary()
        XCTAssertTrue(store.items.isEmpty); XCTAssertEqual(store.homes.count, 1)
    }

    /// When a restore can't be saved and the notebook can't be read again either, what was there before is still what's shown.
    func testARestoreThatFailsTwiceKeepsTheHomesItHad() throws {
        let source = try LocaliserStore(inMemory: true)
        try source.addItem(name: "Kettle")
        let (store, run) = try breakableNotebook()
        try store.renameHome(XCTUnwrap(store.currentHome), to: "The flat")
        try store.addItem(name: "Rope")
        let before = try XCTUnwrap(store.currentHome)
        nonisolated(unsafe) var refused: Error?
        let token = NotificationCenter.default.addObserver(forName: .NSManagedObjectContextWillSave, object: store.context, queue: nil) { _ in
            do { try run("ALTER TABLE ZBELONGING RENAME TO ZAWAY") } catch { refused = error }
        }
        defer { NotificationCenter.default.removeObserver(token) }
        XCTAssertThrowsError(try store.restore(source.backup(), replacingExisting: true))
        XCTAssertNil(refused)
        XCTAssertEqual(store.homes, [before])
        XCTAssertNotNil(store.homes.first?.managedObjectContext, "A home that was never saved isn't one to show")
        XCTAssertEqual(store.currentHome?.name, "The flat")
    }

    /// Saved, but not read back: what was made private or deleted still has to leave Spotlight, reminders and the lists.
    func testAFailedReadAfterSavingStillPassesTheChangeOn() throws {
        let (store, run) = try breakableNotebook()
        let passport = try store.addItem(name: "Passport"), ring = try store.addItem(name: "Ring"), kettle = try store.addItem(name: "Kettle")
        nonisolated(unsafe) var refused: Error?
        func failingToRead(_ change: () throws -> Void) rethrows {
            let token = NotificationCenter.default.addObserver(forName: .NSManagedObjectContextDidSave, object: store.context, queue: nil) { _ in
                do { try run("ALTER TABLE ZKIT RENAME TO ZAWAY") } catch { refused = error }
            }
            defer { NotificationCenter.default.removeObserver(token) }
            try change()
        }
        var before = store.revision
        try failingToRead { try store.editItem(passport, name: "Passport", place: nil, notes: "", aliases: "", photo: nil, isPrivate: true) }
        XCTAssertNil(refused); XCTAssertTrue(store.isStale, "Settings says so")
        XCTAssertGreaterThan(store.revision, before, "Spotlight, reminders and the screens follow this")
        XCTAssertEqual(Set(Spotlight.indexable(store.items).map(\.id)), [ring.id, kettle.id])

        func found(_ query: String, archived: Bool = false) -> [String] { ItemSearch.results(query: query, entries: store.searchIndex, archived: archived).map(\.name) }
        try run("ALTER TABLE ZAWAY RENAME TO ZKIT")
        try failingToRead { try store.editItem(passport, name: "Travel documents", place: nil, notes: "", aliases: "", photo: nil) }
        XCTAssertEqual(found("travel documents"), ["Travel documents"], "Search has the new name"); XCTAssertEqual(found("passport"), [], "and not the old one")
        try run("ALTER TABLE ZAWAY RENAME TO ZKIT")
        try failingToRead { try store.setArchived(passport, true) }
        XCTAssertEqual(found("travel documents"), []); XCTAssertEqual(found("travel documents", archived: true), ["Travel documents"])

        try run("ALTER TABLE ZAWAY RENAME TO ZKIT")
        before = store.revision
        try failingToRead { try store.deleteItem(ring) }
        XCTAssertGreaterThan(store.revision, before)
        XCTAssertEqual(Set(store.items.map(\.name)), ["Travel documents", "Kettle"])
        XCTAssertEqual(ItemSearch.results(query: "ring", entries: store.searchIndex, archived: false), [])

        try run("ALTER TABLE ZAWAY RENAME TO ZKIT")
        try store.confirm(kettle)
        XCTAssertFalse(store.isStale, "Read back again, so there's nothing left to say")

        let backup = try store.backup()
        let original = try XCTUnwrap(store.currentHome).name
        try store.addHome(name: "Other home")
        try failingToRead { try store.restore(backup, replacingExisting: true) }
        XCTAssertNil(refused); XCTAssertTrue(store.isStale)
        XCTAssertEqual(store.currentHome?.name, original)
        XCTAssertEqual(Home.name, original)
        try run("ALTER TABLE ZAWAY RENAME TO ZKIT")
        try failingToRead { try store.resetLibrary() }
        XCTAssertNil(refused); XCTAssertTrue(store.isStale)
        XCTAssertEqual(store.currentHome?.name, Home.defaultName)
        try run("ALTER TABLE ZAWAY RENAME TO ZKIT")
    }

    func testAnUndoThatCantBeSavedLeavesTheDeletionStanding() throws {
        let (store, run) = try breakableNotebook()
        let passport = try store.addItem(name: "Passport")
        try store.addItem(name: "Kettle")
        try store.deleteItem(passport)
        try run(Self.refusing("ZBELONGING"))
        XCTAssertThrowsError(try store.undoLastChange())
        XCTAssertNil(store.undoable)
        XCTAssertEqual(UndoToast.stillSo(.deleted("Passport")), "\u{201C}Passport\u{201D} is still deleted.")
        XCTAssertEqual(UndoToast.stillSo(.moved(3, to: "Garage")), "The move still stands.")
        XCTAssertEqual(store.items.map(\.name), ["Kettle"])
        XCTAssertFalse(store.context.hasChanges)
    }

    func testNotificationTappedBeforeLibraryOpensIsReplayed() throws {
        let store = try LocaliserStore(inMemory: true)
        let item = try store.addItem(name: "Headphones")
        let deadline = try XCTUnwrap(store.lend(item, to: "Sam", askBackOn: XCTUnwrap(CalendarDay(.now).adding(days: 5))))
        let previous = UNUserNotificationCenter.current().delegate
        defer { UNUserNotificationCenter.current().delegate = previous }
        let service = ReminderService()
        service.handle(id: deadline.id, action: UNNotificationDefaultActionIdentifier)
        XCTAssertEqual(service.pendingActions.count, 1)
        XCTAssertNil(store.openedItem)
        service.store = store
        XCTAssertTrue(service.pendingActions.isEmpty)
        XCTAssertEqual(store.openedItem, item.id, "Tapping an ask-back reminder opens the thing")
    }

    /// The one beta crash (build 4, 12 November): tapping a reminder opened Hereabouts, and the async delegate method
    /// told iOS it was done from a background thread, so UIKit aborted. The delegate takes completion handlers and
    /// calls them from the main actor, and what a tap says is read into a value before it crosses over.
    func testATappedNotificationIsHandledAndFinishedOnTheMainThread() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let source = try String(contentsOf: root.appendingPathComponent("Localiser/Dates/ReminderService.swift"), encoding: .utf8)
        XCTAssertFalse(source.contains("didReceive response: UNNotificationResponse) async"), "No async didReceive")
        XCTAssertFalse(source.contains("willPresent notification: UNNotification) async"), "No async willPresent")
        XCTAssertEqual(source.components(separatedBy: "withCompletionHandler completionHandler").count - 1, 2)

        let store = try LocaliserStore(inMemory: true)
        let item = try store.addItem(name: "Cordless drill")
        let deadline = try XCTUnwrap(store.lend(item, to: "Sam", askBackOn: XCTUnwrap(CalendarDay(.now).adding(days: 5))))
        let previous = UNUserNotificationCenter.current().delegate
        defer { UNUserNotificationCenter.current().delegate = previous }
        let service = ReminderService()
        service.store = store
        service.receive(ReminderService.Tap(userInfo: ["deadlineID": deadline.id.uuidString], action: UNNotificationDefaultActionIdentifier))
        XCTAssertEqual(store.openedItem, item.id)
        service.receive(ReminderService.Tap(userInfo: ["ritual": "recap"], action: UNNotificationDefaultActionIdentifier))
        XCTAssertEqual(service.openedRitual, "recap")
        // "Leaving tomorrow" says which trip. One set by an earlier version doesn't.
        let trip = UUID()
        service.receive(ReminderService.Tap(userInfo: ReminderService.info("trip", trip: trip), action: UNNotificationDefaultActionIdentifier))
        XCTAssertEqual(service.openedRitual, "trip")
        XCTAssertEqual(service.openedTrip, trip)
        service.receive(ReminderService.Tap(userInfo: ["ritual": "trip"], action: UNNotificationDefaultActionIdentifier))
        XCTAssertNil(service.openedTrip)
        store.openedItem = nil
        service.receive(ReminderService.Tap(userInfo: ["deadlineID": "not a uuid"], action: UNNotificationDefaultActionIdentifier))
        XCTAssertNil(store.openedItem)
    }

    /// "Text them" on the reminder opens the thing and the note to send (owner, 12 Nov). Tapping the reminder itself opens only the thing.
    func testTextThemOnAReminderOpensTheThingAndTheNote() throws {
        let store = try LocaliserStore(inMemory: true)
        let item = try store.addItem(name: "Cordless drill")
        let deadline = try XCTUnwrap(store.lend(item, to: "Sam", askBackOn: XCTUnwrap(CalendarDay(.now).adding(days: 5))))
        let previous = UNUserNotificationCenter.current().delegate
        defer { UNUserNotificationCenter.current().delegate = previous }
        let service = ReminderService()
        service.handle(id: deadline.id, action: ReminderService.textAction)
        XCTAssertNil(store.textRequest, "Waits for the notebook, like any other action")
        service.store = store
        XCTAssertEqual(store.openedItem, item.id)
        XCTAssertEqual(store.textRequest, item.id, "Text them opens the note as well as the thing")
        store.openedItem = nil; store.textRequest = nil
        service.handle(id: deadline.id, action: UNNotificationDefaultActionIdentifier)
        XCTAssertEqual(store.openedItem, item.id)
        XCTAssertNil(store.textRequest, "Tapping the reminder itself opens only the thing")
        store.openedItem = nil
        service.handle(id: deadline.id, action: UNNotificationDismissActionIdentifier)
        XCTAssertNil(store.openedItem, "Dismissing it does nothing")
        XCTAssertNil(store.textRequest)
    }

    /// Text them opens the app, so it asks for the phone to be unlocked, and nothing is sent from the Lock Screen. It's back
    /// and Ask again next week answer without opening Hereabouts, but only once the phone is unlocked (Dec 2026).
    func testAskBackRemindersOfferTheirButtons() throws {
        let category = ReminderService.askBackCategory(texting: true)
        XCTAssertEqual(category.identifier, ReminderService.askBackCategoryID)
        XCTAssertEqual(category.actions.map(\.identifier), [ReminderService.textAction, ReminderService.backAction, ReminderService.laterAction])
        XCTAssertEqual(category.actions.map(\.title), ["Text them", "It's back", "Ask again next week"])
        let text = try XCTUnwrap(category.actions.first)
        XCTAssertTrue(text.options.contains(.foreground), "It opens Hereabouts, where the note is written")
        for action in category.actions {
            XCTAssertFalse(action.options.contains(.destructive))
            XCTAssertTrue(action.options.contains(.foreground) || action.options.contains(.authenticationRequired), "\(action.title) needs the phone unlocked")
        }
        XCTAssertEqual(ReminderService.askBackCategory(texting: false).actions.map(\.identifier), [ReminderService.backAction, ReminderService.laterAction], "No Messages, no Text them")
    }

    /// The answers act on the loan the reminder was for, and only while it's still out.
    func testItsBackAndAskAgainFromAReminder() throws {
        let store = try LocaliserStore(inMemory: true)
        let shed = try store.addPlace(name: "Shed")
        let drill = try store.addItem(name: "Cordless drill", place: shed)
        let today = CalendarDay(.now)
        let firstLoan = Date(timeIntervalSince1970: 1_800_000_000)
        let deadline = try XCTUnwrap(store.lend(drill, to: "Sam", askBackOn: XCTUnwrap(today.adding(days: 1)), on: firstLoan))
        let previous = UNUserNotificationCenter.current().delegate
        defer { UNUserNotificationCenter.current().delegate = previous }
        let service = ReminderService()
        service.store = store
        // Ask again next week moves the date a week on and keeps it lent.
        let firstDay = deadline.dayString
        service.receive(ReminderService.Tap(userInfo: ["deadlineID": deadline.id.uuidString, "lentAt": firstLoan.timeIntervalSince1970, "day": firstDay], action: ReminderService.laterAction))
        XCTAssertEqual(deadline.day, today.adding(days: 8))
        // The same reminder again, or one that doesn't say which loan or date it was for, changes nothing.
        service.receive(ReminderService.Tap(userInfo: ["deadlineID": deadline.id.uuidString, "lentAt": firstLoan.timeIntervalSince1970, "day": firstDay], action: ReminderService.laterAction))
        service.receive(ReminderService.Tap(userInfo: ["deadlineID": deadline.id.uuidString, "lentAt": firstLoan.timeIntervalSince1970], action: ReminderService.laterAction))
        service.receive(ReminderService.Tap(userInfo: ["deadlineID": deadline.id.uuidString], action: ReminderService.backAction))
        XCTAssertEqual(deadline.day, today.adding(days: 8), "A date changed since the reminder isn't moved again")
        XCTAssertTrue(drill.isLent)
        XCTAssertNil(store.openedItem, "Neither answer opens the app")
        // A reminder from an earlier loan does nothing to this one.
        try store.lend(drill, to: "Alex", askBackOn: XCTUnwrap(today.adding(days: 3)), on: firstLoan.addingTimeInterval(86_400))
        service.receive(ReminderService.Tap(userInfo: ["deadlineID": deadline.id.uuidString, "lentAt": firstLoan.timeIntervalSince1970], action: ReminderService.backAction))
        XCTAssertTrue(drill.isLent, "Lent again since, so the old reminder can't close it")
        XCTAssertEqual(deadline.day, today.adding(days: 3))
        // It's back closes the loan, counts as seeing it, and keeps where it lives.
        service.receive(ReminderService.Tap(userInfo: ["deadlineID": deadline.id.uuidString, "lentAt": firstLoan.addingTimeInterval(86_400).timeIntervalSince1970], action: ReminderService.backAction))
        XCTAssertFalse(drill.isLent)
        XCTAssertEqual(drill.place, shed)
        XCTAssertEqual(deadline.decision, .returned)
        XCTAssertEqual(drill.movements.first { $0.kind == .back }?.summary, "Back from Alex")
        // Once it's back, a second tap on an old reminder changes nothing.
        let moves = drill.movements.count
        service.receive(ReminderService.Tap(userInfo: ["deadlineID": deadline.id.uuidString], action: ReminderService.backAction))
        service.receive(ReminderService.Tap(userInfo: ["deadlineID": deadline.id.uuidString], action: ReminderService.laterAction))
        XCTAssertEqual(drill.movements.count, moves)
        XCTAssertEqual(deadline.day, today.adding(days: 3), "A closed date isn't moved")
    }

    /// The note Messages opens with. The lender picks who it goes to in Messages, so Hereabouts never needs a number.
    func testTheAskBackNoteNamesThePersonAndTheThing() throws {
        XCTAssertEqual(AskBackNote.text(person: "Sam", thing: "Cordless drill"), "Hi Sam, could I have my Cordless drill back when you get a chance?")
        let store = try LocaliserStore(inMemory: true)
        let item = try store.addItem(name: "Passport", isPrivate: true)
        _ = try store.lend(item, to: "Ana", askBackOn: nil)
        XCTAssertEqual(AskBackNote.text(for: item), "Hi Ana, could I have my Passport back when you get a chance?", "The lender reads it before sending, so a private thing keeps its name")
    }

    func testReminderWordingNamesTheItemOnlyWhenAllowed() throws {
        let reminder = PlannedReminder(id: "x", deadlineID: UUID(), fireDate: .now, kind: .askBack, daysBefore: 0, itemName: "Headphones", person: "Sam")
        XCTAssertEqual(reminder.content(showingNames: true).body, "Ask Sam for Headphones back.")
        XCTAssertEqual(reminder.content(showingNames: false).body, "Ask for something back.")
        XCTAssertEqual(reminder.content(showingNames: true).title, "Lent out")
    }

    func testCSVQuotesMultilineTextAndNeutralizesFormulaPrefixes() throws {
        let store = try LocaliserStore(inMemory: true)
        try store.addItem(name: "=SUM(1,2)", notes: "A \"quote\"\nand comma,", aliases: " @command")
        let csv = store.inventoryCSV()
        XCTAssertTrue(csv.contains("\"'=SUM(1,2)\""))
        XCTAssertTrue(csv.contains("\"A \"\"quote\"\"\nand comma,\""))
        XCTAssertTrue(csv.contains("\"'@command\""))
        XCTAssertTrue(csv.hasPrefix("\"id\",\"name\",\"home\",\"place\",\"notes\",\"other names\",\"archived\",\"private\",\"dates\""))
        let kettle = try store.addItem(name: "Kettle")
        try store.lend(kettle, to: "Sam", askBackOn: XCTUnwrap(CalendarDay(stored: "2030-01-01")))
        XCTAssertTrue(store.inventoryCSV().contains("\"Ask for it back 2030-01-01\""))
        XCTAssertEqual(try store.backup().contents, "2 things and 1 date")
        // Photos are only in a backup when they're chosen, and it says how many are.
        let pictured = try store.addItem(name: "Vase", photo: Data([1, 2, 3]))
        XCTAssertTrue(try store.backup().photos.isEmpty); XCTAssertEqual(try store.backup().contents, "3 things and 1 date")
        XCTAssertEqual(try store.backup(attachmentIDs: [pictured.id]).photos, [pictured.id])
        XCTAssertEqual(try store.backup(attachmentIDs: [pictured.id]).contents, "3 things, 1 photo and 1 date")
        XCTAssertEqual(LibraryBackup(records: []).contents, "An empty notebook")
        // Restoring says which photos it would cost: one it has no copy of, and one that has been replaced since.
        let older = try store.backup(attachmentIDs: [pictured.id])
        XCTAssertEqual(older.photosMissing(from: store.items), 0)
        try store.editItem(pictured, name: "Vase", place: nil, notes: "", aliases: "", photo: Data([4, 5, 6]))
        XCTAssertEqual(older.photos, [pictured.id]); XCTAssertEqual(older.photosMissing(from: store.items), 1, "The same thing, another picture")
        try store.addItem(name: "Lamp", photo: Data([7]))
        XCTAssertEqual(older.photosMissing(from: store.items), 2); XCTAssertEqual(try store.backup().photosMissing(from: store.items), 2)
    }

    /// Writes a return date, a warranty date and a receipt scan straight into the store, the way a version
    /// before 1.0 left them. Returns their ids.
    @discardableResult
    private func addOldRecords(to store: LocaliserStore, item: Belonging) throws -> [UUID] {
        var ids: [UUID] = []
        for (kind, decision) in [("returns", "keeping"), ("warranty", "open")] {
            let deadline = NSEntityDescription.insertNewObject(forEntityName: "Deadline", into: store.context)
            let id = UUID(); ids.append(id)
            deadline.setValue(id, forKey: "id"); deadline.setValue(kind, forKey: "kindRaw"); deadline.setValue(decision, forKey: "decisionRaw")
            deadline.setValue("2030-01-0\(ids.count)", forKey: "dayString"); deadline.setValue("Receipt line", forKey: "source")
            deadline.setValue(Int16(3), forKey: "leadDays"); deadline.setValue(Int16(9), forKey: "hour")
            deadline.setValue(true, forKey: "enabled"); deadline.setValue(item, forKey: "item")
        }
        let scan = NSEntityDescription.insertNewObject(forEntityName: "ScanRecord", into: store.context)
        let scanID = UUID(); ids.append(scanID)
        scan.setValue(scanID, forKey: "id"); scan.setValue(Date.now, forKey: "createdAt"); scan.setValue(true, forKey: "counted")
        scan.setValue("receipt.jpg", forKey: "filename"); scan.setValue("image/jpeg", forKey: "mime"); scan.setValue(Data([9, 8, 7]), forKey: "data")
        scan.setValue(item, forKey: "item")
        try store.context.save()
        try store.refresh()
        return ids
    }

    private func rawRecords(_ store: LocaliserStore) throws -> [UUID: [String: String]] {
        var out: [UUID: [String: String]] = [:]
        for entity in ["Deadline", "ScanRecord"] {
            for object in try store.context.fetch(NSFetchRequest<NSManagedObject>(entityName: entity)) {
                let attributes = object.entity.attributesByName.keys.reduce(into: [String: String]()) { let value = object.value(forKey: $1); $0[$1] = (value as? Data)?.base64EncodedString() ?? String(describing: value ?? "nil") }
                out[object.value(forKey: "id") as! UUID] = attributes
            }
        }
        return out
    }

    func testOldDatesAndScansStayButOnlyAskBackShows() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("test.sqlite")
        let store = try LocaliserStore(url: url)
        let item = try store.addItem(name: "Drill")
        let askBack = try XCTUnwrap(store.lend(item, to: "Sam", askBackOn: CalendarDay(stored: "2030-02-01"))).id
        try addOldRecords(to: store, item: item)
        let before = try rawRecords(store)
        for persistentStore in store.container.persistentStoreCoordinator.persistentStores {
            try? store.container.persistentStoreCoordinator.remove(persistentStore)
        }
        let reopened = try LocaliserStore(url: url)
        defer {
            for persistentStore in reopened.container.persistentStoreCoordinator.persistentStores {
                try? reopened.container.persistentStoreCoordinator.remove(persistentStore)
            }
        }
        XCTAssertEqual(try rawRecords(reopened), before, "Opening the notebook leaves old dates and scans as they were")
        XCTAssertEqual(reopened.deadlines.map(\.id), [askBack])
        let opened = try XCTUnwrap(reopened.items.first)
        XCTAssertEqual(opened.deadlines.count, 3)
        XCTAssertEqual(opened.openAskBack?.id, askBack)
        XCTAssertEqual(opened.deadlines.compactMap(\.reminderInput).map(\.id), [askBack], "Only the ask-back date gets a reminder")
        let recap = Rituals.recap(items: reopened.items, deadlines: Array(opened.deadlines), now: try XCTUnwrap(CalendarDay(stored: "2030-01-30")?.date()))
        XCTAssertEqual(recap.due.map(\.id), [askBack])
        XCTAssertFalse(reopened.inventoryCSV().contains("2030-01-01"))
    }

    func testBackupKeepsOldDatesAndScansExactly() throws {
        let source = try LocaliserStore(inMemory: true)
        let item = try source.addItem(name: "Drill")
        _ = try source.lend(item, to: "Sam", askBackOn: CalendarDay(stored: "2030-02-01"))
        try addOldRecords(to: source, item: item)
        let file = try LibraryBackup.decoded(source.backup(attachmentIDs: Set([item.id] + (try source.context.fetch(NSFetchRequest<NSManagedObject>(entityName: "ScanRecord")).map { $0.value(forKey: "id") as! UUID }))).encoded())
        XCTAssertEqual(file.records.filter { $0.entity == "Deadline" }.count, 3)
        XCTAssertEqual(file.records.filter { $0.entity == "ScanRecord" }.count, 1)
        let restored = try LocaliserStore(inMemory: true)
        try restored.restore(file)
        XCTAssertEqual(try rawRecords(restored), try rawRecords(source))
        XCTAssertEqual(restored.deadlines.count, 1)
    }

    func testLocalPersistenceAndContainerMove() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("test.sqlite")
        let store = try LocaliserStore(url: url)
        defer {
            for persistentStore in store.container.persistentStoreCoordinator.persistentStores {
                try? store.container.persistentStoreCoordinator.remove(persistentStore)
            }
        }
        let room = try store.addPlace(name: "Bedroom")
        let drawer = try store.addPlace(name: "Drawer", parent: room)
        let item = try store.addItem(name: "Passport", place: drawer)
        let office = try store.addPlace(name: "Office")
        try store.editPlace(drawer, name: "Drawer", parent: office)
        XCTAssertEqual(item.place?.path, "Office › Drawer")
        XCTAssertTrue(ItemSearch.results(query: "Bedroom", entries: store.searchIndex, archived: false).isEmpty)
        XCTAssertEqual(ItemSearch.results(query: "Office", entries: store.searchIndex, archived: false).first?.id, item.id)
        let kit = try store.addKit(name: "Travel")
        try store.setKitEntry(kit: kit, name: "", item: item, unit: 1, perNight: false, condition: .always)
        let trip = try store.addTrip(TripDetails(name: "Work trip", start: CalendarDay(.now), end: CalendarDay(.now)), kit: kit)
        try store.pack(try XCTUnwrap(trip.entries.first), count: 1)
        let reopened = try LocaliserStore(url: url)
        defer {
            for persistentStore in reopened.container.persistentStoreCoordinator.persistentStores {
                try? reopened.container.persistentStoreCoordinator.remove(persistentStore)
            }
        }
        XCTAssertEqual(reopened.items.first?.name, "Passport")
        XCTAssertEqual(reopened.items.first?.place?.path, "Office › Drawer")
        XCTAssertEqual(reopened.items.first?.id, item.id)
        XCTAssertEqual(reopened.kits.first?.name, "Travel")
        XCTAssertEqual(reopened.trips.first?.entries.first?.packedCount, 1)
        XCTAssertEqual(reopened.items.first?.packedTrips.first?.name, "Work trip")
    }

    func testPlaceCyclesAndOccupiedDeletionPreserveData() throws {
        let store = try LocaliserStore(inMemory: true)
        let room = try store.addPlace(name: "Room")
        let drawer = try store.addPlace(name: "Drawer", parent: room)
        let item = try store.addItem(name: "Keys", place: room)
        XCTAssertThrowsError(try store.editPlace(room, name: "Room", parent: drawer)) { XCTAssertEqual($0 as? LocaliserError, .placeCycle) }
        XCTAssertThrowsError(try store.deletePlace(room)) { XCTAssertEqual($0 as? LocaliserError, .occupiedPlace) }
        XCTAssertEqual(item.place, room)
        try store.deletePlace(room, clearContents: true)
        XCTAssertNil(item.place)
        XCTAssertNil(drawer.parent)
        XCTAssertEqual(store.items.count, 1)
        XCTAssertEqual(item.movements.first?.fromPath, "Room")
        // A place inside another: what it holds moves up a level, and moving up isn't seeing.
        let kitchen = try store.addPlace(name: "Kitchen")
        let cupboard = try store.addPlace(name: "Cupboard", parent: kitchen)
        let shelf = try store.addPlace(name: "Shelf", parent: cupboard)
        let tin = try store.addItem(name: "Tin", place: cupboard)
        let seen = Date(timeIntervalSinceNow: -120 * 86_400)
        tin.confirmedAt = seen
        // Restored from a backup older than V6: no check date until the next launch fills it in.
        let jar = try store.addItem(name: "Jar", place: cupboard)
        jar.createdAt = seen; jar.confirmedAt = nil
        try store.deletePlace(cupboard, clearContents: true)
        XCTAssertEqual(tin.place, kitchen)
        XCTAssertEqual(shelf.parent, kitchen)
        XCTAssertEqual(tin.confirmedAt, seen)
        XCTAssertEqual(jar.lastConfirmed, seen)
        XCTAssertEqual(tin.movements.map(\.toPath), ["Kitchen"])
    }

    func testTypedPathsFindTheDeepestPlaceThatExists() throws {
        let store = try LocaliserStore(inMemory: true)
        let garage = try store.addPlace(name: "Garage")
        let shelf = try store.addPlace(name: "Shelf", parent: garage)
        XCTAssertEqual(try store.levels(ofPath: "garage > shelf").found, shelf)
        // The chooser checks this before creating anything, so "Garage › Shelf › Box" can't be made inside Garage
        // while Garage is the place being edited, and nothing is left behind.
        XCTAssertEqual(try store.levels(ofPath: "Garage › Shelf › Box").found, shelf)
        XCTAssertNil(try store.levels(ofPath: "Loft / Box").found)
        XCTAssertEqual(store.places.count, 2)
    }

    func testNameOnlyCaptureAndMovementHistory() throws {
        let store = try LocaliserStore(inMemory: true)
        XCTAssertThrowsError(try store.addItem(name: "  "))
        XCTAssertEqual(store.items.count, 0)
        let item = try store.addItem(name: "  Cable  ")
        XCTAssertEqual(item.name, "Cable")
        XCTAssertNil(item.photo)
        let box = try store.addPlace(name: "Box")
        try store.move(item, to: box)
        XCTAssertEqual(item.movements.count, 1)
        try store.move(item, to: box)
        XCTAssertEqual(item.movements.count, 1)
        try store.setArchived(item, true)
        XCTAssertTrue(item.archived)
        XCTAssertEqual(item.place, box)
    }

    func testSearchScores() {
        XCTAssertEqual(ItemSearch.score(query: "passport", name: "Passport", aliases: "Travel ID", place: "Drawer", notes: ""), 1000)
        XCTAssertEqual(ItemSearch.score(query: "travel id", name: "Passport", aliases: "Travel ID", place: "Drawer", notes: ""), 950)
        XCTAssertEqual(ItemSearch.score(query: "passprt", name: "Passport", aliases: "", place: "", notes: ""), 245)
        XCTAssertNil(ItemSearch.score(query: "potato", name: "Passport", aliases: "", place: "", notes: ""))
        XCTAssertEqual(ItemSearch.score(query: "drawr", name: "Keys", aliases: "", place: "Bedroom › Drawer", notes: ""), 245)
    }

    func testOldHistoryIsTrimmedFromTheLibraryFile() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("history-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = try LocaliserStore(url: folder.appendingPathComponent("Localiser.sqlite"))
        try store.addItem(name: "Torch")
        func transactions() throws -> Int {
            let result = try store.context.execute(NSPersistentHistoryChangeRequest.fetchHistory(after: .distantPast)) as? NSPersistentHistoryResult
            return (result?.result as? [NSPersistentHistoryTransaction])?.count ?? 0
        }
        XCTAssertGreaterThan(try transactions(), 0)
        try store.trimHistory(before: .now.addingTimeInterval(1))
        XCTAssertEqual(try transactions(), 0)
        XCTAssertEqual(store.items.map(\.name), ["Torch"], "Trimming history never touches the library itself.")
    }

    func testDateSourcesHaveALimit() throws {
        let store = try LocaliserStore(inMemory: true)
        let item = try store.addItem(name: "Kettle")
        let day = try XCTUnwrap(CalendarDay(stored: "2030-01-01"))
        XCTAssertThrowsError(try store.setDeadline(item: item, kind: .askBack, day: day, source: String(repeating: "a", count: TextLimit.source + 1), leadDays: 3, hour: 9, enabled: true, confirmed: true)) { error in
            XCTAssertEqual(error.localizedDescription, "Source or terms can be up to 2,000 characters.")
        }
        XCTAssertTrue(store.deadlines.isEmpty, "A rejected date never lingers half-made.")
    }

    func testSearchPerformanceAtFiveThousandItems() throws {
        let store = try LocaliserStore(inMemory: true)
        let room = try store.addPlace(name: "Bedroom")
        let drawer = try store.addPlace(name: "Drawer", parent: room)
        for index in 0..<5_000 {
            let item = NSEntityDescription.insertNewObject(forEntityName: "Belonging", into: store.context) as! Belonging
            item.id = UUID(); item.name = index == 0 ? "Passport" : "Household item \(index)"
            item.aliases = index == 0 ? "Travel ID" : "Spare object \(index)"
            item.notes = "Saved household belonging"; item.place = drawer
            item.archived = index % 20 == 19; item.createdAt = Date(timeIntervalSince1970: Double(index))
        }
        try store.context.save(); try store.refresh()
        let passport = try XCTUnwrap(store.items.first { $0.name == "Passport" })
        for query in ["passport", "travel id", "passprt", "drawr", "potato"] {
            var slowest = 0.0
            for _ in 0..<5 {
                let start = ContinuousClock.now
                let matches = ItemSearch.results(query: query, entries: store.searchIndex, archived: false)
                let elapsed = start.duration(to: .now).components
                let milliseconds = Double(elapsed.seconds) * 1_000 + Double(elapsed.attoseconds) / 1e15
                slowest = max(slowest, milliseconds)
                if query == "potato" { XCTAssertTrue(matches.isEmpty) }
                else if query == "drawr" { XCTAssertEqual(matches.count, 4_750) }
                else { XCTAssertEqual(matches.first?.id, passport.id) }
            }
            print("SEARCH_5000 \(query): slowest of five = \(slowest) ms")
            #if !DEBUG
            XCTAssertLessThan(slowest, 50, "5,000-item query '\(query)' exceeded the planned 50 ms target. Use an optimized physical build for performance acceptance.")
            #endif
        }
        try store.editItem(passport, name: "Permit", place: nil, notes: "Personal paperwork", aliases: "Travel document", photo: nil)
        XCTAssertTrue(ItemSearch.results(query: "passport", entries: store.searchIndex, archived: false).isEmpty)
        XCTAssertEqual(ItemSearch.results(query: "travel document", entries: store.searchIndex, archived: false).first?.id, passport.id)
        XCTAssertEqual(ItemSearch.results(query: "personal paperwork", entries: store.searchIndex, archived: false).first?.id, passport.id)
        try store.setArchived(passport, true)
        XCTAssertTrue(ItemSearch.results(query: "permit", entries: store.searchIndex, archived: false).isEmpty)
        XCTAssertEqual(ItemSearch.results(query: "permit", entries: store.searchIndex, archived: true).first?.id, passport.id)
        try store.deleteItem(passport)
        XCTAssertTrue(ItemSearch.results(query: "permit", entries: store.searchIndex, archived: true).isEmpty)
    }

    /// Everything that reads the whole notebook, over a large one on disk: 5,000 things in 600 places with 25,000 moves behind
    /// them. Prints how long each takes, and holds an optimized build to a budget.
    func testEverydayChangesAtFiveThousandItems() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let store = try LocaliserStore(url: directory.appendingPathComponent("Large.sqlite"))
        func insert<T: NSManagedObject>(_ name: String) -> T { NSEntityDescription.insertNewObject(forEntityName: name, into: store.context) as! T }
        let home = try XCTUnwrap(store.currentHome)
        var places: [Place] = []
        for index in 0..<600 {
            let place: Place = insert("Place")
            place.id = UUID(); place.name = "Place \(index)"; place.home = home
            place.parent = index < 12 ? nil : places[index < 120 ? index % 12 : 12 + index % 108]
            places.append(place)
        }
        for index in 0..<5_000 {
            let item: Belonging = insert("Belonging")
            item.id = UUID(); item.name = "Household item \(index)"; item.home = home; item.place = places[index % 600]
            item.aliases = index % 4 == 0 ? "Spare object \(index)" : ""; item.notes = index % 5 < 2 ? "Saved household belonging" : ""
            item.archived = index % 20 == 19; item.createdAt = Date(timeIntervalSince1970: Double(index) * 10_000); item.confirmedAt = item.createdAt
            for move in 0..<5 {
                let movement: Movement = insert("Movement")
                movement.id = UUID(); movement.item = item; movement.date = item.createdAt.addingTimeInterval(Double(move) * 86_400)
                movement.fromPath = places[(index + move) % 600].path; movement.toPath = places[(index + move + 1) % 600].path
            }
        }
        try store.context.save(); try store.refresh()
        let kit = try store.addKit(name: "Big")
        for item in store.items.filter({ !$0.archived }).prefix(60) { try store.setKitEntry(kit: kit, name: "", item: item, unit: 1, perNight: false, condition: .always) }
        let trip = try store.addTrip(TripDetails(name: "Trip", start: CalendarDay(.now), end: CalendarDay(.now)), kit: kit)

        /// The middle and the slowest of a few, so one hiccup on a busy Mac doesn't decide it.
        func time(_ what: String, budget: Double, times: Int = 5, _ work: (Int) throws -> Void) rethrows {
            let all = try (0..<times).map { turn in
                let spent = try ContinuousClock().measure { try work(turn) }.components
                return Double(spent.seconds) * 1_000 + Double(spent.attoseconds) / 1e15
            }.sorted()
            print("SPEED_5000 \(what): middle \(Int(all[times / 2])) ms, slowest \(Int(all[times - 1])) ms, budget \(Int(budget)) ms")
            #if !DEBUG
            XCTAssertLessThan(all[times / 2], budget, "\(what) is over budget with 5,000 things")
            #endif
        }
        let free = store.items.filter { !$0.archived && $0.tripEntries.isEmpty }
        try time("add a thing", budget: 100) { try store.addItem(name: "New \($0)", place: places[$0]) }
        try time("move a thing", budget: 100) { try store.move(free[$0], to: places[500 + $0]) }
        try time("add a place", budget: 100) { try store.addPlace(name: "Nook \($0)", parent: places[0]) }
        try time("pack a thing", budget: 100) { try store.pack(trip.entries.sorted { $0.name < $1.name }[$0], count: 1) }
        try time("add 12 things", budget: 400) { turn in try store.addItems(named: (0..<12).map { "Shelf \(turn) \($0)" }, place: places[3]) }
        try time("add three places and a thing", budget: 400) { turn in try store.together { try store.addItem(name: "Deep \(turn)", place: store.place(forPath: "One \(turn) › Two › Three")) } }
        try time("move 50 things", budget: 500) { turn in try store.moveTogether(free[(turn * 50 + 100)..<(turn * 50 + 150)].map(\.id), to: places[turn]) }
        try time("undo moving 50", budget: 500, times: 1) { _ in try store.undoLastChange() }
        time("recent places", budget: 100) { _ in XCTAssertEqual(store.recentPlaces().count, 5) }
        time("recently put away", budget: 100) { _ in XCTAssertEqual(store.recentlyPutAway().count, 3) }
        time("monthly check", budget: 100) { _ in _ = Rituals.stale(store.items) }
        time("all things by name", budget: 100) { _ in XCTAssertGreaterThan(AllThings.things(in: store, home: home, .active).count, 4_000) }
        let photo = try XCTUnwrap(PhotoResize.jpeg(UIGraphicsImageRenderer(size: CGSize(width: 2400, height: 1800)).image { drawing in
            for spot in 0..<3_000 { UIColor(hue: CGFloat(spot % 97) / 97, saturation: 0.6, brightness: 0.8, alpha: 1).setFill(); drawing.fill(CGRect(x: spot * 37 % 2_400, y: spot * 53 % 1_800, width: 90, height: 60)) }
        }))
        time("photos for 10 rows", budget: 100) { _ in for _ in 0..<10 { XCTAssertEqual(PhotoResize.thumbnail(photo, pixels: 288)?.width, 288) } }
        time("count a big room", budget: 100) { _ in XCTAssertGreaterThan(places[0].activeItemCount, 300) }
    }

    func testMigrationPreservesExistingItemPhotoAndPlace() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("migration.sqlite")
        let modelURL = try XCTUnwrap(Bundle.main.url(forResource: "LocaliserV1", withExtension: "mom", subdirectory: "Localiser.momd"))
        let model = try XCTUnwrap(NSManagedObjectModel(contentsOf: modelURL))
        let old = NSPersistentContainer(name: "Localiser", managedObjectModel: model)
        let description = NSPersistentStoreDescription(url: url)
        description.shouldAddStoreAsynchronously = false
        old.persistentStoreDescriptions = [description]
        var loadError: Error?
        old.loadPersistentStores { _, error in loadError = error }
        if let loadError { throw loadError }
        let room = NSEntityDescription.insertNewObject(forEntityName: "Place", into: old.viewContext)
        room.setValue(UUID(), forKey: "id"); room.setValue("Drawer", forKey: "name")
        let item = NSEntityDescription.insertNewObject(forEntityName: "Belonging", into: old.viewContext)
        let id = UUID(); let photo = Data([1, 2, 3])
        item.setValue(id, forKey: "id"); item.setValue("Old passport", forKey: "name")
        item.setValue(Date(), forKey: "createdAt"); item.setValue(photo, forKey: "photo"); item.setValue(room, forKey: "place")
        try old.viewContext.save()
        old.viewContext.reset()
        for persistentStore in old.persistentStoreCoordinator.persistentStores { try old.persistentStoreCoordinator.remove(persistentStore) }
        let migrated = try LocaliserStore(url: url)
        defer { for persistentStore in migrated.container.persistentStoreCoordinator.persistentStores { try? migrated.container.persistentStoreCoordinator.remove(persistentStore) } }
        XCTAssertEqual(migrated.items.first?.id, id)
        XCTAssertEqual(migrated.items.first?.photo, photo)
        XCTAssertEqual(migrated.items.first?.place?.path, "Drawer")
        XCTAssertEqual(migrated.items.first?.deadlines.count, 0)
        XCTAssertTrue(migrated.deadlines.isEmpty)
    }

    func testAskBackDatesNeedConfirmationAndStopWhenArchived() throws {
        let store = try LocaliserStore(inMemory: true)
        let item = try store.addItem(name: "Coat")
        let day = try XCTUnwrap(CalendarDay(stored: "2027-06-01"))
        XCTAssertThrowsError(try store.setDeadline(item: item, kind: .askBack, day: day, source: "", leadDays: 0, hour: 9, enabled: true, confirmed: false))
        XCTAssertTrue(store.deadlines.isEmpty)
        let askBack = try XCTUnwrap(store.lend(item, to: "Sam", askBackOn: day))
        XCTAssertTrue(askBack.active)
        try store.setArchived(item, true)
        XCTAssertFalse(askBack.active)
        XCTAssertNil(askBack.reminderInput)
    }

    func testReminderDatesRespectCalendarDaysDSTAndReturnedThings() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Vancouver"))
        let day = try XCTUnwrap(CalendarDay(stored: "2026-03-09"))
        let now = try XCTUnwrap(CalendarDay(stored: "2026-03-01")?.date(calendar: calendar))
        let id = UUID()
        var input = ReminderInput(id: id, day: day, kind: .askBack, leadDays: 2, hour: 9, enabled: true, archived: false, decision: .open)
        let requests = ReminderPlan.candidates([input], now: now, calendar: calendar)
        XCTAssertEqual(requests.count, 2)
        XCTAssertEqual(CalendarDay(requests[0].fireDate, calendar: calendar).stored, "2026-03-07")
        XCTAssertEqual(calendar.component(.hour, from: requests[0].fireDate), 9)
        XCTAssertEqual(requests[1].fireDate.timeIntervalSince(requests[0].fireDate), 47 * 3600)
        input.decision = .returned
        XCTAssertTrue(ReminderPlan.candidates([input], now: now, calendar: calendar).isEmpty)
        input.decision = .open
        XCTAssertEqual(ReminderPlan.candidates([input], now: now, calendar: calendar).count, 2)
        input.enabled = false
        XCTAssertTrue(ReminderPlan.candidates([input], now: now, calendar: calendar).isEmpty)
        XCTAssertNil(CalendarDay(stored: "2026-02-30"))
        let many = (0..<70).map { _ in ReminderInput(id: UUID(), day: day, kind: .askBack, leadDays: 0, hour: 9, enabled: true, archived: false, decision: .open) }
        XCTAssertEqual(ReminderPlan.candidates(many, now: now, calendar: calendar).count, 70)
    }

    func testSystemNotificationQueueCapsCoverageAndRemovesStaleRequests() async throws {
        #if targetEnvironment(simulator)
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .denied { throw XCTSkip("Use a dedicated simulator with notification permission available; do not change the owner's device settings.") }
        if settings.authorizationStatus == .notDetermined {
            _ = try await center.requestAuthorization(options: [.provisional, .alert, .sound])
        }
        let authorized = await center.notificationSettings().authorizationStatus
        XCTAssertTrue([.authorized, .provisional, .ephemeral].contains(authorized))
        let previousDelegate = center.delegate
        let previousNames = UserDefaults.standard.object(forKey: ReminderService.showNamesKey)
        UserDefaults.standard.set(false, forKey: ReminderService.showNamesKey)
        defer { UserDefaults.standard.set(previousNames, forKey: ReminderService.showNamesKey) }
        let store = try LocaliserStore(inMemory: true)
        let service = ReminderService(); service.store = store
        let foreignID = "localiser.verification.\(UUID().uuidString)"
        let foreignContent = UNMutableNotificationContent(); foreignContent.title = "Unrelated test request"
        try await center.add(UNNotificationRequest(identifier: foreignID, content: foreignContent, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 86400, repeats: false)))
        defer { center.removePendingNotificationRequests(withIdentifiers: [foreignID]); center.delegate = previousDelegate }
        let today = CalendarDay(.now)
        for offset in 2...71 {
            let item = try store.addItem(name: "Private document 12345")
            try store.lend(item, to: "Sensitive person", askBackOn: XCTUnwrap(today.adding(days: offset)))
        }
        func verifyQueue() async throws -> [UNNotificationRequest] {
            let candidates = ReminderPlan.candidates(store.deadlines.compactMap(\.reminderInput))
            let expected = Set(candidates.prefix(50).map(\.id))
            service.refresh(store.deadlines)
            var requests: [UNNotificationRequest] = []
            for _ in 0..<100 {
                requests = await center.pendingNotificationRequests()
                let actual = Set(requests.filter { $0.identifier.hasPrefix("localiser.deadline.") }.map(\.identifier))
                if actual == expected && Set(service.scheduled.map(\.id)) == expected && service.candidateCount == candidates.count { break }
                try await Task.sleep(for: .milliseconds(50))
            }
            XCTAssertEqual(Set(requests.filter { $0.identifier.hasPrefix("localiser.deadline.") }.map(\.identifier)), expected)
            XCTAssertEqual(Set(service.scheduled.map(\.id)), expected)
            XCTAssertEqual(service.candidateCount, candidates.count)
            XCTAssertNil(service.problem)
            XCTAssertTrue(requests.contains { $0.identifier == foreignID })
            return requests.filter { $0.identifier.hasPrefix("localiser.deadline.") }
        }
        let initial = try await verifyQueue()
        XCTAssertEqual(initial.count, 50); XCTAssertEqual(service.candidateCount, 70)
        for request in initial {
            XCTAssertFalse(request.content.body.contains("12345")); XCTAssertFalse(request.content.body.contains("Sensitive"))
            XCTAssertEqual(request.content.title, "Lent out")
            XCTAssertEqual(request.content.body, "Ask for something back.")
            XCTAssertEqual(request.content.categoryIdentifier, ReminderService.askBackCategoryID, "The ask-back buttons")
            let trigger = try XCTUnwrap(request.trigger as? UNCalendarNotificationTrigger)
            XCTAssertFalse(trigger.repeats); XCTAssertEqual(trigger.dateComponents.hour, 9)
        }
        let first = try XCTUnwrap(store.deadlines.min { $0.dayString < $1.dayString })
        let firstID = first.id
        try store.setDeadline(item: XCTUnwrap(first.item), kind: .askBack, day: XCTUnwrap(today.adding(days: 200)), source: "", leadDays: 0, hour: 10, enabled: true, confirmed: true, existing: first)
        let edited = try await verifyQueue()
        XCTAssertFalse(edited.contains { $0.content.userInfo["deadlineID"] as? String == firstID.uuidString })
        for deadline in store.deadlines { try store.deleteDeadline(deadline) }
        let empty = try await verifyQueue()
        XCTAssertTrue(empty.isEmpty)
        let lent = try store.addItem(name: "Private drill 12345")
        let askBack = try XCTUnwrap(store.lend(lent, to: "Sam", askBackOn: XCTUnwrap(today.adding(days: 3))))
        let open = try await verifyQueue()
        XCTAssertEqual(open.map { $0.content.userInfo["deadlineID"] as? String }, [askBack.id.uuidString])
        try store.askAgainNextWeek(askBack)
        let later = try await verifyQueue()
        XCTAssertEqual(later.count, 1)
        try store.gotBack(lent)
        let returned = try await verifyQueue()
        XCTAssertTrue(returned.isEmpty)
        #else
        throw XCTSkip("This test requests quiet notification permission only on disposable simulators. Physical notification testing requires owner interaction.")
        #endif
    }

    func testOnDeviceOCRReadsTextInAPhotoOfAThing() async throws {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 1200, height: 300), format: format)
        let image = renderer.image { context in
            UIColor.white.setFill(); context.fill(CGRect(x: 0, y: 0, width: 1200, height: 300))
            ("Cordless drill" as NSString).draw(at: CGPoint(x: 40, y: 100), withAttributes: [.font: UIFont.systemFont(ofSize: 70), .foregroundColor: UIColor.black])
        }
        let data = try XCTUnwrap(image.pngData())
        let text = try await Task.detached { try PhotoText.read(data) }.value
        XCTAssertTrue(text.contains("Cordless drill"), text)
        XCTAssertTrue(PhotoText.containsDate("Expiry 2028-07-14"))
        XCTAssertFalse(PhotoText.containsDate("Cordless drill"))
        XCTAssertThrowsError(try PhotoText.read(Data([0, 1])))
    }

    func testKitCopiesIndependentTripProgressAndKeepsManualCounts() throws {
        let store = try LocaliserStore(inMemory: true)
        let home = try store.addPlace(name: "Drawer")
        let item = try store.addItem(name: "Passport", place: home)
        let kit = try store.addKit(name: "Travel")
        try store.setKitEntry(kit: kit, name: "", item: item, unit: 1, perNight: false, condition: .always)
        let socks = try store.setKitEntry(kit: kit, name: "Socks", item: nil, unit: 1, perNight: true, condition: .always)
        try store.setKitEntry(kit: kit, name: "Boarding pass", item: nil, unit: 1, perNight: false, condition: .flying)
        let start = try XCTUnwrap(CalendarDay(stored: "2026-03-07"))
        let end = try XCTUnwrap(CalendarDay(stored: "2026-03-09"))
        let trip = try store.addTrip(TripDetails(name: "First", start: start, end: end), kit: kit)
        let second = try store.addTrip(TripDetails(name: "Second", start: start, end: end), kit: kit)
        let passport = try XCTUnwrap(trip.entries.first { $0.item == item })
        let tripSocks = try XCTUnwrap(trip.entries.first { $0.name == "Socks" })
        XCTAssertEqual(trip.details?.nights, 2)
        XCTAssertEqual(tripSocks.requiredCount, 2)
        XCTAssertEqual(trip.entries.first { $0.name == "Boarding pass" }?.requiredCount, 0)
        try store.pack(passport, count: 1); try store.pack(tripSocks, count: 2)
        XCTAssertEqual(second.entries.first { $0.item == item }?.packedCount, 0)
        XCTAssertEqual(item.place, home)
        try store.setKitEntry(kit: kit, existing: socks, name: "Socks", item: nil, unit: 3, perNight: true, condition: .always)
        XCTAssertEqual(tripSocks.unitQuantity, 1)
        try store.editTrip(trip, details: TripDetails(name: "First", start: start, end: try XCTUnwrap(CalendarDay(stored: "2026-03-10")), flying: true))
        XCTAssertEqual(tripSocks.requiredCount, 3); XCTAssertEqual(tripSocks.packedCount, 2)
        XCTAssertEqual(trip.entries.first { $0.name == "Boarding pass" }?.requiredCount, 1)
        try store.setTripQuantity(tripSocks, override: 5)
        try store.editTrip(trip, details: TripDetails(name: "First", start: start, end: start))
        XCTAssertEqual(trip.details?.nights, 0); XCTAssertEqual(tripSocks.requiredCount, 5); XCTAssertEqual(tripSocks.packedCount, 2)
    }

    func testPerDayRowsCoverDayTrips() throws {
        let store = try LocaliserStore(inMemory: true)
        let kit = try store.addKit(name: "Away")
        try store.setKitEntry(kit: kit, name: "Snacks", item: nil, unit: 2, perNight: false, perDay: true, condition: .always)
        try store.setKitEntry(kit: kit, name: "Pyjamas", item: nil, unit: 1, perNight: true, condition: .always)
        let day = try XCTUnwrap(CalendarDay(stored: "2026-05-01"))
        let dayTrip = try store.addTrip(TripDetails(name: "Beach", start: day, end: day), kit: kit)
        XCTAssertEqual(dayTrip.entries.first { $0.name == "Snacks" }?.requiredCount, 2)
        XCTAssertEqual(dayTrip.entries.first { $0.name == "Pyjamas" }?.requiredCount, 0)
        let weekend = try store.addTrip(TripDetails(name: "Weekend", start: day, end: XCTUnwrap(CalendarDay(stored: "2026-05-03"))), kit: kit)
        XCTAssertEqual(weekend.entries.first { $0.name == "Snacks" }?.requiredCount, 6)
        XCTAssertEqual(weekend.entries.first { $0.name == "Pyjamas" }?.requiredCount, 2)
        XCTAssertEqual(weekend.entries.first { $0.name == "Snacks" }?.perDay, true)
    }

    func testPackingConflictsCancellationAndDateEdits() throws {
        let store = try LocaliserStore(inMemory: true)
        let home = try store.addPlace(name: "Drawer")
        let item = try store.addItem(name: "Passport", place: home)
        let kit = try store.addKit(name: "Travel")
        try store.setKitEntry(kit: kit, name: "", item: item, unit: 1, perNight: false, condition: .always)
        let first = try store.addTrip(TripDetails(name: "First", start: try XCTUnwrap(CalendarDay(stored: "2027-04-01")), end: try XCTUnwrap(CalendarDay(stored: "2027-04-04"))), kit: kit)
        let second = try store.addTrip(TripDetails(name: "Second", start: try XCTUnwrap(CalendarDay(stored: "2027-04-03")), end: try XCTUnwrap(CalendarDay(stored: "2027-04-07"))), kit: kit)
        let third = try store.addTrip(TripDetails(name: "Third", start: try XCTUnwrap(CalendarDay(stored: "2027-04-10")), end: try XCTUnwrap(CalendarDay(stored: "2027-04-15"))), kit: kit)
        try store.pack(try XCTUnwrap(first.entries.first), count: 1)
        let secondEntry = try XCTUnwrap(second.entries.first)
        XCTAssertThrowsError(try store.pack(secondEntry, count: 1))
        XCTAssertEqual(secondEntry.packedCount, 0)
        try store.changeTripState(first, to: .canceled)
        try store.pack(secondEntry, count: 1)
        let thirdEntry = try XCTUnwrap(third.entries.first)
        try store.pack(thirdEntry, count: 1)
        XCTAssertThrowsError(try store.editTrip(third, details: TripDetails(name: "Third", start: try XCTUnwrap(CalendarDay(stored: "2027-04-05")), end: try XCTUnwrap(CalendarDay(stored: "2027-04-13")))))
        XCTAssertEqual(third.startDay, "2027-04-10")
        try store.deleteTrip(second)
        XCTAssertEqual(item.place, home)
        try store.setArchived(item, true)
        XCTAssertThrowsError(try store.pack(thirdEntry, count: 1))
        XCTAssertTrue(try store.addTrip(TripDetails(name: "New", start: CalendarDay(.now), end: CalendarDay(.now)), kit: kit).entries.isEmpty)
    }

    func testComingHomeNeedsExplicitResolutionIncludingFreeRows() throws {
        let store = try LocaliserStore(inMemory: true)
        let home = try store.addPlace(name: "Drawer")
        let hall = try store.addPlace(name: "Hall")
        let item = try store.addItem(name: "Passport", place: home)
        let kit = try store.addKit(name: "Travel")
        try store.setKitEntry(kit: kit, name: "", item: item, unit: 1, perNight: false, condition: .always)
        try store.setKitEntry(kit: kit, name: "Clothes", item: nil, unit: 1, perNight: false, condition: .always)
        let trip = try store.addTrip(TripDetails(name: "Trip", start: CalendarDay(.now), end: CalendarDay(.now)), kit: kit)
        for entry in trip.entries { try store.pack(entry, count: entry.requiredCount) }
        XCTAssertThrowsError(try store.changeTripState(trip, to: .away))
        for task in trip.tasks { try store.checkTask(task, checked: true) }
        try store.changeTripState(trip, to: .away)
        XCTAssertEqual(item.place, home)
        try store.changeTripState(trip, to: .comingHome)
        XCTAssertEqual(trip.unresolvedEntries.count, 2)
        let linked = try XCTUnwrap(trip.entries.first { $0.item != nil })
        try store.resolveHome(linked, resolution: .unresolved)
        XCTAssertEqual(item.place, home)
        XCTAssertThrowsError(try store.changeTripState(trip, to: .finished))
        try store.resolveHome(linked, resolution: .newPlace, newPlace: hall)
        try store.resolveHome(try XCTUnwrap(trip.entries.first { $0.item == nil }), resolution: .putBack)
        try store.changeTripState(trip, to: .finished)
        XCTAssertEqual(item.place, hall); XCTAssertTrue(item.packedTrips.isEmpty)
        XCTAssertEqual(item.movements.count, 1)
    }

    func testPuttingAThingBackCountsAsSeeingIt() throws {
        let store = try LocaliserStore(inMemory: true)
        let drawer = try store.addPlace(name: "Drawer")
        let item = try store.addItem(name: "Passport", place: drawer)
        let kit = try store.addKit(name: "Travel")
        try store.setKitEntry(kit: kit, name: "", item: item, unit: 1, perNight: false, condition: .always)
        let trip = try store.addTrip(TripDetails(name: "Trip", start: CalendarDay(.now), end: CalendarDay(.now)), kit: kit)
        for entry in trip.entries { try store.pack(entry, count: entry.requiredCount) }
        for task in trip.tasks { try store.checkTask(task, checked: true) }
        try store.changeTripState(trip, to: .away)
        try store.changeTripState(trip, to: .comingHome)
        let weekAgo = Date.now.addingTimeInterval(-7 * 86_400)
        item.confirmedAt = weekAgo
        try store.resolveHome(XCTUnwrap(trip.entries.first { $0.item != nil }), resolution: .putBack)
        XCTAssertEqual(item.place, drawer)
        XCTAssertTrue(item.movements.isEmpty, "Back where it lives isn't a move.")
        XCTAssertGreaterThan(try XCTUnwrap(item.confirmedAt), weekAgo)
    }

    func testReturnedPackedItemCanBeResolvedWithoutPuttingItBack() throws {
        let store = try LocaliserStore(inMemory: true)
        let item = try store.addItem(name: "Camera")
        let kit = try store.addKit(name: "Travel")
        try store.setKitEntry(kit: kit, name: "", item: item, unit: 1, perNight: false, condition: .always)
        let trip = try store.addTrip(TripDetails(name: "Trip", start: CalendarDay(.now), end: CalendarDay(.now)), kit: kit)
        let entry = try XCTUnwrap(trip.entries.first)
        try store.pack(entry, count: 1)
        let returns = try store.setDeadline(item: item, kind: .askBack, day: CalendarDay(.now), source: "", leadDays: 0, hour: 9, enabled: true, confirmed: true)
        try store.setArchived(item, true)
        try store.changeTripState(trip, to: .comingHome)
        XCTAssertThrowsError(try store.resolveHome(entry, resolution: .putBack))
        try store.resolveHome(entry, resolution: .noLongerHere)
        try store.changeTripState(trip, to: .finished)
        XCTAssertTrue(item.archived); XCTAssertFalse(returns.active)
        try store.editItem(item, name: "Renamed camera", place: nil, notes: "", aliases: "", photo: nil)
        try store.deleteItem(item)
        XCTAssertTrue(store.items.isEmpty); XCTAssertTrue(store.deadlines.isEmpty)
        XCTAssertNil(entry.item); XCTAssertEqual(entry.name, "Renamed camera"); XCTAssertTrue(entry.unlinked)
        XCTAssertEqual(kit.entries.first?.name, "Renamed camera")
        XCTAssertNil(kit.entries.first?.item)
        XCTAssertFalse(try store.backup().records.contains { ["Belonging", "Deadline", "Movement", "ScanRecord"].contains($0.entity) })
    }

    /// The introduction's Siri phrase uses the thing's name as it would be said.
    func testTheIntroductionSaysTheNameAsSpoken() {
        XCTAssertEqual(FindThingIntent.spokenName("Spare keys"), "spare keys")
        XCTAssertEqual(FindThingIntent.spokenName("Passport"), "passport")
        XCTAssertEqual(FindThingIntent.spokenName("IKEA box"), "IKEA box")
        XCTAssertEqual(FindThingIntent.spokenName("X"), "x")
        for plural in ["spare keys", "sunglasses", "phone chargers"] { XCTAssertTrue(FindThingIntent.soundsPlural(plural), plural) }
        for single in ["passport", "tape measure", "compass", "IKEA box"] { XCTAssertFalse(FindThingIntent.soundsPlural(single), single) }
    }

    func testReplayingTheIntroductionAtTheLimitSaysWhy() {
        let free = ProAccess()
        let atLimit = free.allows(.item, count: CreationKind.item.freeLimit)
        XCTAssertEqual(OnboardingView.refusal(rewriting: false, allowed: atLimit), ItemEditor.freePlanFull)
        XCTAssertNil(OnboardingView.refusal(rewriting: true, allowed: atLimit), "Rewriting the thing it just wrote is fine")
        XCTAssertNil(OnboardingView.refusal(rewriting: false, allowed: free.allows(.item, count: CreationKind.item.freeLimit - 1)))
        XCTAssertNil(OnboardingView.refusal(rewriting: false, allowed: true), "Pro allows any number")
    }

    func testBothTypefaceLicencesLoadFromTheBundle() throws {
        XCTAssertEqual(Typeface.all.map(\.name), ["Atkinson Hyperlegible", "Fraunces"])
        for face in Typeface.all {
            let text = try XCTUnwrap(face.licence(), "\(face.name) licence is missing from the bundle")
            XCTAssertTrue(text.contains("SIL OPEN FONT LICENSE Version 1.1"), face.name)
            XCTAssertTrue(face.copyright.hasPrefix("Copyright"), face.name)
        }
    }

    // MARK: Automatic backups (M59)

    /// A backup maker pointed at a fresh folder and a private defaults suite, with its own clock.
    private func backupMaker(folder: URL? = nil, at start: Date = Date(timeIntervalSince1970: 1_800_000_000)) throws -> (maker: AutomaticBackups, clock: Clock, folder: URL) {
        let folder = folder ?? FileManager.default.temporaryDirectory.appendingPathComponent("AutoBackups-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "AutoBackups.\(UUID().uuidString)"))
        let clock = Clock(now: start)
        return (AutomaticBackups(folder: folder, now: { clock.now }, defaults: defaults), clock, folder)
    }
    /// The test sets the time between runs, never while one is running, so sharing it with the background task is safe.
    final class Clock: @unchecked Sendable { var now: Date; init(now: Date) { self.now = now } }
    private func backupFiles(_ folder: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted()
    }

    func testAutomaticBackupsRunWeeklyAndNeverTwiceInADay() async throws {
        let store = try LocaliserStore(inMemory: true)
        _ = try store.addItem(name: "Passport", place: nil)
        let (maker, clock, folder) = try backupMaker()
        guard case .wrote = await maker.runIfDue(store: store) else { return XCTFail("The first backup is due straight away") }
        XCTAssertEqual(backupFiles(folder).count, 1)
        for days in [1.0, 3.0, 6.9] {
            clock.now = Date(timeIntervalSince1970: 1_800_000_000).addingTimeInterval(days * 86_400)
            guard case .skipped = await maker.runIfDue(store: store) else { return XCTFail("Not due after \(days) days") }
        }
        clock.now = Date(timeIntervalSince1970: 1_800_000_000).addingTimeInterval(7 * 86_400)
        guard case .wrote = await maker.runIfDue(store: store) else { return XCTFail("Due after a week") }
        XCTAssertEqual(backupFiles(folder).count, 2)
        guard case .skipped = await maker.runIfDue(store: store) else { return XCTFail("Never twice in a day") }
        XCTAssertEqual(maker.lastBackup, clock.now)
        // "Back up now" doesn't wait for the week, or for the switch. Settings says what the last one holds.
        XCTAssertEqual(maker.defaults.string(forKey: AutomaticBackups.contentsKey), "1 thing")
        XCTAssertEqual(maker.defaults.object(forKey: AutomaticBackups.localKey) as? Bool, false, "And where it went: this folder isn't the phone's own")
        clock.now = clock.now.addingTimeInterval(60); maker.enabled = false
        try store.addItem(name: "Keys")
        guard case .skipped = await maker.runIfDue(store: store) else { return XCTFail("Switched off") }
        guard case .wrote = await maker.run(store: store) else { return XCTFail("Asked for, so it's saved") }
        XCTAssertEqual(backupFiles(folder).count, 3); XCTAssertEqual(maker.lastBackup, clock.now)
        XCTAssertEqual(maker.defaults.string(forKey: AutomaticBackups.contentsKey), "2 things")
        guard case .skipped = try await maker.run(store: LocaliserStore(inMemory: true)) else { return XCTFail("An empty notebook is never backed up") }
    }

    /// A weekly backup that couldn't be saved (iCloud Drive full, say) is shown in Settings until one works (M64 audit).
    func testAFailedAutomaticBackupIsRememberedUntilOneWorks() async throws {
        let store = try LocaliserStore(inMemory: true)
        _ = try store.addItem(name: "Passport", place: nil)
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let (maker, clock, _) = try backupMaker(at: start)
        var full = maker
        full.write = { _, _ in throw CocoaError(.fileWriteOutOfSpace) }
        guard case .failed = await full.runIfDue(store: store) else { return XCTFail("The write fails") }
        XCTAssertEqual(maker.lastFailure, start, "Settings can say the backup didn't save")
        XCTAssertNil(maker.lastBackup, "No backup date is made up")
        clock.now = start.addingTimeInterval(AutomaticBackups.retryGap)
        guard case .wrote = await maker.runIfDue(store: store) else { return XCTFail("It tries again the next day") }
        XCTAssertNil(maker.lastFailure, "A backup that works clears it")
        XCTAssertEqual(maker.lastBackup, clock.now)
    }

    func testAutomaticBackupsKeepTheNewestFive() async throws {
        let store = try LocaliserStore(inMemory: true)
        _ = try store.addItem(name: "Passport", place: nil)
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let (maker, clock, folder) = try backupMaker(at: start)
        for week in 0..<8 {
            clock.now = start.addingTimeInterval(Double(week) * 7 * 86_400)
            guard case .wrote = await maker.runIfDue(store: store) else { return XCTFail("Week \(week) should write") }
        }
        let files = backupFiles(folder)
        XCTAssertEqual(files.count, 5)
        XCTAssertEqual(maker.saved().map(\.date), (3..<8).reversed().map { start.addingTimeInterval(Double($0) * 7 * 86_400) }, "The five newest stay, newest first")
        XCTAssertEqual(files, files.sorted(), "Names sort by date")
    }

    /// Automatic backups are free for everyone (pricing change, Dec 2026). Only the switch stops them, and it never
    /// deletes a backup that was already saved.
    func testTheSwitchStopsNewBackupsButKeepsOldOnes() async throws {
        let store = try LocaliserStore(inMemory: true)
        _ = try store.addItem(name: "Passport", place: nil)
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let (maker, clock, folder) = try backupMaker(at: start)
        guard case .wrote = await maker.runIfDue(store: store) else { return XCTFail("A free notebook is backed up too") }
        let before = backupFiles(folder)
        clock.now = start.addingTimeInterval(30 * 86_400)
        maker.enabled = false
        guard case .skipped = await maker.runIfDue(store: store) else { return XCTFail("Switched off") }
        XCTAssertEqual(backupFiles(folder), before, "Saved backups are never deleted")
    }

    /// An empty notebook (a fresh install, or one that failed to load its records) is never backed up, so weekly
    /// copies of nothing can't push good backups out of the newest five.
    func testAnEmptyNotebookIsNotBackedUpOverGoodOnes() async throws {
        let store = try LocaliserStore(inMemory: true)
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let (maker, clock, folder) = try backupMaker(at: start)
        guard case .skipped = await maker.runIfDue(store: store) else { return XCTFail("Nothing to back up yet") }
        XCTAssertTrue(backupFiles(folder).isEmpty)
        XCTAssertNil(maker.lastBackup)
        let passport = try store.addItem(name: "Passport", place: nil)
        guard case .wrote = await maker.runIfDue(store: store) else { return XCTFail("The first thing is backed up the same day") }
        try store.deleteItem(passport)
        for week in 1...8 {
            clock.now = start.addingTimeInterval(Double(week) * 7 * 86_400)
            guard case .skipped = await maker.runIfDue(store: store) else { return XCTFail("Week \(week): an emptied notebook isn't backed up") }
        }
        XCTAssertEqual(backupFiles(folder).count, 1, "The backup with the passport in it stays")
    }

    /// When a notebook suddenly shrinks to under half its size, the last backup from before is kept beyond the newest
    /// five, so a mistake noticed weeks later can still be undone.
    func testASuddenShrinkKeepsTheLastFullBackup() async throws {
        let store = try LocaliserStore(inMemory: true)
        var things: [Belonging] = []
        for index in 0..<10 { things.append(try store.addItem(name: "Thing \(index)", place: nil)) }
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let (maker, clock, folder) = try backupMaker(at: start)
        guard case .wrote(let full) = await maker.runIfDue(store: store) else { return XCTFail() }
        for thing in things.dropFirst(2) { try store.deleteItem(thing) }
        for week in 1...7 {
            clock.now = start.addingTimeInterval(Double(week) * 7 * 86_400)
            guard case .wrote = await maker.runIfDue(store: store) else { return XCTFail("Week \(week) still writes") }
        }
        let files = backupFiles(folder)
        XCTAssertEqual(files.count, AutomaticBackups.keep + 1, "The newest five, and the full one")
        XCTAssertTrue(files.contains(full.lastPathComponent), "The backup from before the shrink is kept")
        let kept = try XCTUnwrap(maker.saved().first { $0.url.lastPathComponent == full.lastPathComponent })
        let file = try await AutomaticBackups.load(kept)
        XCTAssertEqual(file.records.filter { $0.entity == "Belonging" }.count, 10)
    }

    /// Places and history don't hide a loss: most of the things gone is a shrink however much else there is.
    func testLosingMostThingsCountsAmongManyPlaces() async throws {
        let store = try LocaliserStore(inMemory: true)
        var things: [Belonging] = []
        for index in 0..<10 { things.append(try store.addItem(name: "Thing \(index)")) }
        for index in 0..<30 { try store.addPlace(name: "Place \(index)") }
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let (maker, clock, folder) = try backupMaker(at: start)
        guard case .wrote(let full) = await maker.runIfDue(store: store) else { return XCTFail() }
        for thing in things.dropFirst(2) { try store.deleteItem(thing) }
        for week in 1...7 {
            clock.now = start.addingTimeInterval(Double(week) * 7 * 86_400)
            guard case .wrote = await maker.runIfDue(store: store) else { return XCTFail("Week \(week) still writes") }
        }
        XCTAssertEqual(backupFiles(folder).count, AutomaticBackups.keep + 1)
        XCTAssertTrue(backupFiles(folder).contains(full.lastPathComponent), "42 records are now 33, but 10 things are now 2")
    }

    /// After a reinstall, or on a second device that saves to the same iCloud Drive folder, nothing is remembered about the
    /// backups already there. A nearly empty notebook still can't push the full one out.
    func testANewInstallKeepsTheFullBackupItFinds() async throws {
        let full = try LocaliserStore(inMemory: true)
        for index in 0..<10 { _ = try full.addItem(name: "Thing \(index)", place: nil) }
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let (before, beforeClock, folder) = try backupMaker(at: start)
        for week in 0..<5 {
            beforeClock.now = start.addingTimeInterval(Double(week) * 7 * 86_400)
            guard case .wrote = await before.runIfDue(store: full) else { return XCTFail("Week \(week) should write") }
        }
        let fresh = try LocaliserStore(inMemory: true)
        _ = try fresh.addItem(name: "Passport", place: nil)
        let (after, afterClock, _) = try backupMaker(folder: folder, at: start)
        for week in 5..<15 {
            afterClock.now = start.addingTimeInterval(Double(week) * 7 * 86_400)
            guard case .wrote = await after.runIfDue(store: fresh) else { return XCTFail("Week \(week) should write") }
        }
        let files = backupFiles(folder)
        XCTAssertEqual(files.count, AutomaticBackups.keep + 1, "The newest five, and one full one")
        let kept = try XCTUnwrap(after.saved().last)
        let file = try await AutomaticBackups.load(kept)
        XCTAssertEqual(file.records.filter { $0.entity == "Belonging" }.count, 10)
        // Once the notebook has grown again, the old one goes like any other.
        for index in 0..<9 { _ = try fresh.addItem(name: "Again \(index)", place: nil) }
        afterClock.now = start.addingTimeInterval(15 * 7 * 86_400)
        _ = await after.runIfDue(store: fresh)
        XCTAssertEqual(backupFiles(folder).count, AutomaticBackups.keep)
    }

    /// Ordinary growth and small tidy-ups rotate normally: only a drop to under half keeps an extra file.
    func testSmallChangesRotateNormally() async throws {
        let store = try LocaliserStore(inMemory: true)
        var things: [Belonging] = []
        for index in 0..<10 { things.append(try store.addItem(name: "Thing \(index)", place: nil)) }
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let (maker, clock, folder) = try backupMaker(at: start)
        _ = await maker.runIfDue(store: store)
        try store.deleteItem(things[0]); try store.deleteItem(things[1])
        for week in 1...7 {
            clock.now = start.addingTimeInterval(Double(week) * 7 * 86_400)
            _ = await maker.runIfDue(store: store)
        }
        XCTAssertEqual(backupFiles(folder).count, AutomaticBackups.keep)
    }

    func testASavedBackupRestoresIntoAFreshNotebook() async throws {
        let store = try LocaliserStore(inMemory: true)
        _ = try store.addItem(name: "Passport", place: nil)
        let (maker, _, _) = try backupMaker()
        guard case .wrote = await maker.runIfDue(store: store) else { return XCTFail() }
        let saved = try XCTUnwrap(maker.saved().first)
        let file = try await AutomaticBackups.load(saved)
        let fresh = try LocaliserStore(inMemory: true)
        try fresh.validateBackup(file)
        try fresh.restore(file)
        XCTAssertEqual(fresh.items.map(\.name), ["Passport"])
    }

    func testAFailedWriteLeavesOlderBackupsAlone() async throws {
        let store = try LocaliserStore(inMemory: true)
        _ = try store.addItem(name: "Passport", place: nil)
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let (good, clock, folder) = try backupMaker(at: start)
        for week in 0..<5 {
            clock.now = start.addingTimeInterval(Double(week) * 7 * 86_400)
            _ = await good.runIfDue(store: store)
        }
        let before = backupFiles(folder)
        XCTAssertEqual(before.count, 5)
        struct DiskFull: Error {}
        var failing = good
        failing.write = { _, _ in throw DiskFull() }
        clock.now = start.addingTimeInterval(6 * 7 * 86_400)
        guard case .failed = await failing.runIfDue(store: store) else { return XCTFail("The write fails") }
        XCTAssertEqual(backupFiles(folder), before, "Nothing is pruned when the new one didn't land")
        guard case .skipped = await good.runIfDue(store: store) else { return XCTFail("A failed try isn't retried the same day") }
    }

    // MARK: Automatic backups off the main thread, and iCloud placeholders

    func testAPlaceholderNameParsesToTheSameDate() throws {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let name = AutomaticBackups.fileName(for: date)
        XCTAssertEqual(AutomaticBackups.date(fromFileName: name), date)
        XCTAssertEqual(AutomaticBackups.date(fromFileName: ".\(name).icloud"), date)
        XCTAssertEqual(AutomaticBackups.realName(ofPlaceholder: ".\(name).icloud"), name)
        XCTAssertNil(AutomaticBackups.realName(ofPlaceholder: name))
        XCTAssertNil(AutomaticBackups.date(fromFileName: ".Other file.json.icloud"))
        // The letters that keep two made in the same second apart. Anything else after the time isn't one of ours to tidy away.
        let tagged = AutomaticBackups.fileName(for: date, tag: "0A1B2C3D")
        XCTAssertEqual(AutomaticBackups.date(fromFileName: tagged), date)
        XCTAssertEqual(AutomaticBackups.date(fromFileName: ".\(tagged).icloud"), date)
        for other in ["copy", "2", "0A1B2C3Z", ""] { XCTAssertNil(AutomaticBackups.date(fromFileName: name.replacingOccurrences(of: ".json", with: " \(other).json")), other) }
    }

    func testPlaceholdersAreListedAndCountTowardsTheFiveKept() async throws {
        let store = try LocaliserStore(inMemory: true)
        _ = try store.addItem(name: "Passport", place: nil)
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let (maker, clock, folder) = try backupMaker(at: start)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Three weeks of backups made on another phone, not downloaded here yet.
        for week in 0..<3 {
            let name = AutomaticBackups.fileName(for: start.addingTimeInterval(Double(week - 3) * 7 * 86_400))
            try Data().write(to: folder.appendingPathComponent(".\(name).icloud"))
        }
        let listed = maker.saved()
        XCTAssertEqual(listed.count, 3)
        XCTAssertTrue(listed.allSatisfy(\.isPlaceholder))
        XCTAssertEqual(listed.first?.url.lastPathComponent, AutomaticBackups.fileName(for: start.addingTimeInterval(-7 * 86_400)))
        for week in 0..<4 {
            clock.now = start.addingTimeInterval(Double(week) * 7 * 86_400)
            guard case .wrote = await maker.runIfDue(store: store) else { return XCTFail("Week \(week) should write") }
        }
        // Four here and one placeholder make five. The two older ones can't be read yet, so they might be the only full
        // backups: they're left until they can be.
        let after = maker.saved()
        XCTAssertEqual(after.count, 7)
        XCTAssertEqual(after.prefix(5).filter(\.isPlaceholder).count, 1, "Placeholders count towards the five")
        // Downloaded, the older two hold no more than the notebook does, so they go at the next backup.
        let file = try Data(contentsOf: after[0].url)
        for old in after.suffix(2) {
            try FileManager.default.removeItem(at: old.fileURL)
            try file.write(to: old.url)
        }
        clock.now = start.addingTimeInterval(4 * 7 * 86_400)
        guard case .wrote = await maker.runIfDue(store: store) else { return XCTFail("The next week writes") }
        let later = maker.saved()
        XCTAssertEqual(later.filter { !$0.isPlaceholder }.count, 5, "Back to the newest five")
        XCTAssertEqual(later.filter(\.isPlaceholder).count, 1, "The last placeholder waits to be read too")
    }

    func testAPlaceholderThatCannotBeDownloadedSaysSo() async throws {
        let (maker, _, folder) = try backupMaker()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = AutomaticBackups.fileName(for: Date(timeIntervalSince1970: 1_800_000_000))
        try Data().write(to: folder.appendingPathComponent(".\(name).icloud"))
        let saved = try XCTUnwrap(maker.saved().first)
        do { _ = try await AutomaticBackups.load(saved); XCTFail("There is no real file to read") }
        catch { XCTAssertEqual(error.localizedDescription, "This backup is still downloading from iCloud. Try again in a moment.") }
    }

    func testTheBackupIsEncodedAndWrittenOffTheMainThread() async throws {
        let store = try LocaliserStore(inMemory: true)
        _ = try store.addItem(name: "Passport", place: nil)
        let before = store.items.map(\.name)
        let (maker, _, folder) = try backupMaker()
        let wroteOnMain = Locked(true)
        var checking = maker
        checking.write = { data, url in wroteOnMain.value = Thread.isMainThread; try data.write(to: url, options: .atomic) }
        guard case .wrote = await checking.runIfDue(store: store) else { return XCTFail("The backup is written") }
        XCTAssertFalse(wroteOnMain.value, "Writing happens off the main thread")
        XCTAssertEqual(store.items.map(\.name), before, "The notebook is unchanged")
        XCTAssertEqual(backupFiles(folder).count, 1)
    }

    func testTwoCallsAtLaunchWriteOnlyOneBackup() async throws {
        let store = try LocaliserStore(inMemory: true)
        _ = try store.addItem(name: "Passport", place: nil)
        let (maker, _, folder) = try backupMaker()
        async let first = maker.runIfDue(store: store)
        async let second = maker.runIfDue(store: store)
        var wrote = 0, skipped = 0
        for outcome in await [first, second] {
            switch outcome { case .wrote: wrote += 1; case .skipped: skipped += 1; case .failed(let error): XCTFail("\(error)") }
        }
        XCTAssertEqual([wrote, skipped], [1, 1])
        XCTAssertEqual(backupFiles(folder).count, 1)
    }

    /// Two phones can save to the same iCloud Drive folder, and the clock only counts seconds.
    func testTwoBackupsInTheSameSecondAreBothKept() async throws {
        let (maker, clock, folder) = try backupMaker()
        let full = try LocaliserStore(inMemory: true), small = try LocaliserStore(inMemory: true)
        for index in 0..<9 { try full.addItem(name: "Thing \(index)") }
        try small.addItem(name: "Only one")
        for store in [full, small] { guard case .wrote = await maker.run(store: store) else { return XCTFail("Both are written") } }
        XCTAssertEqual(backupFiles(folder).count, 2)
        XCTAssertEqual(maker.saved().map(\.date), [clock.now, clock.now])
        var contents: Set<String> = []
        for saved in maker.saved() { contents.insert(try await AutomaticBackups.load(saved).contents) }
        XCTAssertEqual(contents, ["9 things", "1 thing"])
    }

    /// A phone whose clock was once wrong can leave backups dated ahead of today. They never push out the one just made, or
    /// the good ones after it.
    func testBackupsDatedAheadOfTheClockNeverPushOutTheNewOnes() async throws {
        let store = try LocaliserStore(inMemory: true)
        _ = try store.addItem(name: "Passport")
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let (maker, clock, folder) = try backupMaker(at: start)
        for week in 100..<105 {
            clock.now = start.addingTimeInterval(Double(week) * 7 * 86_400)
            guard case .wrote = await maker.run(store: store) else { return XCTFail("Written with the clock wrong") }
        }
        var made: Set<String> = []
        for week in 0..<5 {
            clock.now = start.addingTimeInterval(Double(week) * 7 * 86_400)
            guard case .wrote(let url) = await maker.run(store: store) else { return XCTFail("Week \(week) should write") }
            made.insert(url.lastPathComponent)
            XCTAssertTrue(made.isSubset(of: backupFiles(folder)), "Week \(week): it said it was saved, so it has to be there")
            XCTAssertEqual(backupFiles(folder).count, AutomaticBackups.keep)
        }
        XCTAssertEqual(Set(backupFiles(folder)), made, "The wrongly dated ones are the first to go")
        let (fast, _, _) = try backupMaker(folder: folder, at: clock.now.addingTimeInterval(600))
        guard case .wrote(let other) = await fast.run(store: store), case .wrote = await maker.run(store: store) else { return XCTFail("Both are written") }
        XCTAssertTrue(backupFiles(folder).contains(other.lastPathComponent), "Another phone's clock a few minutes ahead isn't a wrong one")
    }

    final class Locked: @unchecked Sendable {
        private let lock = NSLock(); private var stored: Bool
        init(_ value: Bool) { stored = value }
        var value: Bool { get { lock.withLock { stored } } set { lock.withLock { stored = newValue } } }
    }
}
