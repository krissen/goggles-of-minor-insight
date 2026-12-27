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
    @State private var shown = "\u{1}RANKINGS"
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
    /// A whole heading in the menu of what the chart shows, told from a label by its first character.
    private static let all = "\u{1}"

    private func heading(_ label: String) -> String {
        Self.ranks.contains(label) ? "RANKINGS" : capture.rank.sections?[label] ?? ""
    }

    var body: some View {
        let days = capture.rank.measurements
        // Every statistic that has been a number, under its heading.
        let numbers = Set(days.flatMap { day in day.stats.keys.filter { day.number($0) != nil } })
        let groups = Dictionary(grouping: numbers.sorted()) { heading($0) }
        let lines = shown.hasPrefix(Self.all) ? groups[String(shown.dropFirst())] ?? [] : [shown]
        let points = lines.flatMap { label in
            days.compactMap { day in
                Self.days.date(from: day.day).flatMap { date in
                    // A regional rank alone is drawn as a line for each region: it is a place on that region's board.
                    day.number(label).map { (date: date, value: $0, line: lines.count == 1 && label == RankLog.regional ? day.region ?? "Region not saved" : label) }
                }
            }
        }
        List {
            if let banner = UIImage(contentsOfFile: RankStore.banner.path) {
                Image(uiImage: banner).resizable().scaledToFit().listRowInsets(EdgeInsets()).id(capture.banners)
            }
            if days.isEmpty {
                Text("Nothing read yet. Start a capture and open Player Record in the game, under Achievements, or read a screenshot of it.")
            } else {
                Section("Rankings") {
                    ForEach(Self.ranks, id: \.self) { label in
                        // A rank is compared with the measurement before the latest one that has it.
                        let values = days.compactMap { $0.number(label) }
                        LabeledContent(label) {
                            HStack {
                                if values.count > 1, let last = values.last {
                                    let change = values[values.count - 2] - last
                                    Text(change == 0 ? "±0" : change > 0 ? "▲\(change)" : "▼\(-change)")
                                        .foregroundStyle(change == 0 ? Color.secondary : change > 0 ? .green : .red).monospacedDigit()
                                }
                                Text(values.last.map { "#\($0)" } ?? "–").monospacedDigit()
                            }
                        }
                    }
                }
                Section("Over time") {
                    Picker("Show", selection: $shown) {
                        ForEach(Self.headings.filter { groups[$0] != nil }, id: \.self) { heading in
                            Section(heading.isEmpty ? "Other" : heading.capitalized) {
                                if groups[heading]!.count > 1 { Text("All of \(heading.isEmpty ? "the others" : heading.lowercased())").tag(Self.all + heading) }
                                ForEach(groups[heading]!, id: \.self) { Text($0).tag($0) }
                            }
                        }
                    }
                    Chart(points, id: \.date) { point in
                        LineMark(x: .value("Day", point.date), y: .value("Value", point.value))
                            .interpolationMethod(.monotone)
                            .foregroundStyle(by: .value("Line", point.line))
                        // With few measurements each one is marked; with many, the marks would be the whole line.
                        if points.count <= 40 {
                            PointMark(x: .value("Day", point.date), y: .value("Value", point.value)).symbolSize(20)
                                .foregroundStyle(by: .value("Line", point.line))
                        }
                    }
                    // A rank is better the lower it is, so ranks rise towards the top of the chart. Several lines
                    // share a scale of ratios, so that a rank of a hundred and one of thousands can both be seen moving.
                    .chartYScale(domain: .automatic(includesZero: false, reversed: lines.allSatisfy { heading($0) == "RANKINGS" }),
                                 type: lines.count > 1 && points.allSatisfy { $0.value > 0 } ? .log : .linear)
                    .chartLegend(Set(points.map(\.line)).count > 1 ? .visible : .hidden)
                    .frame(height: 240)
                    Text("\(Set(points.map(\.date)).count) measurements, \(days.first?.day ?? "") to \(days.last?.day ?? "")").font(.footnote).foregroundStyle(.secondary)
                }
                if let latest = days.last {
                    let grouped = Dictionary(grouping: latest.stats.sorted { $0.key < $1.key }) { heading($0.key) }
                    Section {
                        ForEach(Self.headings.filter { grouped[$0] != nil }, id: \.self) { heading in
                            DisclosureGroup("\(heading.isEmpty ? "Other" : heading.capitalized) (\(grouped[heading]!.count))") {
                                Grid(alignment: .leading, verticalSpacing: 4) {
                                    ForEach(grouped[heading]!, id: \.key) { stat in
                                        GridRow {
                                            Text(stat.key)
                                            Text(stat.value).monospacedDigit().foregroundStyle(.secondary).gridColumnAlignment(.trailing)
                                        }
                                        .contextMenu {
                                            Button("Remove \(stat.key)", role: .destructive) {
                                                capture.rank = RankStore.update { $0.remove(stat.key, day: latest.day) }
                                            }
                                        }
                                    }
                                }
                                .font(.footnote).frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    } header: {
                        Text("Read \(latest.day)" + (latest.region.map { ", in \($0)" } ?? ""))
                    } footer: {
                        Text("Hold a line to remove it, if it was read wrong." + (latest.region == nil ? "" : " The region is the square the phone was in, which is yours if you were near your origin town."))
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
