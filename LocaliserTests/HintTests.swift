import XCTest
@testable import Localiser

/// One-time hints are cards in the list with their own buttons, never bubbles hanging from the top of the screen (owner, 14 November).
final class HintTests: XCTestCase {
    private func freshDefaults() throws -> UserDefaults {
        try XCTUnwrap(UserDefaults(suiteName: "HintTests.\(UUID().uuidString)"))
    }

    func testEachHintShowsUntilItIsDismissedOrUsed() throws {
        let defaults = try freshDefaults()
        XCTAssertTrue(Hint.allCases.allSatisfy { $0.isShown(in: defaults) }, "Every hint starts out showing")
        Hint.move.dismiss(in: defaults)
        XCTAssertFalse(Hint.move.isShown(in: defaults), "Dismissed, or used, it stays gone")
        XCTAssertTrue(Hint.leaving.isShown(in: defaults), "Dismissing one leaves the others")
        XCTAssertEqual(Set(Hint.allCases.map(\.key)).count, Hint.allCases.count)
    }

    func testMovedItOnlyShowsBesideAMoveButton() throws {
        let defaults = try freshDefaults()
        XCTAssertTrue(Hint.suggestsMove(hasPlace: true, archived: false, in: defaults))
        XCTAssertFalse(Hint.suggestsMove(hasPlace: false, archived: false, in: defaults), "Without a place the button says Choose a place, not Move")
        XCTAssertFalse(Hint.suggestsMove(hasPlace: true, archived: true, in: defaults))
        Hint.move.dismiss(in: defaults)
        XCTAssertFalse(Hint.suggestsMove(hasPlace: true, archived: false, in: defaults))
    }

    func testNoHintIsABubbleFromTheTopOfTheScreen() throws {
        let app = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Localiser")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil)).compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
        XCTAssertFalse(files.isEmpty)
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            for bubble in ["popoverTip(", "TipView(", "import TipKit"] {
                XCTAssertFalse(source.contains(bubble), "\(file.lastPathComponent) uses \(bubble)")
            }
        }
    }
}
