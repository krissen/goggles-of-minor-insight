import Charts
import CoreLocation
import GogglesCore
import SwiftUI
import UniformTypeIdentifiers

/// The player's record over time and the banner last seen, as files in the app's own Documents folder.
enum RankStore {
    private static let lock = NSLock()
    private static let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    private static let file = documents.appendingPathComponent("rank.json")
    static let banner = documents.appendingPathComponent("banner.jpg")

    static func load() -> RankLog {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(RankLog.self, from: $0) } ?? RankLog()
    }

    /// Frames are read on one queue and files are imported on another, so a change reads and writes the file in one go.
    @discardableResult
    static func update(_ change: (inout RankLog) -> Void) -> RankLog {
        lock.lock()
        defer { lock.unlock() }
        var log = load()
        let before = log
        change(&log)
        if log != before { try? JSONEncoder().encode(log).write(to: file, options: .atomic) }
        return log
    }
}

/// Where the phone is, asked for when a capture starts and only if the player has turned it on.
/// The app is behind the game while it reads, so the place of the start is the place of the measurement.
final class Place: NSObject, CLLocationManagerDelegate, @unchecked Sendable {
    static let shared = Place()
    static let key = "savePlace"
    private let manager = CLLocationManager()
    private(set) var last: CLLocationCoordinate2D?

    func refresh() {
        guard UserDefaults.standard.bool(forKey: Self.key) else { return last = nil }
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        manager.requestWhenInUseAuthorization()
        manager.requestLocation()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) { last = locations.last?.coordinate }
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if manager.authorizationStatus == .authorizedWhenInUse, UserDefaults.standard.bool(forKey: Self.key) { manager.requestLocation() }
    }
}

/// Everything the player has made in the app, as one file: for a new phone, and for the day the app is removed.
struct Backup: Codable, Transferable {
    var rank: RankLog?
    var template, layout, calibrationLayout: String?
    var haptics, typesOnTouch, autocorrect, sounds, savePlace: Bool?
    var touchLift: Int?
    var calibration: [String: [Double]]?

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { try JSONEncoder().encode($0) }
            .suggestedFileName("orna-goggles.json")
    }

    static var current: Backup {
        Backup(
            rank: RankStore.load(), template: UserDefaults.standard.string(forKey: FrameSink.templateKey),
            layout: SharedStore.layout, calibrationLayout: SharedStore.calibrationLayout,
            haptics: SharedStore.haptics, typesOnTouch: SharedStore.typesOnTouch, autocorrect: SharedStore.autocorrect,
            sounds: SharedStore.sounds, savePlace: UserDefaults.standard.bool(forKey: Place.key), touchLift: SharedStore.touchLift,
            calibration: SharedStore.calibration.mapValues { [$0.x, $0.y] })
    }

    /// Settings in the file replace the app's; the record's days are added to those the app has.
    func restore() {
        if let rank { RankStore.update { $0.merge(rank) } }
        if let template { UserDefaults.standard.set(template, forKey: FrameSink.templateKey) }
        if let savePlace { UserDefaults.standard.set(savePlace, forKey: Place.key) }
        if let layout { SharedStore.layout = layout }
        if let haptics { SharedStore.haptics = haptics }
        if let typesOnTouch { SharedStore.typesOnTouch = typesOnTouch }
        if let autocorrect { SharedStore.autocorrect = autocorrect }
        if let sounds { SharedStore.sounds = sounds }
        if let touchLift { SharedStore.touchLift = touchLift }
        if let calibration, !calibration.isEmpty {
            SharedStore.calibration = calibration.filter { $0.value.count == 2 }.mapValues { CGPoint(x: $0[0], y: $0[1]) }
            SharedStore.calibrationLayout = calibrationLayout
        }
    }
}

