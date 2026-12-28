import XCTest
@testable import GogglesCore

final class KeyboardTextTests: XCTestCase {
    func testTextFollowsTheGivenLanguageAndFallsBackToTheEnglishKey() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).bundle")
        defer { try? FileManager.default.removeItem(at: root) }
        let swedish = root.appendingPathComponent("sv.lproj")
        try FileManager.default.createDirectory(at: swedish, withIntermediateDirectories: true)
        try "\"Clear\" = \"Rensa\";".write(to: swedish.appendingPathComponent("Localizable.strings"), atomically: true, encoding: .utf8)
        let bundle = try XCTUnwrap(Bundle(url: root))
        XCTAssertEqual(KeyboardText.of("Clear", in: "sv", from: bundle), "Rensa")
        XCTAssertEqual(KeyboardText.of("Shift", in: "sv", from: bundle), "Shift")
        XCTAssertEqual(KeyboardText.of("Clear", in: "en", from: bundle), "Clear")
        XCTAssertEqual(KeyboardText.of("Clear", in: nil, from: bundle), "Clear")
    }
}
