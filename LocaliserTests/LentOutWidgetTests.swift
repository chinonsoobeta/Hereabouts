import XCTest
@testable import Localiser

final class LentOutRowTests: XCTestCase {
    private let locale = Locale(identifier: "en_US")
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }
    private func date(_ month: Int, _ day: Int) -> Date { calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: 12))! }
    private func record(_ name: String, to person: String = "Sam", since: Date, askBack: String? = nil) -> LentOutRecord {
        LentOutRecord(name: name, person: person, since: since, askBackDay: askBack)
    }

    func testRowsWithNoDateAreNewestFirstAndStopAtTheLimit() {
        let records = [record("Ladder", since: date(9, 1)), record("Drill", since: date(10, 3)), record("Tent", since: date(8, 20)),
                       record("Book", since: date(10, 20)), record("Pump", since: date(7, 4))]
        let rows = LentOutRows.rows(records, limit: 4, locale: locale, calendar: calendar)
        XCTAssertEqual(rows.map(\.title), ["Book", "Drill", "Ladder", "Tent"])
        XCTAssertEqual(LentOutRows.rows(records, locale: locale, calendar: calendar).count, 4, "Four rows is what fits")
    }

    /// Four newer loans never push out the one that's overdue.
    func testWhatToAskForSoonestComesFirst() {
        let records = [record("Book", since: date(12, 10)), record("Tent", since: date(12, 6), askBack: "2026-12-18"),
                       record("Pump", since: date(12, 9), askBack: "not a day"), record("Charger", since: date(12, 4), askBack: "2026-12-13"),
                       record("Ladder", since: date(11, 10), askBack: "2026-12-02"), record("Camera", since: date(12, 1), askBack: "2026-12-11")]
        XCTAssertEqual(LentOutRows.rows(records, locale: locale, calendar: calendar).map(\.title), ["Ladder", "Camera", "Charger", "Tent"])
        XCTAssertEqual(LentOutRows.rows(records, limit: 6, locale: locale, calendar: calendar).map(\.title).suffix(2), ["Book", "Pump"], "No date, or one that doesn't read: newest first, at the end")
        let sameDay = [record("Saw", since: date(11, 1), askBack: "2026-12-11"), record("Drill", since: date(11, 5), askBack: "2026-12-11")]
        XCTAssertEqual(LentOutRows.rows(sameDay, locale: locale, calendar: calendar).map(\.title), ["Drill", "Saw"])
    }

    func testSinceAndAskBackDatesAreWrittenForThePhone() {
        let row = LentOutRows.rows([record("Drill", since: date(10, 3), askBack: "2026-11-12")], locale: locale, calendar: calendar)[0]
        XCTAssertEqual(row.sinceText, "Since Oct 3")
        XCTAssertEqual(row.askBackText, "Ask for it back Nov 12")
        let none = LentOutRows.rows([record("Drill", since: date(10, 3))], locale: locale, calendar: calendar)[0]
        XCTAssertNil(none.askBackText)
        let bad = LentOutRows.rows([record("Drill", since: date(10, 3), askBack: "not a day")], locale: locale, calendar: calendar)[0]
        XCTAssertNil(bad.askBackText, "A date that doesn't read is left out")
    }

    func testNothingLentOutGivesNoRows() {
        XCTAssertTrue(LentOutRows.rows([], locale: locale, calendar: calendar).isEmpty)
    }
}

@MainActor final class LentOutReaderTests: XCTestCase {
    private nonisolated(unsafe) var folder: URL!
    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("LentOut-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: folder) }

    func testReadsWhoHasWhatFromTheNotebookFile() throws {
        let url = folder.appendingPathComponent("Localiser.sqlite")
        let day = CalendarDay(.now).adding(days: 10)!
        do {
            let store = try LocaliserStore(url: url)
            let drill = try store.addItem(name: "Drill")
            try store.lend(drill, to: "Sam", askBackOn: day)
            let diary = try store.addItem(name: "Diary", isPrivate: true)
            try store.lend(diary, to: "Mum", askBackOn: nil, on: Date(timeIntervalSinceNow: -86_400))
            let book = try store.addItem(name: "Book")
            try store.lend(book, to: "Kim", askBackOn: nil, on: Date(timeIntervalSinceNow: -2 * 86_400))
            let back = try store.addItem(name: "Tent")
            try store.lend(back, to: "Ana", askBackOn: CalendarDay(.now))
            try store.gotBack(back)
            _ = try store.addItem(name: "Torch")
            let archived = try store.addItem(name: "Ladder")
            try store.lend(archived, to: "Jo", askBackOn: nil)
            archived.archived = true
            try store.save()
        }
        let records = LentOutReader.records(at: url)
        XCTAssertEqual(records.map(\.person), ["Sam", "Kim"], "Newest first; returned, archived, private and at-home things are left out")
        XCTAssertEqual(records.first?.name, "Drill")
        XCTAssertEqual(records.first?.askBackDay, day.stored)
        XCTAssertNil(records.last?.askBackDay)
        XCTAssertFalse("\(records)".contains("Diary") || "\(records)".contains("Mum"), "Neither a private thing nor who has it is read out of the file")
    }

    func testAMissingOrUnreadableNotebookGivesNoRows() throws {
        XCTAssertTrue(LentOutReader.records(at: folder.appendingPathComponent("None.sqlite")).isEmpty)
        let junk = folder.appendingPathComponent("Junk.sqlite")
        try Data("not a database".utf8).write(to: junk)
        XCTAssertTrue(LentOutReader.records(at: junk).isEmpty)
    }

    func testReadingNeverChangesTheNotebook() throws {
        let url = folder.appendingPathComponent("Localiser.sqlite")
        do { let store = try LocaliserStore(url: url); try store.lend(try store.addItem(name: "Drill"), to: "Sam", askBackOn: nil) }
        let before = try Data(contentsOf: url)
        _ = LentOutReader.records(at: url)
        XCTAssertEqual(try Data(contentsOf: url), before)
    }
}