/// The player's record: the banner, the ranks now and since last time, any statistic over time, and the data's way in and out.
struct RankView: View {
    @ObservedObject var capture: Capture
    @AppStorage(Place.key) private var savePlace = false
    @AppStorage("chartLines") private var chosen = RankView.ranks.joined(separator: "\n")
    @AppStorage("chartScale") private var scale = "auto"
    @AppStorage("chartRange") private var range = "1Y"
    /// The times the chart can show, back from today. A year is the default: long enough for a trend, short
    /// enough to leave out a step from an old change in how the game counts.
    private static let ranges: [(tag: String, days: Int?)] = [("1M", 31), ("3M", 92), ("6M", 183), ("1Y", 366), ("All", nil)]
    /// The headings unfolded in the list. The rankings are open until folded; the rest are folded until opened.
    @State private var open: Set<String> = []
    @State private var folded: Set<String> = []
    @State private var importing = false
    @State private var message = ""

    private static let ranks = [RankLog.global, RankLog.regional, RankLog.competitive]
    private static let days: DateFormatter = {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd"
        return format
    }()

    /// The game's headings, in its order. What was read without a heading in view comes last, under none.
    private static let headings = ["PLAYER", "RANKINGS", "EVENTS", "GUILDS", "ANGUISH", "STATISTICS", ""]
    private static let colours: [Color] = [.blue, .orange, .green, .pink, .purple, .teal, .yellow, .red, .indigo, .brown, .mint, .cyan]

    private func heading(_ label: String) -> String {
        Self.ranks.contains(label) ? "RANKINGS" : capture.rank.sections?[label] ?? ""
    }

    /// The lines of the chart, as the player chose them. Kept between visits.
    private var lines: [String] { chosen.split(separator: "\n").map(String.init) }
    private func choose(_ labels: [String]) { chosen = labels.joined(separator: "\n") }
    private func colour(_ label: String) -> Color {
        lines.firstIndex(of: label).map { Self.colours[$0 % Self.colours.count] } ?? .clear
    }

