// Draws three ways for the chart on the Record page to show lines that cover each other (issue #181), on a phone 375
// points wide in the game's look: change, lines that all stand still, and values. From a rank.json of the app's:
//
//   tools/preview_pages.sh --chart-mock RANK.json PICTURE.png
//
// A mock to choose from, not the app's code. The chart is Swift Charts' own, the legend is the sketch.

import AppKit
import Charts
import SwiftUI

private let colours: [Color] = [.blue, .orange, .green, .pink, .purple, .teal, .yellow, .red, .indigo, .brown, .mint, .cyan]

private struct Log: Decodable {
    struct Day: Decodable {
        let day: String
        let stats: [String: String]
    }
    let sections: [String: String]
    let measurements: [Day]
}

private struct Line {
    let name: String
    let points: [(date: Date, value: Double)]
}

/// Lines drawn on top of each other are one line in the picture: its names, its points and its colour.
private struct Drawn: Identifiable {
    var names: [String]
    let points: [(date: Date, value: Double)]
    var colour = Color.gray
    var still = false
    var id: String { names[0] }
    var last: Double { points.last!.value }
}

private enum Variant: CaseIterable { case a, b, c }

private func drawn(_ lines: [Line], change: Bool) -> [Drawn] {
    var groups: [Drawn] = []
    for line in lines {
        let points = line.points.map { (date: $0.date, value: change ? ($0.value / line.points[0].value - 1) * 100 : $0.value) }
        if let at = groups.firstIndex(where: { $0.points.map(\.date) == points.map(\.date) && $0.points.map(\.value) == points.map(\.value) }) {
            groups[at].names.append(line.name)
        } else {
            groups.append(Drawn(names: [line.name], points: points))
        }
    }
    // Grey is for the lines at no change; every other line has a colour of its own.
    var next = 0
    for at in groups.indices {
        groups[at].still = change && groups[at].points.allSatisfy { $0.value == 0 }
        if !groups[at].still {
            groups[at].colour = colours[next % colours.count]
            next += 1
        }
    }
    return groups
}

private func text(_ value: Double, change: Bool) -> String {
    if !change { return String(format: "%.0f", value) }
    return value == 0 ? "0\u{a0}%" : String(format: "%+.0f\u{a0}%%", value)
}

private func dot(_ colour: Color) -> some View { Circle().fill(colour).frame(width: 9, height: 9) }

private struct Section: View {
    let lines: [Line]
    let change: Bool
    let variant: Variant

    var body: some View {
        let groups = drawn(lines, change: change)
        VStack(spacing: 0) {
            Head(title: "Over time")
            VStack(alignment: .leading, spacing: 10) {
                Text(change ? "Change since the first measurement, %" : " ").font(.system(size: 12)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                chart(groups)
                legend(groups).font(.system(size: 13)).foregroundStyle(.secondary)
            }
            .padding(16)
        }
        .frame(width: 375).background(.black)
    }

    private func chart(_ groups: [Drawn]) -> some View {
        Chart {
            // The grey line first, so that a coloured one lies on top of it.
            ForEach(groups.sorted { $0.still && !$1.still }) { group in
                ForEach(group.points.indices, id: \.self) { at in
                    LineMark(x: .value("Day", group.points[at].date), y: .value("Value", group.points[at].value), series: .value("Line", group.id))
                        .interpolationMethod(.monotone).foregroundStyle(group.colour)
                    PointMark(x: .value("Day", group.points[at].date), y: .value("Value", group.points[at].value))
                        .symbolSize(20).foregroundStyle(group.colour)
                }
            }
        }
        .chartYScale(domain: .automatic(includesZero: false))
        .frame(height: 200)
    }

    @ViewBuilder private func legend(_ groups: [Drawn]) -> some View {
        switch variant {
        case .a:
            // Only what moved, or can be told apart, has a colour; the rest is named in a sentence.
            let shown = groups.filter { !$0.still }
            columns(shown.map { ($0.colour, $0.names.joined(separator: ", ")) })
            if let still = groups.first(where: \.still) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    dot(.gray)
                    Text("No change: \(still.names.joined(separator: ", "))").fixedSize(horizontal: false, vertical: true)
                }
            }
        case .b:
            // Every line has its place, as today, with its value.
            columns(groups.flatMap { group in group.names.map { (group.colour, "\($0) \(text(group.last, change: change))") } }.sorted { $0.1 < $1.1 })
        case .c:
            // One row for each line that is seen: its value, then everything that lies on it.
            ForEach(groups.sorted { $0.last > $1.last }) { group in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    dot(group.colour)
                    Text(text(group.last, change: change)).monospacedDigit().foregroundStyle(.white).frame(width: 44, alignment: .trailing)
                    Text(group.names.joined(separator: ", ")).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func columns(_ entries: [(Color, String)]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .topLeading), count: 2), alignment: .leading, spacing: 8) {
            ForEach(entries.indices, id: \.self) { at in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    dot(entries[at].0)
                    Text(entries[at].1).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

@main struct ChartMock {
    @MainActor static func main() {
        let arguments = Array(CommandLine.arguments.dropFirst())
        let usage = "usage: tools/preview_pages.sh --chart-mock RANK.json PICTURE.png"
        if arguments.contains("-h") || arguments.contains("--help") {
            print(usage)
            exit(0)
        }
        guard arguments.count == 2, !arguments.contains(where: { $0.hasPrefix("-") }), let data = FileManager.default.contents(atPath: arguments[0]),
              let log = try? JSONDecoder().decode(Log.self, from: data), let latest = log.measurements.last?.day else {
            print(usage)
            exit(2)
        }
        let day = DateFormatter()
        day.locale = Locale(identifier: "en_US_POSIX")
        day.dateFormat = "yyyy-MM-dd"
        // The chart's 1M: the 31 days up to the latest measurement.
        let from = day.date(from: latest)!.addingTimeInterval(-31 * 86400)
        let lines = log.sections.filter { $0.value == "EVENTS" }.keys.sorted().compactMap { name -> Line? in
            let points = log.measurements.compactMap { measurement -> (date: Date, value: Double)? in
                guard let date = day.date(from: measurement.day), date >= from, let stat = measurement.stats[name],
                      let value = Double(stat.filter(\.isNumber)), value > 0 else { return nil }
                return (date, value)
            }
            return points.isEmpty ? nil : Line(name: name, points: points)
        }
        let still = lines.filter { line in line.points.allSatisfy { $0.value == line.points[0].value } }
        let cases = [("Change, all \(lines.count) events", lines, true), ("Change, none of the \(still.count) has moved", still, true),
                     ("Values, all \(lines.count) events", lines, false)]
        let headings: [Variant: String] = [.a: "A  Grey line and “No change”", .b: "B  Every name, with its value", .c: "C  One row per visible line"]
        write(arguments[1]) {
            HStack(alignment: .top, spacing: 30) {
                ForEach(Variant.allCases, id: \.self) { variant in
                    VStack(alignment: .leading, spacing: 24) {
                        Text(headings[variant]!).font(.system(size: 24, weight: .bold))
                        ForEach(cases.indices, id: \.self) { at in
                            // The rows start level across the three columns.
                            Captioned(caption: cases[at].0, width: 375) {
                                ZStack(alignment: .top) {
                                    ForEach(Variant.allCases, id: \.self) { other in
                                        Section(lines: cases[at].1, change: cases[at].2, variant: other).opacity(other == variant ? 1 : 0)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .font(Game.text(16))
            .environment(\.locale, Locale(identifier: "en_GB"))
        }
    }
}
