import Foundation
import GogglesCore
import SwiftUI

/// The kingdom raids the player has started, kept in a file like the wars.
enum RaidStore {
    private static let lock = NSLock()
    private static let file = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("raids.json")

    static func load() -> RaidLog {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(RaidLog.self, from: $0) } ?? RaidLog()
    }

    /// Frames are read on one queue and files are imported on another, so a change reads and writes the file in one go.
    @discardableResult
    static func update(_ change: (inout RaidLog) -> Void) -> RaidLog {
        lock.lock()
        defer { lock.unlock() }
        var log = load()
        let before = log
        change(&log)
        do {
            if log != before {
                try JSONEncoder().encode(log).write(to: file, options: .atomic)
                DispatchQueue.main.async { MainActor.assumeIsolated { Raids.shared.log = load() } }
            }
        } catch {
            FrameSink.note("raid: the count was not saved: \(FrameSink.code(error))")
        }
        return log
    }

    /// Marks a raid as Duo or Alone. It may have been removed since its notice was sent.
    static func mark(_ id: UUID, duo: Bool) {
        var passed: RaidLog.Passed?
        guard let raid = update({ passed = $0.mark(id, duo: duo, calendar: .current) }).entries.first(where: { $0.id == id }) else {
            return FrameSink.note("raid: not marked, it is no longer kept")
        }
        FrameSink.note(RaidLog.markedLine(raid))
        if let passed { FrameSink.note(RaidLog.passedLine(passed)) }
    }
}

/// The count as the page shows it. A raid is counted during a capture and marked from a notice, both behind the page's back.
@MainActor final class Raids: ObservableObject {
    static let shared = Raids()
    @Published var log = RaidStore.load()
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

/// What the player's raids have cost: the blocks chosen behind the gear, one under the other.
struct RaidsView: View {
    var choice: Binding<KingdomView.Side>?
    @ObservedObject private var raids = Raids.shared
    @AppStorage(RaidLog.calendarKey) private var byCalendar = true
    @AppStorage(RaidLog.periodsKey) private var byPeriod = false
    @State private var length = RaidLog.Period.week
    /// A day in the week or month in view, nil for the one going on.
    @State private var day: Date?
    /// Whether the raids of the period going on are listed. Until the player chooses, only when the calendar does not list them.
    @State private var listed: Bool?
    @State private var asksPeriod = false
    @Environment(\.look) private var look

    var body: some View {
        List {
            KingdomChoice(choice: choice)
            if raids.log.entries.isEmpty {
                Text("No raid has been counted yet. Start a capture, open a raid of your kingdom in the game and start it.").foregroundStyle(.secondary)
            }
            if byCalendar { calendar }
            if byPeriod { periods }
            if !byCalendar && !byPeriod {
                Text("Calendar and Periods are both off. Turn one on behind the gear.").foregroundStyle(.secondary)
            }
        }
        .themedPage()
    }

    // MARK: Calendar