    var body: some View {
        let days = capture.rank.measurements
        // Every statistic that has been a number, under its heading.
        let numbers = Set(days.flatMap { day in day.stats.keys.filter { day.number($0) != nil } })
        let groups = Dictionary(grouping: numbers.sorted()) { heading($0) }
        let lines = lines.filter(numbers.contains)
        // The chart's days: those within the chosen time back from today.
        let from = Self.ranges.first { $0.tag == range }?.days.map { Date().addingTimeInterval(-86400 * Double($0)) }
        let ranged = days.filter { day in from.map { start in Self.days.date(from: day.day).map { $0 >= start } ?? false } ?? true }
        let series = lines.map { label in
            (label: label, points: ranged.compactMap { day in
                Self.days.date(from: day.day).flatMap { date in day.number(label).map { (date: date, value: Double($0), region: day.region) } }
            })
        }
        // Lines of one size share a scale of values. Lines of different sizes (a rank of a hundred beside one of
        // thousands, two wins beside a million monsters) are drawn as change since their first measurement.
        let sizes = series.compactMap { $0.points.map(\.value).max() }.filter { $0 > 0 }
        let apart = (sizes.max() ?? 1) / (sizes.min() ?? 1) > 20
        let asChange = scale == "change" || scale == "auto" && apart
        // A regional rank alone is drawn as a line for each region: it is a place on that region's board.
        let byRegion = lines == [RankLog.regional]
        let points = series.flatMap { line in
            line.points.map { point in
                (date: point.date, line: byRegion ? point.region ?? "Region not saved" : line.label,
                 value: asChange ? (point.value / (line.points.first { $0.value != 0 }?.value ?? 1) - 1) * 100 : point.value)
            }
        }
        // What differs from the measurement before, for the preset that shows what moved.
        let moved = numbers.sorted().filter { label in
            let values = days.compactMap { $0.number(label) }
            return values.count > 1 && values[values.count - 1] != values[values.count - 2]
        }
        List {
            if let banner = UIImage(contentsOfFile: RankStore.banner.path) {
                Image(uiImage: banner).resizable().scaledToFit().listRowInsets(EdgeInsets()).id(capture.banners)
            }
            if days.isEmpty {
                Text("Nothing read yet. Start a capture and open Player Record in the game, under Achievements, or read a screenshot of it.")
            } else {
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(Self.headings.filter { groups[$0] != nil }, id: \.self) { heading in
                                Button(heading.isEmpty ? "Other" : heading.capitalized) { choose(groups[heading]!) }
                            }
                            if !moved.isEmpty { Button("Changed") { choose(moved) } }
                            Button("Clear") { choose([]) }
                        }
                        .buttonStyle(.bordered).controlSize(.small)
                    }
                    if points.isEmpty, !lines.isEmpty, !ranged.isEmpty || from == nil {
                        Text("None of the chosen lines has a number in this time.").font(.footnote).foregroundStyle(.secondary)
                    } else if points.isEmpty, !lines.isEmpty {
                        Text("No measurements in this time. Choose a longer one below.").font(.footnote).foregroundStyle(.secondary)
                    } else if points.isEmpty {
                        Text("Tap a preset above, or a line in the lists below, to draw it.").font(.footnote).foregroundStyle(.secondary)
                    } else if !series.contains(where: { $0.points.count > 1 }) {
                        // One measurement is a dot in an empty frame, which says nothing.
                        Text("The chosen lines have one measurement in this time, so there is nothing to compare yet. A line is drawn from the second one." + (from == nil ? " Rankings has the most measurements." : " Choose a longer time below, or lines with more measurements."))
                            .font(.footnote).foregroundStyle(.secondary)
                    } else {
                        Chart(points.indices, id: \.self) { at in
                            let point = points[at]
                            LineMark(x: .value("Day", point.date), y: .value("Value", point.value))
                                .interpolationMethod(.monotone)
                                .foregroundStyle(by: .value("Line", point.line))
                            // With few measurements each one is marked; with many, the marks would be the whole line.
                            if points.count <= 40 * max(lines.count, 1) / 2 || series.contains(where: { $0.points.count == 1 }) {
                                PointMark(x: .value("Day", point.date), y: .value("Value", point.value)).symbolSize(20)
                                    .foregroundStyle(by: .value("Line", point.line))
                            }
                        }
                        // The lines have the colours of their marks in the lists below, which are the chart's legend.
                        .chartForegroundStyleScale(domain: byRegion ? Array(Set(points.map(\.line))).sorted() : lines,
                                                   range: Array(Self.colours.prefix(max(byRegion ? Set(points.map(\.line)).count : lines.count, 1))))
                        .chartLegend(byRegion && Set(points.map(\.line)).count > 1 ? .visible : .hidden)
                        // A rank is better the lower it is, so ranks rise towards the top of the chart.
                        .chartYScale(domain: .automatic(includesZero: false, reversed: lines.allSatisfy { heading($0) == "RANKINGS" }))
                        .chartYAxisLabel(asChange ? "Change since the first measurement, %" : "")
                        .frame(height: 240)
                    }
                    Picker("Time", selection: $range) {
                        ForEach(Self.ranges, id: \.tag) { Text($0.tag).tag($0.tag) }
                    }
                    .pickerStyle(.segmented)
                    Picker("Scale", selection: $scale) {
                        Text("Auto").tag("auto")
                        Text("Values").tag("values")
                        Text("Change").tag("change")
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("Over time")
                } footer: {
                    Text("\(ranged.count) of \(days.count) measurements shown; the first is from \(days.first?.day ?? ""), the latest from \(days.last?.day ?? ""). Auto draws values when the lines are of one size, and change in per cent when they are not.")
                }
                if let latest = days.last {
                    let grouped = Dictionary(grouping: latest.stats.sorted { $0.key < $1.key }) { heading($0.key) }
                    Section {
                        ForEach(Self.headings.filter { grouped[$0] != nil }, id: \.self) { heading in
                            DisclosureGroup(isExpanded: Binding(
                                get: { heading == "RANKINGS" ? !folded.contains(heading) : open.contains(heading) },
                                set: { isOpen in
                                    if heading == "RANKINGS" { if isOpen { folded.remove(heading) } else { folded.insert(heading) } }
                                    else if isOpen { open.insert(heading) } else { open.remove(heading) }
                                })) {
                                ForEach(grouped[heading]!, id: \.key) { stat in
                                    let values = days.compactMap { $0.number(stat.key) }
                                    Button {
                                        choose(self.lines.contains(stat.key) ? self.lines.filter { $0 != stat.key } : self.lines + [stat.key])
                                    } label: {
                                        HStack(spacing: 6) {
                                            // The line's colour when it is in the chart; an empty ring when it can be, nothing when it is not a number.
                                            Circle().fill(colour(stat.key))
                                                .overlay(Circle().stroke(.secondary, lineWidth: numbers.contains(stat.key) && !self.lines.contains(stat.key) ? 1 : 0))
                                                .frame(width: 9, height: 9)
                                            Text(stat.key)
                                            Spacer()
                                            if values.count > 1 {
                                                // For a rank down is better; for everything else the sign is all that is said.
                                                let change = values[values.count - 1] - values[values.count - 2]
                                                let better = heading == "RANKINGS" ? change < 0 : change > 0
                                                if change != 0 {
                                                    Text((change > 0 ? "+" : "−") + "\(abs(change))").foregroundStyle(better ? .green : .red)
                                                }
                                            }
                                            Text(stat.value).foregroundStyle(.secondary)
                                        }
                                        .monospacedDigit()
                                    }
                                    .disabled(!numbers.contains(stat.key))
                                    .foregroundStyle(.primary)
                                    .contextMenu {
                                        Button("Remove \(stat.key)", role: .destructive) {
                                            capture.rank = RankStore.update { $0.remove(stat.key, day: latest.day) }
                                        }
                                    }
                                }
                                .font(.footnote)
                                .listRowInsets(EdgeInsets(top: 0, leading: 28, bottom: 0, trailing: 16))
                            } label: {
                                Text(heading.isEmpty ? "Other" : heading.capitalized)
                                + Text("  \(grouped[heading]!.count)").foregroundStyle(.secondary)
                            }
                        }
                    } header: {
                        Text("Read \(latest.day)" + (latest.region.map { ", in \($0)" } ?? ""))
                    } footer: {
                        Text("Tap a line to draw it or take it out of the chart. Hold a line to remove one that was read wrong." + (latest.region == nil ? "" : " The region is the square the phone was in, which is yours if you were near your origin town."))
                    }
                }
            }
            Section {
                Toggle("Save place with measurements", isOn: $savePlace)
                    .onChange(of: savePlace) { Place.shared.refresh() }
            } footer: {
                Text("A regional rank is for a region of the map, by a community guide a square of ten degrees around your origin town. With this on, each measurement keeps where the phone was when the capture started, to about a kilometre, and the chart draws each square as a line of its own. Away from your origin town the square may be the wrong one. The place stays on this phone and in the files you export.")
            }
            Section {
                ShareLink("Export all data", item: Backup.current, preview: SharePreview("Orna Goggles data"))
                Button("Import data") { importing = true }
                if !message.isEmpty { Text(message).font(.footnote) }
            } footer: {
                Text("The export holds the record, the name template, the keyboard settings and the calibration. Import takes such a file, or a list of ranks with the lines Date;Global;Regional;Competitive.")
            }
        }
        .navigationTitle("Player record")
        // The values are many and short: their lines are lower than a list's usual ones.
        .environment(\.defaultMinListRowHeight, 26)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .commaSeparatedText, .plainText]) { result in
            guard let url = try? result.get() else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else { return message = "The file could not be read." }
            let before = capture.rank.measurements.count
            if let backup = try? JSONDecoder().decode(Backup.self, from: data) {
                backup.restore()
                capture.rank = RankStore.load()
                message = "Settings restored, \(capture.rank.measurements.count - before) days added."
            } else {
                var unread: [String] = []
                capture.rank = RankStore.update { unread = $0.importCSV(String(decoding: data, as: UTF8.self)) }
                message = "\(capture.rank.measurements.count - before) days added, \(unread.count) lines not read."
                    + (unread.isEmpty ? "" : " First: \(unread[0])")
            }
        }
    }
}
