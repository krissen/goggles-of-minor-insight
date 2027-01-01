import Foundation
import GogglesCore
import SwiftUI

/// The kingdom raids the player has started, kept in a file like the wars.
enum RaidStore {
    private static let lock = NSLock()
    static let file = KeptFile(FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("raids.json"), empty: RaidLog()) { FrameSink.note($0) }

    static func removeOld() { file.removeOld() }

    static func load() -> RaidLog { file.load() }

    /// Frames are read on one queue and files are imported on another, so a change reads and writes the file in one go.
    @discardableResult
    static func update(_ change: (inout RaidLog) -> Void) -> RaidLog {
        lock.lock()
        defer { lock.unlock() }
        guard var log = file.read() else { return RaidLog() }
        let before = log
        change(&log)
        do {
            if log != before {
                try file.write(log)
                let changed = log
                DispatchQueue.main.async { MainActor.assumeIsolated { Raids.shared.log = changed } }
            }
        } catch {
            FrameSink.note("raid: the count was not saved: \(FrameSink.code(error))")
        }
        return log
    }

    /// A change the player asks for on a page. False when the file cannot be read: nothing is changed, and the player is told.
    @MainActor static func asked(_ change: (inout RaidLog) -> Void) -> Bool {
        update(change)
        guard file.lastReadFailed else { return true }
        FrameSink.note("raid: nothing changed, the saved raids cannot be read")
        Notices.shared.show(Notice(KeptKind.raids.locked, failed: true))
        return false
    }

    /// Marks a raid as Duo or Single. It may have been removed since its notice was sent.
    static func mark(_ id: UUID, duo: Bool) {
        var passed: RaidLog.Passed?
        guard let raid = update({ passed = $0.mark(id, duo: duo, calendar: .current) }).entries.first(where: { $0.id == id }) else {
            return FrameSink.note(file.lastReadFailed ? "raid: not marked, the saved raids cannot be read" : "raid: not marked, it is no longer kept")
        }
        FrameSink.note(RaidLog.markedLine(raid))
        if let passed { FrameSink.note(RaidLog.passedLine(passed)) }
    }
}

/// The count as the page shows it. A raid is counted during a capture and marked from a notice, both behind the page's back.
@MainActor final class Raids: ObservableObject {
    static let shared = Raids()
    @Published var log = RaidStore.load() {
        didSet { (periods, everything) = (nil, nil) }
    }
    private var periods: [RaidLog.Span]?
    private var everything: Count?
    private var current: Count?
    private var order = RaidLog.Order.most

    /// A count of raids with its rows, made when the log has changed and not at every drawing of the page.
    struct Count {
        let raids: Int
        let sum: Decimal
        let since: Date?
        let kinds: [RaidLog.Kind]

        /// The ten newest raids of a kind: the log can hold thousands.
        init(_ entries: [RaidLog.Entry], since: Date? = nil, order: RaidLog.Order) {
            (raids, sum, self.since) = (entries.count, RaidLog.orns(entries), since ?? entries.first?.date)
            kinds = RaidLog.kinds(entries, keeping: 10, order: order)
        }
    }

    var spans: [RaidLog.Span] {
        if let periods { return periods }
        let spans = log.spans
        (periods, current) = (spans, nil)
        return spans
    }

    /// The rows made for another order are made again.
    private func use(_ order: RaidLog.Order) {
        if order != self.order { (self.order, current, everything) = (order, nil, nil) }
    }

    func thisPeriod(_ order: RaidLog.Order) -> Count {
        use(order)
        let now = spans[0]
        if let current { return current }
        let count = Count(now.entries, since: now.start, order: order)
        current = count
        return count
    }

    func total(_ order: RaidLog.Order) -> Count {
        use(order)
        if let everything { return everything }
        let count = Count(log.counted, since: log.totalFrom, order: order)
        everything = count
        return count
    }
}

/// The Kingdom tab: the war and the raids, one at a time, with a choice at the top when both are on.
struct KingdomView: View {
    typealias Side = KingdomSide
    @ObservedObject var capture: Capture
    @AppStorage(Part.kingdom.key) private var war = Part.kingdom.onByDefault
    @AppStorage(RaidLog.key) private var raids = false
    @State var side = Side.war
    @ObservedObject private var actions = NoticeActions.shared

    var body: some View {
        let choice = war && raids ? $side : nil
        Group {
            if raids, side == .raids || !war { RaidsView(choice: choice) } else { WarView(capture: capture, choice: choice) }
        }
        .themedTitle(choice != nil ? "Kingdom" : raids ? "Kingdom raids" : "Kingdom war")
        .onChange(of: actions.side, initial: true) { _, asked in
            guard let asked else { return }
            (side, actions.side) = (asked, nil)
        }
        // A notice of a war asks about that war, which only its own page can answer.
        .onChange(of: actions.readAgain, initial: true) { _, asked in
            guard asked != nil else { return }
            if war || !raids { side = .war } else { actions.readAgain = nil }
        }
    }
}

