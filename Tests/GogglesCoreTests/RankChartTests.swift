import XCTest
@testable import GogglesCore

final class RankChartTests: XCTestCase {
    private func points(_ values: [Double]) -> [RankChart.Point] {
        values.enumerated().map { RankChart.Point(date: Date(timeIntervalSince1970: Double($0.offset) * 86_400), value: $0.element) }
    }

    func testLinesThatLieOnEachOtherTheWholeTimeAreOne() {
        let merged = RankChart.merged([("a", points([26, 26])), ("b", points([44, 51])), ("c", points([26, 26])), ("d", points([44, 44])), ("e", [])])
        XCTAssertEqual(merged.map(\.names), [["a", "c"], ["b"], ["d"]])
        XCTAssertEqual(merged.sorted { RankChart.above($0, $1, reversed: false) }.map(\.names.first), ["b", "d", "a"])
        XCTAssertEqual(merged.sorted { RankChart.above($0, $1, reversed: true) }.map(\.names.first), ["a", "d", "b"])
    }

    func testChangeCountsFromTheFirstValueThatIsNotZero() {
        XCTAssertEqual(RankChart.change([0, 50, 100]), [-100, 0, 100])
    }
}
