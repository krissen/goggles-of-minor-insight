import Charts
import CoreLocation
import GogglesCore
import SwiftUI
import UniformTypeIdentifiers

/// The player's record over time and the banner last seen, as files in the app's own Documents folder.
enum RankStore {
    private static let lock = NSLock()
    private static let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    static let file = KeptFile(documents.appendingPathComponent("rank.json"), empty: RankLog()) { FrameSink.note($0) }
    static let banner = documents.appendingPathComponent("banner.jpg")

    /// What a look at the record has read and not yet written. Touched only under the lock.
    nonisolated(unsafe) private static var held: RankLog?

    /// Nil when the file cannot be read.
    private static func current() -> RankLog? { held ?? file.read() }

    static func removeOld() { file.removeOld() }

    static func load() -> RankLog {
        lock.lock()
        defer { lock.unlock() }
        return current() ?? RankLog()
    }

    /// Frames are read on one queue and files are imported on another, so a change reads and writes the file in one go.
    /// With `later` the change is kept in memory, where every reader sees it, until a change without it or `save`:
    /// a look at the record reads many frames, and one write is enough for them.
    @discardableResult
    static func update(later: Bool = false, _ change: (inout RankLog) -> Void) -> RankLog {
        lock.lock()
        defer { lock.unlock() }
        guard var log = current() else { return RankLog() }
        let before = log
        change(&log)
        for line in log.correct(events: Catalog.bundled.events) where line.days > 0 {
            FrameSink.note("record: saved line '\(line.read)' merged into '\(line.name)' on \(Int(line.days)) days, \(Int(line.kept)) days keep both")
        }
        if later {
            if log != before { held = log }
        } else if log != before || held != nil {
            try? file.write(log)
            held = nil
        }
        return log
    }

    static func save() { update { _ in } }
}

/// Where the phone is, asked for when a capture starts and only if the player has turned it on.
/// The app is behind the game while it reads, so the place of the start is the place of the measurement.
final class Place: NSObject, CLLocationManagerDelegate, @unchecked Sendable {
    static let shared = Place()
    static let key = "savePlace"
    private let manager = CLLocationManager()
    /// Written on the main thread and read on the reading queue.
    private let lock = NSLock()
    private var found: CLLocationCoordinate2D?
    private(set) var last: CLLocationCoordinate2D? {
        get { lock.withLock { found } }
        set { lock.withLock { found = newValue } }
    }

    func refresh() {
        guard UserDefaults.standard.bool(forKey: Self.key) else { return last = nil }
        manager.delegate = self
        // Approximate is enough for a square of ten degrees, also where precise access was granted before.
        manager.desiredAccuracy = kCLLocationAccuracyReduced
        manager.requestWhenInUseAuthorization()
        manager.requestLocation()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        last = locations.last?.coordinate
        FrameSink.note("place found, \(manager.accuracyAuthorization == .fullAccuracy ? "precise" : "approximate") location allowed")
    }
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        FrameSink.note("place not found: \((error as NSError).domain) \((error as NSError).code)")
    }
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if manager.authorizationStatus == .authorizedWhenInUse, UserDefaults.standard.bool(forKey: Self.key) { manager.requestLocation() }
    }
}

