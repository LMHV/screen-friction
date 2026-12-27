import XCTest
@testable import ScreenFriction

final class AppNameSanitizerTests: XCTestCase {
    func testEmptyOrInvalidInputDefaultsToBinance() {
        XCTAssertEqual(AppNameSanitizer.sanitize(nil), "Binance")
        XCTAssertEqual(AppNameSanitizer.sanitize(""), "Binance")
        XCTAssertEqual(AppNameSanitizer.sanitize("   \t\n "), "Binance")
        XCTAssertEqual(AppNameSanitizer.sanitize("!!!@@@###"), "Binance")
    }

    func testSanitizeStripsDisallowedPunctuationAndCollapsesWhitespace() {
        XCTAssertEqual(AppNameSanitizer.sanitize("  Tik   Tok!! "), "Tik Tok")
        XCTAssertEqual(AppNameSanitizer.sanitize("My_App-2026"), "My_App-2026")
        XCTAssertEqual(AppNameSanitizer.sanitize("Binance\nPro"), "Binance Pro")
    }

    func testSanitizeCapsLengthAt40Characters() {
        let raw = String(repeating: "A", count: 55)
        let sanitized = AppNameSanitizer.sanitize(raw)
        XCTAssertEqual(sanitized.count, 40)
        XCTAssertEqual(sanitized, String(repeating: "A", count: 40))
    }

    func testPassKeyNormalizesCaseWhitespaceAndPunctuation() {
        XCTAssertEqual(AppNameSanitizer.passKey(for: "Binance"), "binance")
        XCTAssertEqual(AppNameSanitizer.passKey(for: "binance"), "binance")
        XCTAssertEqual(AppNameSanitizer.passKey(for: "  BINANCE!! "), "binance")
        XCTAssertEqual(AppNameSanitizer.passKey(for: "Tik Tok"), "tik-tok")
        XCTAssertEqual(AppNameSanitizer.passKey(for: "---"), "binance")
    }
}
