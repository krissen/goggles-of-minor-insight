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
        if backup?.choices?.changesSections() == true { losses.append(String(localized: "Your choice of sections will be replaced by the file's.")) }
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
    @AppStorage("chartScales") private var scales = ""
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
    fileprivate static let colours: [Color] = [.blue, .orange, .green, .pink, .purple, .teal, .yellow, .red, .indigo, .brown, .mint, .cyan]

    private func heading(_ label: String) -> String {
        Self.ranks.contains(label) ? "RANKINGS" : capture.rank.sections?[label] ?? ""
    }

    /// The lines of the chart, as the player chose them. Kept between visits.
    private var lines: [String] { chosen.split(separator: "\n").map(String.init) }
    private func choose(_ labels: [String]) { chosen = labels.joined(separator: "\n") }

    /// How a line is drawn. After the last colour they come again dashed, then dotted.
    // shortcut: three strokes of each colour tell 36 lines apart; a thirty-seventh looks like the first.
    private struct Stroke {
        var colour = Color.gray
        var dash: [CGFloat] = []
        var style: StrokeStyle { StrokeStyle(lineWidth: 2, dash: dash) }

        static func number(_ at: Int) -> Stroke {
            Stroke(colour: RankView.colours[at % RankView.colours.count], dash: [[], [7, 4], [2, 3]][at / RankView.colours.count % 3])
        }

        /// The mark beside a name: a dot, or a piece of the line when it is dashed.
        @ViewBuilder var mark: some View {
            if dash.isEmpty {
                Circle().fill(colour).frame(width: 9, height: 9)
            } else {
                Path { $0.move(to: CGPoint(x: 0, y: 4.5)); $0.addLine(to: CGPoint(x: 18, y: 4.5)) }
                    .stroke(colour, style: StrokeStyle(lineWidth: 3, dash: dash.map { $0 * 0.75 })).frame(width: 18, height: 9)
            }
        }
    }

    /// "26" or "+16 %".
    private static func written(_ value: Double, asChange: Bool) -> String {
        guard asChange else { return Int(value).formatted() }
        let number = value.formatted(.number.precision(.fractionLength(0...(abs(value) < 10 ? 1 : 0))).sign(strategy: .always(includingZero: false)))
        return "\(number)\u{a0}%"
    }

    var body: some View {
        let days = capture.rank.measurements
        // Every statistic that has been a number, under its heading.
        let numbers = Set(days.flatMap { day in day.stats.keys.filter { day.number($0) != nil } })
        let groups = Dictionary(grouping: numbers.sorted()) { heading($0) }.mapValues { RankChart.current($0, in: days) }
        let lines = lines.filter(numbers.contains)
        // The chart's days: those within the chosen time back from today.
        let from = Self.ranges.first { $0.tag == range }?.days.map { Date().addingTimeInterval(-86400 * Double($0)) }
        let ranged = days.filter { day in from.map { start in Self.days.date(from: day.day).map { $0 >= start } ?? false } ?? true }
        let series = lines.map { label in
            (label: label, points: ranged.compactMap { day in
                Self.days.date(from: day.day).flatMap { date in day.number(label).map { (date: date, value: Double($0), region: day.region) } }
            })
        }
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
        // Each line by its name, with the values as they were measured.
        let measured = series.flatMap { line in
            Dictionary(grouping: line.points) { byRegion ? $0.region ?? unsaved : named(line.label, $0.region) }
                .map { (name: $0.key, values: $0.value.map { RankChart.Point(date: $0.date, value: $0.value) }) }
        }
        // The first region keeps the colour the regional rank has in the list; the others take the colours after the lines'.
        let drawn = byRegion ? measured.map(\.name).sorted()
            : lines.map { split && $0 == RankLog.regional ? named($0, regions[0]) : $0 } + (split ? regions.dropFirst().map { named(RankLog.regional, $0) } : [])
        // What differs from the measurement before, for the preset that shows what moved.
        let moved = numbers.sorted().filter { label in
            let values = days.compactMap { $0.number(label) }
            return values.count > 1 && values[values.count - 1] != values[values.count - 2]
        }
        let presets = Self.headings.compactMap { heading in groups[heading].map { (name: heading.isEmpty ? "OTHER" : heading, labels: $0) } }
        let scaleOf = RankChart.preset(of: lines, in: presets + [(name: "Changed", labels: moved)])
        let picked = RankChart.scale(of: scaleOf, in: scales) ?? "auto"
        let asChange = picked == "change" || picked == "auto" && RankChart.drawsChange(measured.map { $0.values.map(\.value) }, preset: scaleOf)
        // A rank is better the lower it is, so ranks rise towards the top of the chart.
        let reversed = lines.allSatisfy { heading($0) == "RANKINGS" }
        // The change is counted within the region, from its own first measurement.
        let seen = RankChart.merged(drawn.compactMap { name in
            measured.first { $0.name == name }.map { line in
                let values = asChange ? RankChart.change(line.values.map(\.value)) : line.values.map(\.value)
                return (name: name, points: zip(line.values, values).map { RankChart.Point(date: $0.date, value: $1) })
            }
        })
        // Grey is for what has not changed; every other line has a look of its own.
        var taken = 0
        let strokes = seen.map { line -> Stroke in
            if asChange, line.points.allSatisfy({ $0.value == 0 }) { return Stroke() }
            defer { taken += 1 }
            return Stroke.number(taken)
        }
        // The mark of a line in the lists below.
        let stroke = { (label: String) -> Stroke? in
            let name = byRegion && label == RankLog.regional ? drawn.first : split && label == RankLog.regional ? named(label, regions[0]) : label
            return lines.contains(label) ? seen.firstIndex { line in line.names.contains { $0 == name } }.map { strokes[$0] } : nil
        }
        let dots = series.contains { $0.points.count == 1 } || measured.map(\.values.count).reduce(0, +) <= 40 * max(lines.count, 1) / 2
        List {
            KeptRow(kind: .record, file: RankStore.file, state: kept)
            if let banner = UIImage(contentsOfFile: RankStore.banner.path) {
                Image(uiImage: banner).resizable().scaledToFit().listRowInsets(EdgeInsets()).id(capture.banners)
            }
            if days.isEmpty, !kept.locked {
                Section {
                    Text("This page will show your ranks, a chart of them over time and every value of the Player Record.")
                    Text("Start a capture, open Player Record under Achievements in the game and scroll to the end. Or scan a screenshot of the page.")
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
                    if seen.isEmpty, !lines.isEmpty, !ranged.isEmpty || from == nil {
                        Text("None of the chosen lines has a number in this time.").lookFont(.footnote).foregroundStyle(.secondary)
                    } else if seen.isEmpty, !lines.isEmpty {
                        Text("No measurements in this time. Choose a longer one below.").lookFont(.footnote).foregroundStyle(.secondary)
                    } else if seen.isEmpty {
                        Text("Tap a preset above, or a line in the lists below, to draw it.").lookFont(.footnote).foregroundStyle(.secondary)
                    } else if !series.contains(where: { $0.points.count > 1 }) {
                        // One measurement is a dot in an empty frame, which says nothing.
                        let hint = from == nil ? String(localized: "Rankings has the most measurements.") : String(localized: "Choose a longer time below, or lines with more measurements.")
                        Text("The chosen lines have only one measurement in this time. A line needs two. \(hint)")
                            .lookFont(.footnote).foregroundStyle(.secondary)
                    } else {
                        VStack(alignment: .leading, spacing: 10) {
                            Chart {
                                // The grey line first, so that the others lie on top of it.
                                ForEach(seen.indices.sorted { strokes[$0].colour == .gray && strokes[$1].colour != .gray }, id: \.self) { line in
                                    // All the names, so that VoiceOver reads them for the line's values.
                                    let name = seen[line].names.joined(separator: ", ")
                                    ForEach(seen[line].points.indices, id: \.self) { at in
                                        let point = seen[line].points[at]
                                        LineMark(x: .value("Day", point.date), y: .value("Value", point.value), series: .value("Line", name))
                                            .interpolationMethod(.monotone)
                                            .foregroundStyle(strokes[line].colour)
                                            .lineStyle(strokes[line].style)
                                        // With few measurements each one is marked; with many, the marks would be the whole line.
                                        if dots {
                                            PointMark(x: .value("Day", point.date), y: .value("Value", point.value)).symbolSize(20)
                                                .foregroundStyle(strokes[line].colour)
                                        }
                                    }
                                }
                            }
                            .chartYScale(domain: .automatic(includesZero: false, reversed: reversed))
                            // In full, with the language's thousands apart: a short form would give close ranks the same label.
                            .chartYAxis {
                                AxisMarks { _ in
                                    AxisGridLine()
                                    AxisTick()
                                    AxisValueLabel(format: FloatingPointFormatStyle<Double>.number)
                                }
                            }
                            .chartYAxisLabel(asChange ? "Change since the first measurement, %" : "")
                            .chartPlotStyle { $0.frame(height: RankChart.height) }
                            // The legend, from the top of the chart down: the latest value and every name on that line.
                            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 8, verticalSpacing: 6) {
                                ForEach(seen.indices.sorted { RankChart.above(seen[$0], seen[$1], reversed: reversed) }, id: \.self) { line in
                                    let value = Self.written(seen[line].points.last!.value, asChange: asChange)
                                    GridRow {
                                        strokes[line].mark.accessibilityHidden(true)
                                        Text(verbatim: value).monospacedDigit().gridColumnAlignment(.trailing).accessibilityHidden(true)
                                        Text(verbatim: seen[line].names.joined(separator: ", ")).foregroundStyle(.secondary)
                                            .fixedSize(horizontal: false, vertical: true)
                                            .frame(maxWidth: .infinity, alignment: .leading).accessibilityValue(value)
                                    }
                                }
                            }
                            .lookFont(.footnote)
                        }
                    }
                    Picker("Time", selection: $range) {
                        ForEach(Self.ranges, id: \.tag) { Text($0.label).tag($0.tag) }
                    }
                    .pickerStyle(.segmented)
                    Picker("Scale", selection: Binding(get: { picked }, set: { scales = RankChart.keeping($0, of: scaleOf, in: scales) })) {
                        Text("Auto").tag("auto")
                        Text("Values").tag("values")
                        Text("Change").tag("change")
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Heading("Over time")
                } footer: {
                    Text("\(ranged.count) of \(days.count) measurements shown; the first is from \(days.first?.day ?? ""), the latest from \(days.last?.day ?? ""). Auto draws values or change in per cent, whichever suits the lines. Your choice is kept for each preset.").footerFont()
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
                                            // The line's mark when it is in the chart; an empty ring when it can be, nothing when it is not a number.
                                            if let mark = stroke(stat.key) {
                                                mark.mark.frame(width: 18)
                                            } else {
                                                Circle().stroke(.secondary, lineWidth: numbers.contains(stat.key) ? 1 : 0)
                                                    .frame(width: 9, height: 9).frame(width: 18)
                                            }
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
                        Text("\(read) Tap a line to draw it or take it out of the chart. Hold a line to remove a value.")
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