/// Everything the player has made in the app, as one file: for a new phone, and for the day the app is removed.
struct Backup: Codable, Transferable {
    var rank: RankLog?
    var wars: WarLog?
    var raids: RaidLog?
    var wishlists: [Wishlist]?
    var wishlistMark: String?
    var template, layout, calibrationLayout: String?
    var haptics, typesOnTouch, autocorrect, sounds, savePlace: Bool?
    var touchLift: Int?
    var calibration: [String: [Double]]?
    var calibrationRounds: Int?
    var calibrationTouches: [TouchModel.Touch]?
    var appearance: String?
    var clearsBeforeInsert: Bool?
    /// Absent from a file written before the sections.
    var choices: Choices?
    var banner: Data?
    /// The item read last. Absent from a file written before it was kept.
    var lastItem: LastItem?
    /// The items read and their counts. Absent from a file written before they were kept.
    var items: ItemLog?

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { backup in
            FrameSink.note("export of all data: file made for sharing")
            return try JSONEncoder().encode(backup)
        }
            // Stamped with when it was shared, so that one export does not take the name of the one before.
            .suggestedFileName { _ in
                let stamp = DateFormatter()
                (stamp.locale, stamp.dateFormat) = (Locale(identifier: "en_US_POSIX"), "yyMMdd_HHmmss")
                return "goggles_\(stamp.string(from: Date())).json"
            }
    }

    static var current: Backup {
        // A file that cannot be read is left out, not handed on as empty; the page says so.
        func read<V, F>(_ value: V, _ file: KeptFile<F>) -> V? { file.lastReadFailed ? nil : value }
        let (rank, wars, raids, lists) = (RankStore.load(), WarStore.load(), RaidStore.load(), WishlistStore.load())
        let items = FrameSink.readItems.load()
        return Backup(
            rank: read(rank, RankStore.file), wars: read(wars, WarStore.file), raids: read(raids, RaidStore.file), wishlists: read(lists, WishlistStore.file),
            wishlistMark: UserDefaults.standard.string(forKey: WishlistStore.markKey), template: UserDefaults.standard.string(forKey: FrameSink.templateKey),
            layout: SharedStore.layout, calibrationLayout: SharedStore.calibrationLayout,
            haptics: SharedStore.haptics, typesOnTouch: SharedStore.typesOnTouch, autocorrect: SharedStore.autocorrect,
            sounds: SharedStore.sounds, savePlace: UserDefaults.standard.bool(forKey: Place.key), touchLift: SharedStore.touchLift,
            calibration: SharedStore.calibration.mapValues { [$0.x, $0.y] },
            calibrationRounds: SharedStore.calibrationRounds, calibrationTouches: SharedStore.calibrationTouches,
            appearance: UserDefaults.standard.string(forKey: Appearance.key), clearsBeforeInsert: SharedStore.clearsBeforeInsert,
            choices: Choices.current(), banner: try? Data(contentsOf: RankStore.banner), lastItem: LastItem.load(),
            items: read(items, FrameSink.readItems.file))
    }

    private static func pairs(_ calibration: [String: [Double]]) -> [String: [Double]] { calibration.filter { $0.value.count == 2 } }

    var calibrationLoss: CalibrationLoss? {
        CalibrationLoss.of(
            phone: SharedStore.calibration.mapValues { [$0.x, $0.y] }, layout: SharedStore.calibrationLayout,
            touches: SharedStore.calibrationTouches, rounds: SharedStore.calibrationRounds,
            file: calibration.map(Self.pairs), fileLayout: calibrationLayout, fileTouches: calibrationTouches, fileRounds: calibrationRounds)
    }

    private func restoreWishlists() {
        if let wishlists {
            var added = 0
            WishlistStore.update { added = $0.add(wishlists) }
            FrameSink.note("wishlist restore: \(Int(added)) lists added")
        }
        if let wishlistMark {
            UserDefaults.standard.set(wishlistMark, forKey: WishlistStore.markKey)
            FrameSink.note("wishlist mark restored")
        }
    }

    /// Settings in the file replace the app's, and so do its days of the record; see `Import` for what is asked first.
    func restore() {
        if let rank { RankStore.update { $0.merge(rank) } }
        if let wars { WarStore.update { $0.merge(wars) } }
        if let raids {
            var added = 0
            RaidStore.update { added = $0.merge(raids) }
            FrameSink.note("raid restore: \(Int(added)) raids added")
        }
        restoreWishlists()
        lastItem?.restore()
        if let items {
            var added = 0
            FrameSink.readItems.update { added = $0.merge(items) }
            FrameSink.note("item restore: \(Int(added)) items added")
        }
        choices?.restore()
        if Banner.restore(banner, to: RankStore.banner) { FrameSink.note("restore: banner written") }
        FrameSink.note("restore: \(rank?.measurements.count ?? 0) measurements and \(wars?.wars.count ?? 0) wars merged, the file's settings replace the app's")
        if let template { UserDefaults.standard.set(template, forKey: FrameSink.templateKey) }
        if let savePlace { UserDefaults.standard.set(savePlace, forKey: Place.key) }
        if let appearance { UserDefaults.standard.set(appearance, forKey: Appearance.key) }
        if let layout { SharedStore.layout = layout }
        if let haptics { SharedStore.haptics = haptics }
        if let typesOnTouch { SharedStore.typesOnTouch = typesOnTouch }
        if let autocorrect { SharedStore.autocorrect = autocorrect }
        if let sounds { SharedStore.sounds = sounds }
        if let clearsBeforeInsert { SharedStore.clearsBeforeInsert = clearsBeforeInsert }
        if let touchLift { SharedStore.touchLift = touchLift }
        guard let calibration else { return }
        let new = Self.pairs(calibration)
        if new != SharedStore.calibration.mapValues({ [$0.x, $0.y] }) {
            SharedStore.calibration = new.mapValues { CGPoint(x: $0[0], y: $0[1]) }
            SharedStore.calibrationLayout = new.isEmpty ? nil : calibrationLayout
            // A file from before these were kept: the app's own touches do not belong to its offsets.
            SharedStore.calibrationRounds = calibrationRounds ?? 0
            SharedStore.calibrationTouches = calibrationTouches ?? []
            FrameSink.note("restore: calibration replaced")
        } else {
            // The same offsets: what the file lacks is kept.
            if let calibrationLayout { SharedStore.calibrationLayout = calibrationLayout }
            if let calibrationRounds { SharedStore.calibrationRounds = calibrationRounds }
            if let calibrationTouches { SharedStore.calibrationTouches = calibrationTouches }
        }
    }
}

