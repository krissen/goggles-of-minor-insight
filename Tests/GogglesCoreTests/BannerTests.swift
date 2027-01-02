import XCTest
@testable import GogglesCore

final class BannerTests: XCTestCase {
    /// A one pixel GIF: any picture the phone reads will do.
    private let picture = Data(base64Encoded: "R0lGODlhAQABAIAAAP///wAAACH5BAEAAAAALAAAAAABAAEAAAICRAEAOw==")!
    private struct File: Codable { var banner: Data? }

    func testBannerWrittenToAFileAndReadBack() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let export = folder.appendingPathComponent("export.json"), banner = folder.appendingPathComponent("banner.jpg")
        try JSONEncoder().encode(File(banner: picture)).write(to: export)
        let read = try JSONDecoder().decode(File.self, from: Data(contentsOf: export))

        XCTAssertFalse(Banner.replaces(at: banner, with: read.banner), "a phone without one loses nothing")
        XCTAssertTrue(Banner.restore(read.banner, to: banner))
        XCTAssertEqual(try Data(contentsOf: banner), picture)
        XCTAssertFalse(Banner.replaces(at: banner, with: read.banner), "the same one is no loss")

        try Data("another".utf8).write(to: banner)
        XCTAssertTrue(Banner.replaces(at: banner, with: read.banner))
    }

    func testAnOldFileAndBytesThatAreNoPictureChangeNothing() throws {
        let banner = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try picture.write(to: banner)
        defer { try? FileManager.default.removeItem(at: banner) }
        let old = try JSONDecoder().decode(File.self, from: Data("{}".utf8))
        for file in [old.banner, Data("not a picture".utf8)] {
            XCTAssertFalse(Banner.replaces(at: banner, with: file))
            XCTAssertFalse(Banner.restore(file, to: banner))
        }
        XCTAssertEqual(try Data(contentsOf: banner), picture)
    }

    private typealias Row = (left: Double, right: Double, y: Double, text: String)
    /// The places are from a recording of 2027-01-01; the name is invented.
    private let atRest: [Row] = [(0.069, 0.293, 0.221, "Achievements"), (0.369, 0.625, 0.224, "Player Record"), (0.710, 0.918, 0.221, "Leaderboards"),
                                 (0.214, 0.780, 0.361, "ALDERBRANCH"), (0.293, 0.707, 0.412, "Deity Ara · Oracle · 11"), (0.584, 0.735, 0.460, "100K")]
    private func place(_ rows: [Row], width: Double = 1206, height: Double = 2622) -> Banner.Place { Banner.place(rows, width: width, height: height) }

    func testTheBannerIsCutOutBelowTheTabs() {
        guard case let .at(banner) = place(atRest) else { return XCTFail("at rest") }
        XCTAssertEqual([banner.minX, banner.minY, banner.width, banner.height].map { $0.rounded() }, [40, 686, 1126, 446])
        // Scrolled a little, the tabs and the banner move together.
        guard case let .at(scrolled) = place(atRest.map { ($0.left, $0.right, $0.y - 0.09, $0.text) }) else { return XCTFail("scrolled") }
        XCTAssertEqual(banner.minY - scrolled.minY, 0.09 * 2622, accuracy: 1)
    }

    /// The tabs as the game sets them on other phones, if it keeps the margins of 13 points and the gaps of 6: that is not seen on any.
    func testOtherWidthsOfPhones() {
        for points in [375.0, 393, 402, 430, 440] {
            let tab = (points - 37.2) / 3.04, (first, last) = ((13 + tab / 2) / points, (points - 13 - tab / 2) / points)
            let rows: [Row] = [(first - 0.11, first + 0.11, 0.22, "Achievements"), (0.37, 0.626, 0.22, "Player Record"),
                               (last - 0.104, last + 0.104, 0.22, "Leaderboards"), (0.3, 0.7, 0.41, "Deity Ara")]
            guard case .at = place(rows, width: points * 3, height: points * 6.52) else { return XCTFail("\(points)") }
        }
    }

    /// Seen on the phone (#180): the picture was saved while the game was moved aside by a swipe to another app.
    func testAPageOnTheMoveIsNotCutOut() {
        for part in [0.1, 0.25, 0.5, 1] {
            let scale = 1 - 0.09 * part, shift = -0.083 * part
            XCTAssertEqual(place(atRest.map { ((($0.left - 0.5) * scale + 0.5 + shift), ($0.right - 0.5) * scale + 0.5 + shift, ($0.y - 0.5) * scale + 0.5, $0.text) }), .askew, "\(part)")
        }
        // Before the page has drawn the banner.
        XCTAssertEqual(place(Array(atRest.prefix(3))), .askew)
    }

    func testAnotherTabHasNoBanner() {
        let achievements: [Row] = [(0.047, 0.312, 0.221, "Achievements"), (0.388, 0.603, 0.222, "Player Record"), (0.710, 0.918, 0.221, "Leaderboards"),
                                   (0.3, 0.7, 0.40, "Reward")]
        XCTAssertEqual(place(achievements), .none)
        XCTAssertEqual(place(Array(atRest.dropFirst())), .none)
    }
}
