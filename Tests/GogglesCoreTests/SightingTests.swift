import XCTest
@testable import GogglesCore

final class SightingTests: XCTestCase {
    func testTheLastQualityAndTheBestAreKept() {
        var seen: [String: Sighting] = [:]
        seen.take(Sighting(day: "2026-12-01", quality: 188), of: "ash-wand")
        seen.take(Sighting(day: "2026-12-02", quality: 170), of: "ash-wand")
        XCTAssertEqual(seen["ash-wand"], Sighting(day: "2026-12-02", quality: 170, best: 188))
        // The first look at an adorned item gives no quality.
        seen.take(Sighting(day: "2026-12-03"), of: "ash-wand")
        XCTAssertEqual(seen["ash-wand"], Sighting(day: "2026-12-03", quality: 170, best: 188))
    }

    func testAnOlderSightingFromAFileDoesNotTakeTheNewersPlace() {
        let here = Sighting(day: "2026-12-10", quality: 180)
        XCTAssertEqual(here.taking(Sighting(day: "2026-12-01", quality: 192)), Sighting(day: "2026-12-10", quality: 180, best: 192))
    }
}