/// A file the player chose, read but not yet taken in: one of the app's own, or a list of ranks.
struct Import {
    let backup: Backup?
    let ranks: RankLog
    let unread: [String]

    init(_ data: Data) {
        backup = try? JSONDecoder().decode(Backup.self, from: data)
        var ranks = RankLog()
        unread = backup == nil ? ranks.importCSV(String(decoding: data, as: UTF8.self)) : []
        self.ranks = ranks
    }

    /// What the phone would lose, in words for the player; empty when nothing.
    var losses: [String] {
        var losses: [String] = []
        switch backup?.calibrationLoss {
        case .removed: losses.append(String(localized: "The calibration on this phone will be removed."))
        case .replaced: losses.append(String(localized: "The calibration on this phone will be replaced by the file's."))
        case nil: break
        }
        if backup?.choices?.changesSections() == true { losses.append(String(localized: "The sections turned on and off will be replaced by the file's.")) }
        if Banner.replaces(at: RankStore.banner, with: backup?.banner) { losses.append(String(localized: "The banner on the record page will be replaced by the file's.")) }
        let days = RankStore.load().daysLost(to: backup?.rank ?? ranks, wholeDays: backup != nil)
        if days > 0 { losses.append(String(localized: "\(days) days of the record will be replaced by the file's.")) }
        return losses
    }

    func run() {
        FrameSink.note(backup == nil ? "import: a list of ranks, \(unread.count) lines not read" : "import: a file of all data")
        if let backup { backup.restore() } else { RankStore.update { $0.merge(ranks, wholeDays: false) } }
    }
}

