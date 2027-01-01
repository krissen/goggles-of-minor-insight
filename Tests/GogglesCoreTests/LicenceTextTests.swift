import XCTest
@testable import GogglesCore

final class LicenceTextTests: XCTestCase {
    private let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../THIRD-PARTY-NOTICES.md")

    /// MIT and OFL both ask for the copyright notice and the whole licence to go with the app. The page has one row
    /// for each of the two sections, in this order.
    func testTheNoticesKeepEveryCopyrightAndTheWholeOfEachLicence() throws {
        let markdown = try String(contentsOf: file, encoding: .utf8)
        let shown = LicenceText.sections(markdown)
        XCTAssertEqual(shown.map(\.title), ["OrnaCodex (YACO)", "Cinzel Decorative and Merriweather Sans"])
        XCTAssertTrue(shown[0].licence.contains("Copyright (c) 2024-2026 67au"))
        XCTAssertEqual(shown[1].copyrights.count, 2)
        XCTAssertTrue(shown[1].copyrights[0].contains("Natanael Gama"))
        XCTAssertTrue(shown[1].copyrights[1].contains("The Merriweather Project Authors"))
        // Every word between the fences is shown, in order; only the rules of dashes go.
        let words = { (text: String) in text.split(whereSeparator: \.isWhitespace).filter { !$0.allSatisfy { $0 == "-" } } }
        let fenced = markdown.components(separatedBy: "```").enumerated().filter { $0.offset % 2 == 1 }.map { String($0.element.dropFirst("text".count)) }
        XCTAssertEqual(words(shown.flatMap(\.licence).joined(separator: " ")), words(fenced.joined(separator: " ")))
    }
}
