// Draws the Raids page with one choice of Day, Week, Month, Period and Total (issue #119), on a narrow and a wide
// phone in the game's look, one picture a question, in the folder given:
//
//   swiftc -parse-as-library -o local/raid_views_mock tools/mock_kit.swift tools/raid_views_mock.swift
//   local/raid_views_mock local/raid-views                                   (run from the repository root)
//
// A mock to choose from, not the app's code. The raids' names and costs are ones the app has counted; how many and
// when is invented. The segmented control is drawn, in the system's typeface as the app's is.

import AppKit
import SwiftUI

private let narrow = CGSize(width: 375, height: 667), wide = CGSize(width: 440, height: 956)

private struct Kind {
    let name: String
    let cost, count: Int
    var duos = 0
    var sum: Int { count * cost - duos * cost / 2 }
}

/// A day of 50 raids.
private let today = [Kind(name: "Dracon", cost: 650, count: 18), Kind(name: "Fomor", cost: 650, count: 12), Kind(name: "Scruug", cost: 1300, count: 9),
                     Kind(name: "Arisen Ebon Scruug", cost: 5300, count: 7), Kind(name: "Arisen Morrigan", cost: 10300, count: 4, duos: 2)]
private let total = [Kind(name: "Dracon", cost: 650, count: 1204), Kind(name: "Fomor", cost: 650, count: 877), Kind(name: "Scruug", cost: 1300, count: 515),
                     Kind(name: "Arisen Ebon Scruug", cost: 5300, count: 240), Kind(name: "Arisen Morrigan", cost: 10300, count: 96, duos: 31)]
private func sum(_ kinds: [Kind]) -> Int { kinds.map(\.sum).reduce(0, +) }
private func raids(_ kinds: [Kind]) -> Int { kinds.map(\.count).reduce(0, +) }
private func n(_ value: Int) -> String { value.formatted(.number.locale(Locale(identifier: "en_US"))) }

private struct Segmented: View {
    let items: [String]
    let chosen: Int
    var body: some View {
        HStack(spacing: 0) {
            ForEach(items.indices, id: \.self) { i in
                Text(items[i]).font(.system(size: 13, weight: i == chosen ? .semibold : .regular)).lineLimit(1).fixedSize()
                    .frame(maxWidth: .infinity).padding(.vertical, 6)
                    .background(i == chosen ? Color(white: 0.4) : .clear, in: Capsule())
            }
        }
        .padding(2).background(Color.white.opacity(0.14), in: Capsule()).padding(.horizontal, 16).padding(.vertical, 5)
    }
}

private struct Line: View {
    let name: String
    var detail: String?
    var second: String?
    var value = ""
    var chevron: String?
    var bold = false
    var indent: CGFloat = 0
    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(name).bold(bold)
                    if let second { Text(second).font(Game.text(13)).foregroundStyle(.secondary) }
                }
                if let detail { Text(detail).font(Game.text(12)).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 4)
            Text(value).bold(bold).monospacedDigit()
            if let chevron { Image(systemName: chevron).font(.system(size: 12)).foregroundStyle(Game.tint).frame(width: 14) }
        }
        .padding(.leading, 16 + indent).padding(.trailing, 16).padding(.vertical, 8)
        .overlay(alignment: .bottom) { Color.white.opacity(0.12).frame(height: 0.5).padding(.leading, 16 + indent) }
    }
}

