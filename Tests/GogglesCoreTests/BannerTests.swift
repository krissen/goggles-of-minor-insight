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
}
