import Foundation
import SQLite3

/// One lent-out thing, as the widget needs it. Plain Foundation only: the app and the widget both
/// compile this file, so the rows are built one way.
struct LentOutRecord: Equatable, Sendable {
    var name: String
    var person: String
    var since: Date
    /// The ask-back day as stored, "2026-11-12", if one was set.
    var askBackDay: String?
}

struct LentOutRow: Equatable, Identifiable, Sendable {
    var id: Int
    var title: String
    var person: String
    var sinceText: String
    var askBackText: String?
}

enum LentOutRows {
    /// The widget's kind, for `WidgetCenter.reloadTimelines(ofKind:)`.
    static let widgetKind = "dev.hereabouts.app.widget.lentout"
    /// What fits in a medium widget.
    static let fits = 4

    /// What to ask for soonest first, so an overdue loan never drops off; then the ones with no date, newest first. At most
    /// `limit`.
    static func rows(_ records: [LentOutRecord], limit: Int = fits, locale: Locale = .current, calendar: Calendar = .current) -> [LentOutRow] {
        func written(_ date: Date) -> String { date.formatted(Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).month(.abbreviated).day()) }
        let ordered = records.map { (record: $0, askBack: askBackDate($0.askBackDay, calendar: calendar)) }.sorted { one, other in
            let (first, second) = (one.askBack ?? .distantFuture, other.askBack ?? .distantFuture)
            if first != second { return first < second }
            return one.record.since != other.record.since ? one.record.since > other.record.since : one.record.name < other.record.name
        }
        return ordered.prefix(limit).enumerated().map { index, loan in
            let record = loan.record
            return LentOutRow(id: index,
                              title: record.name,
                              person: record.person,
                              sinceText: String(localized: "Since \(written(record.since))"),
                              askBackText: loan.askBack.map { String(localized: "Ask for it back \(written($0))") })
        }
    }

    private static func askBackDate(_ stored: String?, calendar: Calendar) -> Date? {
        guard let parts = stored?.split(separator: "-", omittingEmptySubsequences: false).map({ Int($0) }), parts.count == 3,
              let year = parts[0], let month = parts[1], let day = parts[2] else { return nil }
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        guard let date = gregorian.date(from: DateComponents(year: year, month: month, day: day, hour: 12)),
              gregorian.component(.day, from: date) == day, gregorian.component(.month, from: date) == month else { return nil }
        return date
    }
}

/// Reads who has what out of the notebook file. The widget calls this; it opens the file read-only
/// and never writes. A private thing isn't read at all, so neither its name nor who has it can show.
enum LentOutReader {
    static func records(at url: URL) -> [LentOutRecord] {
        var db: OpaquePointer?
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let db else { sqlite3_close(db); return [] }
        defer { sqlite3_close(db) }
        let sql = """
            SELECT b.ZNAME, b.ZLENTTO, b.ZLENTAT,
                   (SELECT MIN(d.ZDAYSTRING) FROM ZDEADLINE d WHERE d.ZITEM = b.Z_PK AND d.ZKINDRAW = 'askBack' AND d.ZDECISIONRAW = 'open')
            FROM ZBELONGING b
            WHERE b.ZLENTTO IS NOT NULL AND b.ZLENTTO != '' AND b.ZLENTAT IS NOT NULL AND b.ZARCHIVED = 0 AND IFNULL(b.ZISPRIVATE, 0) = 0
            ORDER BY b.ZLENTAT DESC
            """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(statement) }
        func text(_ column: Int32) -> String? { sqlite3_column_text(statement, column).map { String(cString: $0) } }
        var records: [LentOutRecord] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            records.append(LentOutRecord(name: text(0) ?? "", person: text(1) ?? "",
                                         since: Date(timeIntervalSinceReferenceDate: sqlite3_column_double(statement, 2)), askBackDay: text(3)))
        }
        return records
    }

    /// Where the widget finds the notebook: the App Group folder, the same file the app moves it to.
    static func groupStoreURL(group: String) -> URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?.appendingPathComponent("Library/Application Support/Localiser.sqlite")
    }
}