private struct Sum: View {
    let orns: Int
    let detail: String
    var arrows = true
    var body: some View {
        HStack {
            Image(systemName: "chevron.left").opacity(arrows ? 1 : 0).frame(width: 44)
            VStack(spacing: 3) {
                Text("\(n(orns)) orns").font(Game.text(22)).monospacedDigit()
                Text(detail).font(Game.text(12)).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            Image(systemName: "chevron.right").opacity(arrows ? 1 : 0).frame(width: 44)
        }
        .foregroundStyle(.white).padding(.horizontal, 8).padding(.vertical, 10)
    }
}

private struct Button_: View {
    let title: String
    var body: some View {
        Text(title).foregroundStyle(Game.tint).frame(maxWidth: .infinity).padding(.vertical, 11)
            .overlay(Capsule().stroke(Game.tint, lineWidth: 1)).padding(.horizontal, 16).padding(.vertical, 10)
    }
}

/// The Kingdom tab's Raids side: the War or Raids choice, then the choice of view.
private struct Page<Content: View>: View {
    let size: CGSize
    var views = ["Day", "Period", "Total"]
    let chosen: String
    @ViewBuilder let content: Content
    var body: some View {
        Phone(title: "Kingdom", size: size) {
            Segmented(items: ["War", "Raids"], chosen: 1)
            Segmented(items: views, chosen: views.firstIndex(of: chosen) ?? 0)
            content
        }
    }
}

private let five = ["Day", "Week", "Month", "Period", "Total"]

/// A raid's row as on the page today, the player's own part at the end.
private func raid(_ name: String, _ time: String, _ cost: Int, duo: Bool = false, indent: CGFloat = 0) -> Line {
    Line(name: name, detail: duo ? "\(time) · Duo, \(n(cost)) in all" : time, value: n(duo ? cost / 2 : cost), indent: indent)
}

private struct DayList: View {
    /// The day's kinds, one entry a raid, mixed the same way every run: 7 and 50 share no divisor.
    private var raidsInOrder: [Kind] {
        let listed = today.flatMap { Array(repeating: $0, count: $0.count) }
        return listed.indices.map { listed[($0 * 7) % listed.count] }
    }
    var body: some View {
        let list = raidsInOrder
        let duos = Set(list.indices.filter { list[$0].duos > 0 }.prefix(2))
        ForEach(list.indices, id: \.self) { i in
            raid(list[i].name, String(format: "%02d:%02d", 21 - i / 5, 55 - (i % 5) * 11), list[i].cost, duo: duos.contains(i))
        }
    }
}

private struct KindRows: View {
    let kinds: [Kind]
    var open: String?
    var body: some View {
        ForEach(kinds, id: \.name) { kind in
            Line(name: kind.name, second: kind.duos > 0 ? "\(n(kind.count)) raids" : "\(n(kind.count)) × \(n(kind.cost))", value: n(kind.sum),
                 chevron: kind.name == open ? "chevron.down" : "chevron.right")
            if kind.name == open {
                ForEach(0..<10, id: \.self) { i in
                    // The name is in the row above, so the date takes its place.
                    let duo = i == 2 || i == 7
                    Line(name: "\(i < 3 ? "1 Jan 2027" : "\(34 - i) Dec 2026"), \(21 - i):0\(i % 6)",
                         detail: duo ? "Duo, \(n(kind.cost)) in all" : nil, value: n(duo ? kind.cost / 2 : kind.cost), indent: 16)
                }
            }
        }
    }
}

private func day(_ title: String, _ count: Int, _ orns: Int, open: Bool = false) -> Line {
    Line(name: title, detail: "\(count) raids", value: n(orns), chevron: open ? "chevron.down" : "chevron.right", bold: true)
}

private struct Week: View {
    let size: CGSize
    let month: Bool
    var body: some View {
        Page(size: size, views: five, chosen: month ? "Month" : "Week") {
            Sum(orns: month ? 1_184_300 : 275_450, detail: month ? "December 2026 · 612 raids" : "28 Dec 2026 – 3 Jan 2027 · 144 raids")
            day("Today", 7, sum(week), open: true)
            ForEach(week.flatMap { Array(repeating: $0, count: $0.count) }.enumerated().map { $0 }, id: \.offset) { i, kind in
                raid(kind.name, "\(20 - i):1\(i % 6)", kind.cost)
            }
            day("Yesterday", 50, sum(today))
            day("Wednesday 30 December", 31, 61_250)
            day("Tuesday 29 December", 44, 88_900)
            day("Monday 28 December", 12, 15_600)
        }
    }
    private var week: [Kind] { [Kind(name: "Dracon", cost: 650, count: 4), Kind(name: "Scruug", cost: 1300, count: 2), Kind(name: "Arisen Ebon Scruug", cost: 5300, count: 1)] }
}

private struct Fifty: View {
    let size: CGSize
    let grouped: Bool
    var body: some View {
        Page(size: size, chosen: "Day") {
            Sum(orns: sum(today), detail: "1 January 2027 · 50 raids")
            if grouped { KindRows(kinds: today) } else { DayList() }
        }
    }
}

private struct Total: View {
    let size: CGSize
    var body: some View {
        Page(size: size, chosen: "Total") {
            Sum(orns: sum(total), detail: "\(n(raids(total))) raids since 3 January 2024", arrows: false)
            KindRows(kinds: total, open: "Arisen Morrigan")
            Button_(title: "All raids")
        }
    }
}

private struct Period: View {
    let size: CGSize
    var body: some View {
        Page(size: size, chosen: "Period") {
            Sum(orns: sum(today), detail: "50 raids since 1 January 2027", arrows: false)
            KindRows(kinds: today)
            Button_(title: "Start a new period")
            Button_(title: "All raids")
            Head(title: "Earlier periods")
            Line(name: "1 – 31 Dec 2026", detail: "612 raids", value: n(1_184_300), chevron: "chevron.right")
            Line(name: "1 – 30 Nov 2026", detail: "540 raids", value: n(990_400), chevron: "chevron.right")
        }
    }
}

private struct AllRaids: View {
    let size: CGSize
    var swiped = false
    var body: some View {
        Phone(title: "All raids", back: true, size: size) {
            Sum(orns: 1_184_300, detail: "December 2026 · 612 raids")
            Head(title: "31 December")
            raid("Dracon", "22:41", 650)
            if swiped {
                // The two swipes, drawn on two rows: to the right for Duo or Single, to the left for Remove.
                HStack(spacing: 0) {
                    Text("Duo").font(.system(size: 15)).frame(width: 74).frame(maxHeight: .infinity).background(Color(red: 0.35, green: 0.33, blue: 0.3))
                    raid("Arisen Morrigan", "21:58", 10300).frame(width: size.width - 74)
                }
                .frame(width: size.width, height: 56, alignment: .leading).clipped()
                HStack(spacing: 0) {
                    raid("Fomor", "21:30", 650).frame(width: size.width - 82)
                    Text("Remove").font(.system(size: 15)).frame(width: 82).frame(maxHeight: .infinity).background(.red)
                }
                .frame(height: 56)
            } else {
                raid("Arisen Morrigan", "21:58", 10300, duo: true)
                raid("Fomor", "21:30", 650)
            }
            raid("Scruug", "20:12", 1300)
            raid("Dracon", "19:47", 650)
            Head(title: "30 December")
            raid("Arisen Ebon Scruug", "23:05", 5300)
            raid("Dracon", "22:50", 650)
            raid("Dracon", "22:31", 650)
        }
    }
}

private struct Gear: View {
    let size: CGSize
    var body: some View {
        Phone(title: "Settings", back: true, size: size) {
            Head(title: "Raids")
            Row("Day", .on)
            Row("Week", .off)
            Row("Month", .off)
            Row("Period", .on)
            Row("Total", .on)
            Foot("The views the Raids page offers.")
            Row("New raids as Duo", .off, "Off: a new raid counts as Single, with its whole cost.")
            Row("All raids", .link(""))
            VStack(spacing: 0) {
                // A row action, as the style has it for a list of settings.
                Text("Start the total again").foregroundStyle(Game.tint).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.vertical, 11)
                Foot("Total counts the raids from today. No raid is removed.")
            }
            .overlay(Rectangle().stroke(.orange, lineWidth: 2))
            Text("Proposal, not decided: a restart removes no raid, Total counts from a new date.").font(.system(size: 12)).foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true).padding(8)
        }
    }
}

