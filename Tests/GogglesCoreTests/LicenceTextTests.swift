import XCTest
@testable import GogglesCore

final class LicenceTextTests: XCTestCase {
    /// MIT and OFL both ask for the copyright notice and the licence to go with the app.
    func testTheNoticesKeepEveryCopyrightAndLicence() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../THIRD-PARTY-NOTICES.md")
        let shown = LicenceText.paragraphs(try String(contentsOf: file, encoding: .utf8))
        let all = shown.joined(separator: "\n")
        for part in ["Copyright (c) 2024-2026 67au", "The above copyright notice and this permission notice shall be included",
                     "Natanael Gama", "The Merriweather Project Authors", "SIL OPEN FONT LICENSE Version 1.1", "OTHER DEALINGS IN THE FONT SOFTWARE."] {
            XCTAssertTrue(all.contains(part), part)
        }
        XCTAssertEqual(shown.first, "Third-party notices")
        XCTAssertFalse(shown.contains { $0.contains("```") || $0.contains("\n") })
    }
}