/// The player's record: the banner, the ranks now and since last time, any statistic over time, and the data's way in and out.
struct RankView: View {
    @ObservedObject var capture: Capture
    /// Goes to the tab where the reading is started.
    var openStart: () -> Void = {}
    @AppStorage("chartLines") private var chosen = RankView.ranks.joined(separator: "\n")
    @AppStorage("chartScale") private var scale = "auto"
    @AppStorage("chartRange") private var range = "1Y"
    @State private var kept = KeptState()
    /// The times the chart can show, back from today. A year is the default: long enough for a trend, short
    /// enough to leave out a step from an old change in how the game counts.
    private static let ranges: [(tag: String, days: Int?, label: String)] = [
        ("1M", 31, String(localized: "1M")), ("3M", 92, String(localized: "3M")), ("6M", 183, String(localized: "6M")),
        ("1Y", 366, String(localized: "1Y")), ("All", nil, String(localized: "All")),
    ]
    /// The headings unfolded in the list. The rankings are open until folded; the rest are folded until opened.
    @State private var open: Set<String> = []
    @State private var folded: Set<String> = []
    @Environment(\.look) private var look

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
        // Beside other lines it is split too, once the measurements are from more than one region:
        // joined into one line, a move to another region would look like a change in rank.
        let unsaved = String(localized: "Region not saved")
        let regions = Set(series.first { $0.label == RankLog.regional }?.points.map { $0.region ?? unsaved } ?? []).sorted()
        let split = !byRegion && regions.count > 1
        let named = { (label: String, region: String?) in
            split && label == RankLog.regional ? "\(label), \(region ?? unsaved)" : label
        }
        let points = series.flatMap { line in
            line.points.map { point in
                // The change is counted within the region, from its own first measurement.
                let first = line.points.first { $0.value != 0 && named(line.label, $0.region) == named(line.label, point.region) }
                return (date: point.date, line: byRegion ? point.region ?? unsaved : named(line.label, point.region),
                        value: asChange ? (point.value / (first?.value ?? 1) - 1) * 100 : point.value)
            }
        }
        // The first region keeps the colour the regional rank has in the list; the others take the colours after the lines'.
        let drawn = byRegion ? Array(Set(points.map(\.line))).sorted()
            : lines.map { split && $0 == RankLog.regional ? named($0, regions[0]) : $0 } + (split ? regions.dropFirst().map { named(RankLog.regional, $0) } : [])
        // What differs from the measurement before, for the preset that shows what moved.
        let moved = numbers.sorted().filter { label in
            let values = days.compactMap { $0.number(label) }
            return values.count > 1 && values[values.count - 1] != values[values.count - 2]
        }
        List {
            KeptRow(kind: .record, file: RankStore.file, state: kept)
            if let banner = UIImage(contentsOfFile: RankStore.banner.path) {
                Image(uiImage: banner).resizable().scaledToFit().listRowInsets(EdgeInsets()).id(capture.banners)
            }
            if days.isEmpty, !kept.locked {
                Section {
                    Text("Your ranks, a chart of them over time and every value of the Player Record will be here.")
                    Text("Start a capture, open Player Record in the game, under Achievements, and scroll to the end. A screenshot of it can be scanned instead.")
                        .foregroundStyle(.secondary)
                    Button("Go to Start") {
                        FrameSink.note("record: to Start from the empty page")
                        openStart()
                    }
                }
            } else if !days.isEmpty {
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(Self.headings.filter { groups[$0] != nil }, id: \.self) { heading in
                                Button(heading.isEmpty ? String(localized: "Other") : heading.capitalized) { choose(groups[heading]!) }
                            }
                            if !moved.isEmpty { Button("Changed") { choose(moved) } }
                            Button("Clear") { choose([]) }
                        }
                        .chipButton()
                    }
                    if points.isEmpty, !lines.isEmpty, !ranged.isEmpty || from == nil {
                        Text("None of the chosen lines has a number in this time.").lookFont(.footnote).foregroundStyle(.secondary)
                    } else if points.isEmpty, !lines.isEmpty {
                        Text("No measurements in this time. Choose a longer one below.").lookFont(.footnote).foregroundStyle(.secondary)
                    } else if points.isEmpty {
                        Text("Tap a preset above, or a line in the lists below, to draw it.").lookFont(.footnote).foregroundStyle(.secondary)
                    } else if !series.contains(where: { $0.points.count > 1 }) {
                        // One measurement is a dot in an empty frame, which says nothing.
                        let hint = from == nil ? String(localized: "Rankings has the most measurements.") : String(localized: "Choose a longer time below, or lines with more measurements.")
                        Text("The chosen lines have one measurement in this time, so there is nothing to compare yet. A line is drawn from the second one. \(hint)")
                            .lookFont(.footnote).foregroundStyle(.secondary)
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
                        // The lines have the colours of their marks in the lists below; the legend names them here too.
                        .chartForegroundStyleScale(domain: drawn, range: drawn.indices.map { Self.colours[$0 % Self.colours.count] })
                        .chartLegend(.visible)
                        // A rank is better the lower it is, so ranks rise towards the top of the chart.
                        .chartYScale(domain: .automatic(includesZero: false, reversed: lines.allSatisfy { heading($0) == "RANKINGS" }))
                        .chartYAxisLabel(asChange ? "Change since the first measurement, %" : "")
                        .frame(height: 240)
                    }
                    Picker("Time", selection: $range) {
                        ForEach(Self.ranges, id: \.tag) { Text($0.label).tag($0.tag) }
                    }
                    .pickerStyle(.segmented)
                    Picker("Scale", selection: $scale) {
                        Text("Auto").tag("auto")
                        Text("Values").tag("values")
                        Text("Change").tag("change")
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Heading("Over time")
                } footer: {
                    Text("\(ranged.count) of \(days.count) measurements shown; the first is from \(days.first?.day ?? ""), the latest from \(days.last?.day ?? ""). Auto draws values when the lines are of one size, and change in per cent when they are not.").footerFont()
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
                                            Text(verbatim: stat.key)
                                            Spacer()
                                            if values.count > 1 {
                                                // For a rank down is better; for everything else the sign is all that is said.
                                                let change = values[values.count - 1] - values[values.count - 2]
                                                let better = heading == "RANKINGS" ? change < 0 : change > 0
                                                if change != 0 {
                                                    Text((change > 0 ? "+" : "−") + "\(abs(change))").foregroundStyle(better ? .green : .red)
                                                }
                                            }
                                            Text(verbatim: stat.value).foregroundStyle(.secondary)
                                        }
                                        .monospacedDigit()
                                    }
                                    .disabled(!numbers.contains(stat.key))
                                    .foregroundStyle(.primary)
                                    .contextMenu {
                                        Button("Remove \(stat.key)", role: .destructive) {
                                            capture.rank = RankStore.update { $0.remove(stat.key, day: latest.day) }
                                            FrameSink.note("record: a value removed")
                                        }
                                    }
                                }
                                .lookFont(.footnote)
                                .listRowInsets(EdgeInsets(top: 0, leading: 28, bottom: 0, trailing: 16))
                            } label: {
                                let name = heading.isEmpty ? String(localized: "Other") : heading.capitalized
                                let count = Text(verbatim: "  \(grouped[heading]!.count)").foregroundStyle(.secondary)
                                Text("\(Text(verbatim: name))\(count)")
                            }
                        }
                    } header: {
                        Heading("Latest")
                    } footer: {
                        let read = latest.region.map { String(localized: "Read \(latest.day) in \($0).") } ?? String(localized: "Read \(latest.day).")
                        let region = latest.region == nil ? "" : " " + String(localized: "The region is the square the phone was in, which is yours if you were near your origin town.")
                        Text("\(read) Tap a line to draw it or take it out of the chart. Hold a line to remove one that was read wrong.\(region)")
                            .footerFont()
                    }
                }
            }
        }
        .keptWarning(RankStore.file, $kept) { capture.rank = RankStore.load() }
        .themedPage()
        .themedTitle("Player record")
        // The values are many and short: their lines are lower than a list's usual ones. The game's look has 32,
        // the least that is recommended for a dense table.
        .environment(\.defaultMinListRowHeight, look == .game ? 32 : 26)
    }
}
