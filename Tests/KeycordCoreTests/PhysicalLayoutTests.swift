import XCTest
@testable import KeycordCore

final class PhysicalLayoutTests: XCTestCase {
    func testEveryRowIsFifteenUnitsWide() {
        for layout in PhysicalLayout.allCases {
            // Row 0 is Esc and F1–F12 (13 units) in every layout.
            for (i, row) in KeyboardLayout.rows(for: layout).enumerated().dropFirst() {
                XCTAssertEqual(row.reduce(0) { $0 + $1.width }, 15, accuracy: 0.001, "\(layout) row \(i)")
            }
        }
    }

    func testEachLayoutHasItsOwnKeys() {
        func usages(_ l: PhysicalLayout) -> Set<UInt16> { Set(KeyboardLayout.rows(for: l).flatMap { $0.map(\.usage) }) }
        XCTAssertEqual(KeyboardLayout.rows(for: .ansi).map { $0.map(\.usage) }, KeyboardLayout.rows.map { $0.map(\.usage) })
        XCTAssertTrue(usages(.iso).isSuperset(of: [0x64, 0x32]), "the key left of Z and the one left of Return")
        XCTAssertFalse(usages(.ansi).contains(0x64))
        XCTAssertTrue(usages(.jis).isSuperset(of: [0x87, 0x89, 0x90, 0x91]), "ろ, ¥, かな and 英数")
        for l in PhysicalLayout.allCases {
            XCTAssertTrue(usages(l).isSuperset(of: [0x04, 0x1D, 0x2C, 0x28, 0x2A, 0xE1, 0xE3]), "\(l) has the basics")
        }
    }

    func testAppleISOKeyboardsSwapTheSectionKey() {
        let generic = KeyboardLayout.rows(for: .iso)
        let apple = KeyboardLayout.rows(for: .iso, appleISO: true)
        XCTAssertEqual(generic[1].first?.usage, 0x35, "a generic ISO board sends ` top left")
        XCTAssertEqual(apple[1].first?.usage, 0x64, "an Apple ISO board sends the § key as 0x64")
        XCTAssertEqual(apple[4][1].usage, 0x35)
    }

    func testTheLayoutIsGuessedFromKeysOnlyOneLayoutHas() {
        XCTAssertEqual(PhysicalLayout.guess(perKey: [0x04: 100]), .ansi)
        XCTAssertEqual(PhysicalLayout.guess(perKey: [0x04: 100, 0x64: 3]), .iso)
        XCTAssertEqual(PhysicalLayout.guess(perKey: [0x04: 100, 0x32: 1]), .iso)
        XCTAssertEqual(PhysicalLayout.guess(perKey: [0x04: 100, 0x90: 12, 0x64: 1]), .jis, "JIS keys win")
        XCTAssertEqual(PhysicalLayout.guess(perKey: [0x04: 100], fallback: .iso), .iso, "the Mac's own type when nothing tells")
    }
}