/// The two phones side by side.
private struct Both<Content: View>: View {
    let caption: String
    @ViewBuilder let content: (CGSize) -> Content
    var body: some View {
        ForEach([narrow, wide], id: \.width) { size in
            Captioned(caption: "\(caption), \(Int(size.width)) points", width: size.width) { content(size) }
        }
    }
}

private struct Choices: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach([narrow, wide], id: \.width) { size in
                Text("\(Int(size.width)) points").font(.system(size: 17, weight: .semibold))
                ForEach([("Default", ["Day", "Period", "Total"]), ("All five", five), ("All five in Swedish", ["Dag", "Vecka", "Månad", "Period", "Totalt"])], id: \.0) { caption, items in
                    Text(caption).font(.system(size: 13))
                    Segmented(items: items, chosen: 0).frame(width: size.width).background(.black)
                }
            }
        }
    }
}

@main struct RaidViewsMock {
    @MainActor static func main() {
        var arguments = Array(CommandLine.arguments.dropFirst())
        let usage = "usage: raid_views_mock FOLDER    (run from the repository root)"
        if arguments.contains("-h") || arguments.contains("--help") { return print(usage) }
        guard arguments.count == 1, !arguments[0].hasPrefix("-") else {
            print(usage)
            exit(2)
        }
        let folder = arguments.removeFirst()
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        func picture(_ name: String, @ViewBuilder _ content: () -> some View) {
            write("\(folder)/\(name).png") { HStack(alignment: .top, spacing: 30) { content() } }
        }
        picture("1-choices") { Choices() }
        picture("2-week") { Both(caption: "Week, today open") { Week(size: $0, month: false) } }
        picture("3-fifty-plain") { Both(caption: "A day of 50 raids, each listed") { Fifty(size: $0, grouped: false) } }
        picture("4-fifty-kinds") { Both(caption: "A day of 50 raids, a row a kind") { Fifty(size: $0, grouped: true) } }
        picture("5-total") { Both(caption: "Total, one kind open") { Total(size: $0) } }
        picture("6-period") { Both(caption: "Period") { Period(size: $0) } }
        picture("7-all-raids") {
            Both(caption: "All raids") { AllRaids(size: $0) }
            Captioned(caption: "All raids, the swipes", width: narrow.width) { AllRaids(size: narrow, swiped: true) }
        }
        picture("8-settings") { Both(caption: "Behind the gear") { Gear(size: $0) } }
    }
}
