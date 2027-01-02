// What Auto draws on the Record page with different limits for a line that looks flat (RankChart.flat), from a
// rank.json of the app's: for each preset and time today, and for the rankings on every day they were measured.
//
//   swiftc -parse-as-library -o local/measure_chart Sources/GogglesCore/*.swift tools/measure_chart.swift
//   local/measure_chart RANK.json                                              (run from the repository root)
//
// In the first table each cell is what Auto draws (fixed for five presets, whatever the limit), V for values and C for change, and after it the changed lines that
// still look flat, under the limit of the column. In the second the flat lines are added up over the days, beside what
// always values and always change would leave, and how often Auto changes scale from one day to the next.

import Foundation

// The catalog that this build has no bundle for, and never opens.
extension Bundle { static var module: Bundle { .main } }

@main struct MeasureChart {
    static func main() {
        let usage = "usage: measure_chart RANK.json    (run from the repository root)"
        let arguments = Array(CommandLine.arguments.dropFirst())
        if arguments.contains("-h") || arguments.contains("--help") {
            print(usage)
            exit(0)
        }
        guard arguments.count == 1, !arguments[0].hasPrefix("-"), let data = FileManager.default.contents(atPath: arguments[0]),
              let log = try? JSONDecoder().decode(RankLog.self, from: data), !log.measurements.isEmpty else {
            print(usage)
            exit(2)
        }
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd"
        let days = log.measurements.compactMap { day in format.date(from: day.day).map { (date: $0, day: day) } }
        let ranks = [RankLog.global, RankLog.regional, RankLog.competitive]
        let numbers = Set(days.flatMap { at in at.day.stats.keys.filter { at.day.number($0) != nil } })
        let heading: (String) -> String = { ranks.contains($0) ? "RANKINGS" : log.sections?[$0] ?? "" }
        let grouped: [String: [String]] = Dictionary(grouping: numbers.sorted(), by: heading)
        var presets: [(name: String, labels: [String])] = grouped.keys.sorted().map { ($0, RankChart.current(grouped[$0]!, in: log.measurements)) }
        presets.append(("Changed", numbers.sorted().filter { label in
            let values = days.compactMap { $0.day.number(label) }
            return values.count > 1 && values[values.count - 1] != values[values.count - 2]
        }))
        let times: [(name: String, days: Double?)] = [("1M", 31), ("3M", 92), ("6M", 183), ("1Y", 366), ("All", nil)]
        // The lines as the chart has them at the end of that day: a regional rank is one line for each region.
        func lines(_ labels: [String], _ time: Double?, until: Date) -> [[Double]] {
            let within = days.filter { at in at.date <= until && (time.map { at.date >= until.addingTimeInterval(-86400 * $0) } ?? true) }
            return labels.flatMap { label in
                let values = within.compactMap { at in at.day.number(label).map { (region: label == RankLog.regional ? at.day.region : nil, value: Double($0)) } }
                return Dictionary(grouping: values) { $0.region ?? "" }.values.map { $0.map(\.value) }
            }
        }
        let limits: [Double] = [2, 3, 4, 6, 8]
        let column = { (text: String) in text.padding(toLength: 12, withPad: " ", startingAt: 0) }
        print("preset (lines), time".padding(toLength: 28, withPad: " ", startingAt: 0) + limits.map { column("\(Int($0)) points") }.joined())
        for preset in presets {
            for time in times {
                let drawn = lines(preset.labels, time.days, until: days.last!.date)
                let cells = limits.map { limit in
                    let change = RankChart.drawsChange(drawn, preset: preset.name, under: limit)
                    return column("\(change ? "C" : "V") \(RankChart.flatLines(change ? drawn.map(RankChart.change) : drawn, under: limit))")
                }
                print("\(preset.name.isEmpty ? "OTHER" : preset.name) (\(preset.labels.count)), \(time.name)".padding(toLength: 28, withPad: " ", startingAt: 0) + cells.joined())
            }
        }
        let ranked = days.filter { at in ranks.contains { at.day.number($0) != nil } }
        print("\nrankings on \(ranked.count) days: flat lines of Auto / values / change, changes of scale")
        print("time".padding(toLength: 8, withPad: " ", startingAt: 0) + limits.map { "\(Int($0)) points".padding(toLength: 20, withPad: " ", startingAt: 0) }.joined())
        for time in times {
            let cells = limits.map { limit in
                var (auto, values, change, switches) = (0, 0, 0, 0)
                var before: Bool?
                for at in ranked {
                    let drawn = lines(ranks, time.days, until: at.date)
                    let chooses = RankChart.drawsChange(drawn, preset: "RANKINGS", under: limit)
                    let (flatValues, flatChange) = (RankChart.flatLines(drawn, under: limit), RankChart.flatLines(drawn.map(RankChart.change), under: limit))
                    (auto, values, change) = (auto + (chooses ? flatChange : flatValues), values + flatValues, change + flatChange)
                    if let before, before != chooses { switches += 1 }
                    before = chooses
                }
                return "\(auto)/\(values)/\(change), \(switches)".padding(toLength: 20, withPad: " ", startingAt: 0)
            }
            print(time.name.padding(toLength: 8, withPad: " ", startingAt: 0) + cells.joined())
        }
    }
}