/// The first row of both of Kingdom's pages. Nothing when only one of them is on.
struct KingdomChoice: View {
    let choice: Binding<KingdomView.Side>?

    var body: some View {
        if let choice {
            Picker("Kingdom", selection: choice) {
                Text("War").tag(KingdomView.Side.war)
                Text("Raids").tag(KingdomView.Side.raids)
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }
    }
}

/// What the player's raids have cost, in the view chosen at the top.
struct RaidsView: View {
    var choice: Binding<KingdomView.Side>?
    @ObservedObject private var raids = Raids.shared
    @AppStorage(RaidLog.Order.dayKey) private var dayOrder = RaidLog.Order.latest
    @AppStorage(RaidLog.Order.spanKey) private var spanOrder = RaidLog.Order.most
    @AppStorage(RaidLog.Pane.day.key) private var day = RaidLog.Pane.day.onByDefault
    @AppStorage(RaidLog.Pane.week.key) private var week = RaidLog.Pane.week.onByDefault
    @AppStorage(RaidLog.Pane.month.key) private var month = RaidLog.Pane.month.onByDefault
    @AppStorage(RaidLog.Pane.period.key) private var period = RaidLog.Pane.period.onByDefault
    @AppStorage(RaidLog.Pane.total.key) private var total = RaidLog.Pane.total.onByDefault
    @State var chosen = RaidLog.Pane.day
    /// A date in the day, week or month in view, nil for the one going on.
    @State private var date: Date?
    /// The rows that are not as they start: today starts open, and all else folded.
    @State private var turned: Set<String> = []
    @State private var asksPeriod = false
    @State private var showsAll = false
    @State private var kept = KeptState()
    @Environment(\.look) private var look

    private var panes: [RaidLog.Pane] { zip(RaidLog.Pane.allCases, [day, week, month, period, total]).filter(\.1).map(\.0) }

