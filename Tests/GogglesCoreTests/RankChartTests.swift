import XCTest
@testable import GogglesCore

final class RankChartTests: XCTestCase {
    private func points(_ values: [Double]) -> [RankChart.Point] {
        values.enumerated().map { RankChart.Point(date: Date(timeIntervalSince1970: Double($0.offset) * 86_400), value: $0.element) }
    }

    func testAutoDrawsValuesWhereTheyShowTheChange() {
        // Two lines at rank 1 beside one that moves from 44 to 51.
        XCTAssertFalse(RankChart.drawsChange([[1, 1], [1, 1], [44, 51], [65, 65]], preset: "own"))
    }

    func testAutoDrawsChangeWhereValuesLookFlat() {
        XCTAssertTrue(RankChart.drawsChange([[2500, 2516], [120, 122], [7000, 7900]], preset: "RANKINGS"))
    }

    func testAutoDrawsValuesWhenBothAreEquallyGood() {
        XCTAssertFalse(RankChart.drawsChange([[5, 10]], preset: "own"))
        XCTAssertFalse(RankChart.drawsChange([[1, 1], [100, 100]], preset: "own"))
        XCTAssertFalse(RankChart.drawsChange([], preset: "own"))
    }

    func testAutoIsFixedForFivePresets() {
        let apart: [[Double]] = [[2500, 2516], [120, 122], [7000, 7900]]
        XCTAssertEqual(["PLAYER", "EVENTS", "ANGUISH"].map { RankChart.drawsChange(apart, preset: $0) }, [false, false, false])
        XCTAssertEqual(["GUILDS", "STATISTICS"].map { RankChart.drawsChange([[5, 10]], preset: $0) }, [true, true])
        XCTAssertEqual(["Changed", "own", "OTHER"].map { RankChart.drawsChange(apart, preset: $0) }, [true, true, true])
    }

    func testAPresetLeavesOutWhatTheLatestMeasurementOfItsHeadingLacks() {
        let days = [RankLog.Measurement(day: "2026-12-27", stats: ["Bosses slain": "1", "Roccac clain": "1", "Global Rank": "#9"]),
                    RankLog.Measurement(day: "2026-12-28", stats: ["Bosses slain": "2", "Global Rank": "#8"]),
                    RankLog.Measurement(day: "2026-12-29", stats: ["Global Rank": "#7"])]
        XCTAssertEqual(RankChart.current(["Bosses slain", "Roccac clain"], in: days), ["Bosses slain"])
        XCTAssertEqual(RankChart.current(["Global Rank"], in: days), ["Global Rank"])
    }

    func testAPresetIsKnownByItsLines() {
        let presets = [(name: "EVENTS", labels: ["a", "b"]), (name: "Changed", labels: ["b"])]
        XCTAssertEqual([["b", "a"], ["b"], ["a"], []].map { RankChart.preset(of: $0, in: presets) }, ["EVENTS", "Changed", "own", "own"])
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

    func testTheScaleIsKeptForEachPreset() {
        var kept = RankChart.keeping("change", of: "EVENTS", in: "")
        kept = RankChart.keeping("values", of: "own", in: kept)
        kept = RankChart.keeping("auto", of: "EVENTS", in: kept)
        XCTAssertEqual([RankChart.scale(of: "EVENTS", in: kept), RankChart.scale(of: "own", in: kept), RankChart.scale(of: "GUILDS", in: kept)], ["auto", "values", nil])
    }

    func testALengthOfTimeIsNotANumber() {
        let day = RankLog.Measurement(day: "2027-01-02", stats: ["a": "85d", "b": "84d, 22h", "c": "5h", "d": "2 464 687m", "e": "Rank 65"])
        XCTAssertEqual(["a", "b", "c", "d", "e"].map(day.number), [nil, nil, nil, 2_464_687, 65])
    }
}