    @ViewBuilder private var calendar: some View {
        let shown = length.interval(of: day ?? .now, calendar: .current)
        let days = raids.log.days(length, of: shown.start, calendar: .current)
        Section {
            Picker("Length", selection: $length) {
                Text("Day").tag(RaidLog.Period.day)
                Text("Week").tag(RaidLog.Period.week)
                Text("Month").tag(RaidLog.Period.month)
            }
            .pickerStyle(.segmented)
            .listRowSeparator(.hidden)
            HStack {
                step(-1, "Earlier", "chevron.left", from: shown.start)
                sum(days.flatMap(\.entries), Text(verbatim: "\(title(shown)) · \(Self.count(days.flatMap(\.entries)))"))
                step(1, "Later", "chevron.right", from: shown.start).disabled(shown.end > .now)
            }
            // The line under a row starts under its first text, which here is centred.
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
            ForEach(days, id: \.day) { day, entries in
                HStack {
                    VStack(alignment: .leading) {
                        name(day)
                        Text(verbatim: Self.count(entries)).lookFont(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(RaidLog.orns(entries), format: .number).monospacedDigit()
                }
                .bold()
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                ForEach(entries) { RaidRow(raid: $0, dated: false) }
            }
        } header: {
            Heading("Calendar")
        }
    }

    private func step(_ count: Int, _ label: LocalizedStringKey, _ image: String, from start: Date) -> some View {
        Button {
            let to = length.step(count, from: start, calendar: .current)
            // Back at the one going on, the page follows the date again.
            day = length.interval(of: to, calendar: .current).contains(.now) ? nil : to
        } label: {
            Label(label, systemImage: image).labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        }
        .bareButton()
        .foregroundStyle(.tint)
    }

    private func title(_ shown: DateInterval) -> String {
        switch length {
        case .day: shown.start.formatted(date: .long, time: .omitted)
        case .week: Self.dates(shown.start, shown.end.addingTimeInterval(-1))
        case .month: shown.start.formatted(.dateTime.month(.wide).year())
        }
    }

    private func name(_ day: Date) -> Text {
        if Calendar.current.isDateInToday(day) { return Text("Today") }
        if Calendar.current.isDateInYesterday(day) { return Text("Yesterday") }
        return Text(day, format: .dateTime.weekday(.wide).day().month(.wide))
    }

    // MARK: Periods

    @ViewBuilder private var periods: some View {
        let spans = raids.log.spans
        if let now = spans.first {
            Section {
                let since = now.start ?? now.entries.first?.date
                sum(now.entries, since.map { Text("\(now.entries.count) raids since \($0.formatted(date: .long, time: .omitted))") } ?? Text(verbatim: Self.count(now.entries)))
                if !now.entries.isEmpty {
                    DisclosureGroup("Raids", isExpanded: Binding(get: { listed ?? !byCalendar }, set: { listed = $0 })) { rows(now) }
                }
                Button { asksPeriod = true } label: { Text("Start a new period").frame(maxWidth: .infinity) }
                    .secondaryButton().controlSize(.large).buttonRow(look)
                    .disabled(now.entries.isEmpty)
                    .confirmationDialog("Start a new period?", isPresented: $asksPeriod, titleVisibility: .visible) {
                        Button("Start a new period") {
                            RaidStore.update { $0.reset(at: Date()) }
                            FrameSink.note(RaidLog.resetLine)
                        }
                    } message: {
                        Text("The count starts again from 0. The raids so far are kept under Earlier periods.")
                    }
            } header: {
                Heading("This period")
            }
        }
        if spans.count > 1 {
            Section {
                ForEach(spans.dropFirst(), id: \.end) { span in
                    DisclosureGroup { rows(span) } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(verbatim: Self.dates(span.start ?? span.entries[0].date, span.end ?? .now))
                                Text(verbatim: Self.count(span.entries)).lookFont(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(RaidLog.orns(span.entries), format: .number).foregroundStyle(.secondary).monospacedDigit()
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            } header: {
                Heading("Earlier periods")
            }
        }
    }

    private func rows(_ span: RaidLog.Span) -> some View {
        ForEach(span.entries.reversed()) { RaidRow(raid: $0, dated: true) }
    }

    // MARK: Both

    private func sum(_ entries: [RaidLog.Entry], _ detail: Text) -> some View {
        VStack(spacing: 4) {
            Text("\(RaidLog.orns(entries).formatted()) orns").lookFont(.title2).monospacedDigit()
            detail.lookFont(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        .accessibilityElement(children: .combine)
    }

    private static func count(_ entries: [RaidLog.Entry]) -> String { String(localized: "\(entries.count) raids") }

    private static func dates(_ start: Date, _ end: Date) -> String {
        (start..<max(start, end)).formatted(.interval.day().month(.abbreviated).year())
    }
}

/// A raid with the player's own part of its cost. A swipe marks it as Duo or Alone, or removes it.
private struct RaidRow: View {
    let raid: RaidLog.Entry
    /// Whether the row says which day, for a list that is not parted by day.
    let dated: Bool

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(verbatim: raid.name)
                Text(verbatim: detail).lookFont(.footnote).foregroundStyle(.secondary)
            }
            Spacer()
            Text(raid.share, format: .number).foregroundStyle(.secondary).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
        .swipeActions(edge: .leading) {
            Button(raid.duo ? "Alone" : "Duo") { RaidStore.mark(raid.id, duo: !raid.duo) }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button("Remove", role: .destructive) {
                RaidStore.update { $0.remove(raid.id) }
                FrameSink.note(RaidLog.removedLine(raid))
            }
        }
    }

    private var detail: String {
        [raid.date.formatted(date: dated ? .abbreviated : .omitted, time: .shortened),
         raid.berserk ? String(localized: "berserk") : nil,
         raid.duo ? String(localized: "Duo, \(raid.cost.formatted()) in all") : nil].compactMap { $0 }.joined(separator: " · ")
    }
}