    var body: some View {
        let panes = panes
        let pane = panes.contains(chosen) ? chosen : panes.first
        List {
            KeptRow(kind: .raids, file: RaidStore.file, state: kept)
            // A section of their own: in the system's look the card under them then has round corners.
            Section {
                KingdomChoice(choice: choice)
                if panes.count > 1 {
                    Picker("View", selection: Binding(get: { pane ?? chosen }, set: { (chosen, date) = ($0, nil) })) {
                        ForEach(panes, id: \.self) { Self.name($0).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
            }
            if raids.log.entries.isEmpty, !kept.locked {
                Text("No raid has been counted yet. Start a capture, open a raid of your kingdom in the game and start it.").foregroundStyle(.secondary)
            }
            // A file that cannot be read has no sums: none would be true.
            if !kept.locked {
                switch pane {
                case .day: calendar(.day)
                case .week: calendar(.week)
                case .month: calendar(.month)
                case .period: periods
                case .total: everything
                case nil: Text("Every view is off. Turn one on behind the gear.").foregroundStyle(.secondary)
                }
            }
        }
        .themedPage()
        .keptWarning(RaidStore.file, $kept) { raids.log = RaidStore.load() }
        .navigationDestination(isPresented: $showsAll) { AllRaidsView() }
    }

    static func name(_ pane: RaidLog.Pane) -> Text {
        switch pane {
        case .day: Text("Day")
        case .week: Text("Week")
        case .month: Text("Month")
        case .period: Text("Period")
        case .total: Text("Total")
        }
    }

    // MARK: Day, week and month

    @ViewBuilder private func calendar(_ length: RaidLog.Period) -> some View {
        let shown = length.interval(of: date ?? .now, calendar: .current)
        let days = raids.log.days(length, of: shown.start, calendar: .current)
        let all = days.flatMap(\.entries)
        SteppedSum(length: length, date: $date, sum: RaidLog.orns(all), detail: Text(verbatim: "\(title(shown, length)) · \(raidCount(all.count))"))
        if length == .day {
            ForEach(days, id: \.day) { day, entries in kindRows(RaidLog.kinds(entries.reversed(), order: dayOrder), in: "\(day)", dated: false) }
        } else {
            ForEach(days, id: \.day) { day, entries in
                let open = isOpen("\(day)", from: Calendar.current.isDateInToday(day))
                FoldRow(isOpen: open) { turned.formSymmetricDifference(["\(day)"]) } label: {
                    CountLabel(title: dayTitle(day), count: entries.count, sum: RaidLog.orns(entries)).bold()
                }
                if open { kindRows(RaidLog.kinds(entries.reversed(), order: dayOrder), in: "\(day)", dated: false) }
            }
        }
    }

    private func title(_ shown: DateInterval, _ length: RaidLog.Period) -> String {
        switch length {
        case .day: shown.start.formatted(date: .long, time: .omitted)
        case .week: raidDates(shown.start, shown.end.addingTimeInterval(-1))
        case .month: shown.start.formatted(.dateTime.month(.wide).year())
        }
    }

    // MARK: Period and total

    @ViewBuilder private var periods: some View {
        let spans = raids.spans
        let now = raids.thisPeriod(spanOrder)
        SumRow(sum: now.sum, detail: since(now))
        kindRows(now.kinds, in: "now", dated: true)
        Button { asksPeriod = true } label: { Text("Start a new period").frame(maxWidth: .infinity) }
            .secondaryButton().controlSize(.large).buttonRow(look)
            .disabled(now.raids == 0)
            .confirmationDialog("Start a new period?", isPresented: $asksPeriod, titleVisibility: .visible) {
                Button("Start a new period") {
                    if RaidStore.asked({ $0.reset(at: Date()) }) { FrameSink.note(RaidLog.resetLine) }
                }
            } message: {
                Text("The count starts again from 0. The raids so far are kept under Earlier periods.")
            }
        allRaids
        if spans.count > 1 {
            Section {
                ForEach(spans.dropFirst(), id: \.end) { span in
                    let id = "\(span.end ?? .distantPast)"
                    let open = isOpen(id, from: false)
                    FoldRow(isOpen: open) { turned.formSymmetricDifference([id]) } label: {
                        CountLabel(title: Text(verbatim: raidDates(span.start ?? span.entries[0].date, span.end ?? .now)),
                                   count: span.entries.count, sum: RaidLog.orns(span.entries))
                    }
                    if open { kindRows(RaidLog.kinds(span.entries, keeping: 10, order: spanOrder), in: id, dated: true) }
                }
            } header: {
                Heading("Earlier periods")
            }
        }
    }

    @ViewBuilder private var everything: some View {
        let total = raids.total(spanOrder)
        SumRow(sum: total.sum, detail: since(total))
        kindRows(total.kinds, in: "total", dated: true)
        allRaids
    }

    private func since(_ count: Raids.Count) -> Text {
        guard let since = count.since else { return Text(verbatim: raidCount(count.raids)) }
        return Text("\(count.raids) raids since \(since.formatted(date: .long, time: .omitted))")
    }

    private var allRaids: some View {
        Button { showsAll = true } label: { Text("All raids").frame(maxWidth: .infinity) }
            .secondaryButton().controlSize(.large).buttonRow(look)
    }

    // MARK: Rows of a kind

    private func isOpen(_ id: String, from start: Bool) -> Bool { start != turned.contains(id) }

    /// A row a kind, which opens to its raids; a kind of one raid is that raid. `place` parts one list's rows from another's.
    private func kindRows(_ kinds: [RaidLog.Kind], in place: String, dated: Bool) -> some View {
        ForEach(kinds) { kind in
            let id = "\(place) \(kind.id)"
            if kind.count == 1, let raid = kind.entries.first {
                RaidRow(raid: raid, style: .alone, dated: dated)
            } else {
                let open = isOpen(id, from: false)
                FoldRow(isOpen: open) { turned.formSymmetricDifference([id]) } label: {
                    HStack {
                        SideBySide {
                            Text(verbatim: kind.name)
                            Text(verbatim: kind.share.map { "\(kind.count.formatted()) × \($0.formatted())" } ?? raidCount(kind.count))
                                .lookFont(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 4)
                        Text(kind.sum, format: .number).monospacedDigit().fixedSize()
                    }
                }
                if open {
                    ForEach(kind.entries) { RaidRow(raid: $0, style: .opened, dated: dated) }
                }
            }
        }
    }
}

/// Every raid, a month at a time, the newest first under its date.
struct AllRaidsView: View {
    @ObservedObject private var raids = Raids.shared
    @State private var date: Date?

    private enum Line: Identifiable {
        case day(Date), raid(RaidLog.Entry)

        var id: String {
            switch self {
            case .day(let day): "\(day.timeIntervalSince1970)"
            case .raid(let raid): raid.id.uuidString
            }
        }
    }

    var body: some View {
        let shown = RaidLog.Period.month.interval(of: date ?? .now, calendar: .current)
        let days = raids.log.days(.month, of: shown.start, calendar: .current)
        let all = days.flatMap(\.entries)
        List {
            SteppedSum(length: .month, date: $date, sum: RaidLog.orns(all),
                       detail: Text(verbatim: "\(shown.start.formatted(.dateTime.month(.wide).year())) · \(raidCount(all.count))"))
            PartedRows(items: days.flatMap { [Line.day($0.day)] + $0.entries.map(Line.raid) }) { line in
                switch line {
                case .day(let day): SubHeading(verbatim: day.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                case .raid(let raid): RaidRow(raid: raid, style: .full, dated: false)
                }
            }
            // A month of its own starts at its first part again.
            .id(shown.start)
        }
        .themedPage()
        .themedTitle("All raids")
    }
}

/// The sum at the head of a view.
private struct SumRow: View {
    let sum: Decimal
    let detail: Text

    var body: some View {
        VStack(spacing: 4) {
            Text("\(sum.formatted()) orns").lookFont(.title2).monospacedDigit()
            detail.lookFont(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        // The line under a row starts under its first text, which here is centred.
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        .accessibilityElement(children: .combine)
    }
}

/// The sum of a day, week or month between the arrows to the one before and after.
private struct SteppedSum: View {
    let length: RaidLog.Period
    @Binding var date: Date?
    let sum: Decimal
    let detail: Text

    var body: some View {
        let shown = length.interval(of: date ?? .now, calendar: .current)
        HStack {
            step(-1, "Earlier", "chevron.left", from: shown.start)
            SumRow(sum: sum, detail: detail)
            step(1, "Later", "chevron.right", from: shown.start).disabled(shown.end > .now)
        }
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
    }

    private func step(_ count: Int, _ label: LocalizedStringKey, _ image: String, from start: Date) -> some View {
        Button {
            let to = length.step(count, from: start, calendar: .current)
            // Back at the one going on, the page follows the date again.
            date = length.interval(of: to, calendar: .current).contains(.now) ? nil : to
        } label: {
            Label(label, systemImage: image).labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        }
        .bareButton()
        .foregroundStyle(.tint)
    }
}

/// A date or a span of dates with its number of raids and their sum.
private struct CountLabel: View {
    let title: Text
    let count: Int
    let sum: Decimal

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                title
                Text(verbatim: raidCount(count)).lookFont(.footnote).foregroundStyle(.secondary)
            }
            Spacer()
            Text(sum, format: .number).monospacedDigit()
        }
    }
}

/// A raid with the player's own part of its cost. A swipe marks it as Duo or Single, or removes it.
private struct RaidRow: View {
    /// A row of its kind that stands for itself, one under its opened kind, or one among raids of every kind.
    enum Style { case alone, opened, full }

    let raid: RaidLog.Entry
    let style: Style
    /// Whether the row says which day, for a list that is not parted by day.
    let dated: Bool

    var body: some View {
        HStack {
            switch style {
            case .alone:
                SideBySide {
                    Text(verbatim: raid.name)
                    Text(verbatim: detail()).lookFont(.footnote).foregroundStyle(.secondary)
                }
            case .opened:
                Text(verbatim: detail()).foregroundStyle(Look.quiet).padding(.leading, 16)
            case .full:
                VStack(alignment: .leading) {
                    Text(verbatim: raid.name)
                    Text(verbatim: detail(inAll: true)).lookFont(.footnote).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 4)
            Text(raid.share, format: .number).foregroundStyle(style == .opened ? Look.quiet : .primary).monospacedDigit().fixedSize()
        }
        .accessibilityElement(children: .combine)
        // The space of the chevron of the rows that open, so that the sums stand under each other.
        .padding(.trailing, style == .full ? 0 : FoldRow<Text>.chevronSpace)
        .rowSwipes(raid.duo ? "Single" : "Duo", action: { RaidStore.mark(raid.id, duo: !raid.duo) }) {
            if RaidStore.asked({ $0.remove(raid.id) }) { FrameSink.note(RaidLog.removedLine(raid)) }
        }
    }

    private func detail(inAll: Bool = false) -> String {
        [raid.date.formatted(date: dated ? .abbreviated : .omitted, time: .shortened),
         raid.berserk ? String(localized: "berserk") : nil,
         !raid.duo ? nil : inAll ? String(localized: "Duo, \(raid.cost.formatted()) in all") : String(localized: "Duo")].compactMap { $0 }.joined(separator: " · ")
    }
}

private func raidCount(_ count: Int) -> String { String(localized: "\(count) raids") }

private func raidDates(_ start: Date, _ end: Date) -> String {
    (start..<max(start, end)).formatted(.interval.day().month(.abbreviated).year())
}
