import GogglesCore
import SwiftUI

/// What is set once and seldom changed, behind the gear: the keyboard, the place, the war tables, the data and the diagnostics.
struct SettingsView: View {
    @ObservedObject var capture: Capture
    @AppStorage(Place.key) private var savePlace = false
    @AppStorage(WarLog.Entry.Table.csv.key) private var tableAsFile = WarLog.Entry.Table.csv.asFileByDefault
    @AppStorage(WarLog.Entry.Table.markdown.key) private var markdownAsFile = WarLog.Entry.Table.markdown.asFileByDefault
    @State private var importing = false
    @State private var unreadable: [KeptKind] = []
    @State private var asksItems = false
    @AppStorage(Part.inventory.key) private var inventory = Part.inventory.onByDefault
    @AppStorage(Part.record.key) private var record = Part.record.onByDefault
    @AppStorage(Part.kingdom.key) private var kingdom = Part.kingdom.onByDefault
    @AppStorage(RaidLog.key) private var raids = false
    @State private var asksTotal = false
    @AppStorage(RaidLog.duoKey) private var raidsDuo = false
    @AppStorage(RaidLog.Order.dayKey) private var dayOrder = RaidLog.Order.latest
    @AppStorage(RaidLog.Order.spanKey) private var spanOrder = RaidLog.Order.most
    @State private var asksRaids = false
    /// A file that waits for the player to say that what it would replace may go.
    @State private var asked: (file: Import, losses: [String])?
    @Environment(\.openURL) private var openURL
    @AppStorage(Appearance.key) private var appearance = Appearance.game
    @AppStorage(QualityChoice.key) private var qualityChoice = QualityChoice.lowest
    @State private var clearsBeforeInsert = SharedStore.clearsBeforeInsert
    @AppStorage(FrameSink.stopsKey) private var byStops = true
    @AppStorage(FrameSink.stopHoldKey) private var stopHold = StopDetector().hold
    @AppStorage(FrameSink.stopLimitKey) private var stopLimit = StopDetector().limit

    var body: some View {
        ThemedForm {
            Section {
                Toggle("Inventory", isOn: $inventory)
                    .onChange(of: inventory) {
                        // Off, no name goes to the keyboard: the one there now goes too.
                        if !inventory { SharedStore.write(name: "", status: "") }
                        FrameSink.note("setting section inventory: \(inventory ? "on" : "off")")
                    }
                Toggle("Record", isOn: $record)
                    .onChange(of: record) { FrameSink.note("setting section record: \(record ? "on" : "off")") }
                Toggle("Kingdom war", isOn: $kingdom)
                    .onChange(of: kingdom) { FrameSink.note("setting section kingdom: \(kingdom ? "on" : "off")") }
                Toggle("Kingdom raids", isOn: $raids)
                    .onChange(of: raids) { FrameSink.note("setting section raids: \(raids ? "on" : "off")") }
            } header: {
                Heading("Sections")
            } footer: {
                Text("A section that is off is not shown and scans for nothing. Kingdom war and Kingdom raids share the Kingdom tab. What was read before stays on this phone and goes with the export and your backups. With Inventory off, no item is assessed and no name goes to the keyboard.").footerFont()
            }
            Section {
                NavigationLink("Notifications") { NoticeSettings() }
            }
            Section {
                NavigationLink("Keyboard") { KeyboardSettings() }
            } footer: {
                Text("Enable the keyboard under Settings › General › Keyboard › Keyboards.").footerFont()
            }
            Section {
                Picker("Appearance", selection: $appearance) {
                    Text("Game").tag(Appearance.game)
                    Text("System").tag(Appearance.system)
                }
                .onChange(of: appearance) { FrameSink.note("setting appearance: \(appearance)") }
                // The app follows the phone's language; iOS Settings is where it is chosen, for this app alone too.
                Button("Language") {
                    FrameSink.note("language: iOS Settings opened")
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            } footer: {
                Text("The language is chosen on this app's page in iOS Settings. If there is no Language row there, first add the language under Settings › General › Language & Region.").footerFont()
            }
            if inventory {
                Section {
                    Picker("Quality in a range", selection: $qualityChoice) {
                        Text("Lowest").tag(QualityChoice.lowest)
                        Text("Middle").tag(QualityChoice.middle)
                        Text("Highest").tag(QualityChoice.highest)
                        Text("Range").tag(QualityChoice.range)
                    }
                    .onChange(of: qualityChoice) { FrameSink.note("setting quality in a range: \(qualityChoice.rawValue)") }
                    Text("When the stats fit more than one quality, such as 92–94, {quality} writes this value. Wishlists always compare with the lowest.")
                        .lookFont(.footnote).foregroundStyle(.secondary)
                    Toggle("Empty the field before the name is inserted", isOn: $clearsBeforeInsert)
                        .onChange(of: clearsBeforeInsert) {
                            SharedStore.clearsBeforeInsert = clearsBeforeInsert
                            FrameSink.note("setting empty the field before the name: \(clearsBeforeInsert ? "on" : "off")")
                        }
                        .onAppear { clearsBeforeInsert = SharedStore.clearsBeforeInsert }
                } header: {
                    Heading("Name template")
                } footer: {
                    Text("Off, the name is added to what is in the field. On, the key with the name on the keyboard replaces it, and the Clear key is left out to give the name more room.").footerFont()
                }
            }
            if kingdom {
                Section {
                    Toggle("Scan the war stop by stop", isOn: $byStops)
                        .onChange(of: byStops) { FrameSink.note("setting read the war stop by stop: \(byStops ? "on" : "off")") }
                    if byStops {
                        Picker("Still for", selection: $stopHold) {
                            ForEach([0.2, 0.3, 0.5], id: \.self) {
                                Text(Measurement(value: $0, unit: UnitDuration.seconds), format: .measurement(width: .abbreviated, usage: .asProvided)).tag($0)
                            }
                        }
                        .onChange(of: stopHold) { FrameSink.note("setting still for: \(Double(stopHold)) s") }
                        Picker("Stillness limit", selection: $stopLimit) {
                            ForEach([0.003, 0.005, 0.01], id: \.self) { Text($0, format: .percent).tag($0) }
                        }
                        .onChange(of: stopLimit) { FrameSink.note("setting still limit: \(Double(stopLimit))") }
                    }
                    Text("On the War page, scroll a little and pause: each pause is taken as one picture. With a scroll-on signal chosen under Notifications, you are told when the picture is taken.")
                        .lookFont(.footnote).foregroundStyle(.secondary)
                    Toggle("Share the CSV as a file", isOn: $tableAsFile)
                        .onChange(of: tableAsFile) { FrameSink.note("setting share the CSV as a file: \(tableAsFile ? "on" : "off")") }
                    Toggle("Share the Markdown table as a file", isOn: $markdownAsFile)
                        .onChange(of: markdownAsFile) { FrameSink.note("setting share the Markdown table as a file: \(markdownAsFile ? "on" : "off")") }
                } header: {
                    Heading("Kingdom war")
                } footer: {
                    Text("Turn on to share as a file; it cannot be copied directly. Turn off to share as plain text.").footerFont()
                }
            }
            if raids {
                Section {
                    ForEach(RaidLog.Pane.allCases, id: \.self) { RaidViewToggle(pane: $0) }
                    explained("Views on the Raids page.")
                    orderPicker("Order within a day", $dayOrder)
                        .onChange(of: dayOrder) { FrameSink.note("setting raid order in a day: \(dayOrder.rawValue)") }
                    orderPicker("Order in Period and Total", $spanOrder)
                        .onChange(of: spanOrder) { FrameSink.note("setting raid order in period and total: \(spanOrder.rawValue)") }
                    Toggle("New raids as Duo", isOn: $raidsDuo)
                        .onChange(of: raidsDuo) { FrameSink.note("setting new raids as Duo: \(raidsDuo ? "on" : "off")") }
                    explained("Off: a new raid counts as Single, with its whole cost. On: a new raid counts as Duo, with half the cost, as when you share it with another player.")
                    Button("Start the total again") { asksTotal = true }
                        .confirmationDialog("Start the total again?", isPresented: $asksTotal, titleVisibility: .visible) {
                            Button("Start the total again") {
                                RaidStore.update { $0.restartTotal(at: Date(), calendar: .current) }
                                FrameSink.note(RaidLog.totalLine)
                            }
                        } message: {
                            Text("Total counts the raids from today. No raid is removed.")
                        }
                    explained("Total counts the raids from today. No raid is removed.")
                    DestructiveButton("Remove all raids") { asksRaids = true }
                        .confirmationDialog("Remove all raids?", isPresented: $asksRaids, titleVisibility: .visible) {
                            Button("Remove all raids", role: .destructive) {
                                RaidStore.update { $0.removeAll() }
                                FrameSink.note(RaidLog.removedAllLine)
                            }
                        } message: {
                            Text("All raids, the earlier periods and the count in Total are removed. This cannot be undone. Export all data first if you want to keep the raids.")
                        }
                } header: {
                    Heading("Raids")
                }
            }
            Section {
                Toggle("Save place with measurements", isOn: $savePlace)
                    // Turning it off forgets the place already found, so that no later measurement keeps it.
                    .onChange(of: savePlace) {
                        FrameSink.note("setting save place: \(savePlace ? "on" : "off")")
                        Place.shared.refresh()
                    }
                if let region = capture.rank.measurements.last(where: { $0.region != nil })?.region,
                   case let unplaced = capture.rank.measurements.filter({ $0.region == nil }).count, unplaced > 0 {
                    Button("Set \(unplaced) measurements without a region to \(region)") {
                        capture.rank = RankStore.update { $0.placeUnplaced() }
                        FrameSink.note("record: region set on \(Int(unplaced)) measurements")
                    }
                }
            } header: {
                Heading("Player record")
            } footer: {
                Text("A regional rank is for a region of the map, by a community guide a square of ten degrees around your origin town. With this on, each measurement keeps the approximate position of the phone when the capture started, and the chart draws each square as a line of its own. Away from your origin town the square may be the wrong one. The place is kept on this phone, and goes into your backups and the files you export.").footerFont()
            }
            Section {
                ShareLink("Export all data", item: Backup.current, preview: SharePreview("Goggles data"))
                Button("Import data") { importing = true }
            } header: {
                Heading("Data")
            } footer: {
                ForEach(unreadable, id: \.self) { Text(verbatim: $0.lacking).footerFont() }
                Text("The export holds the record and its banner, the wars, the raids, the wishlists, the items read and their counts, the name template, the sections, the notification settings, the keyboard settings and the calibration. Import takes such a file, or a list of ranks with the lines Date;Global;Regional;Competitive.").footerFont()
            }
            Section {
                DestructiveButton("Clear the item list") { asksItems = true }
                    .confirmationDialog("Clear the item list?", isPresented: $asksItems, titleVisibility: .visible) {
                        Button("Clear", role: .destructive) {
                            FrameSink.readItems.update { $0.removeAll() }
                            FrameSink.note(FrameSink.readItems.file.lastReadFailed ? "item list: not cleared, it cannot be read" : "item list: cleared")
                            unreadable = KeptKind.unreadable
                        }
                    } message: {
                        Text("The list of items read is emptied. The counts of how many you have read stay.")
                    }
            }
            Section {
                NavigationLink("Diagnostics") { DiagnosticsPage(capture: capture) }
            }
            Section {
                NavigationLink("About") { AboutView() }
            }
        }
        .onAppear { unreadable = KeptKind.unreadable }
        .themedTitle("Settings")
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .commaSeparatedText, .plainText]) { result in
            guard let url = try? result.get() else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else {
                FrameSink.note("import: the file could not be read")
                return Notices.shared.show(Notice(String(localized: "The file could not be read."), failed: true))
            }
            let file = Import(data)
            let losses = file.losses
            if losses.isEmpty { return take(file) }
            FrameSink.note("import: asks before replacing what is on the phone")
            asked = (file, losses)
        }
        .alert("Replace what is on this phone?", isPresented: Binding(get: { asked != nil }, set: { if !$0 { asked = nil } }), presenting: asked) { asked in
            Button("Replace", role: .destructive) { take(asked.file) }
            Button("Cancel", role: .cancel) { FrameSink.note("import cancelled") }
        } message: { asked in
            Text(verbatim: asked.losses.joined(separator: "\n"))
        }
    }

    private func orderPicker(_ title: LocalizedStringKey, _ selection: Binding<RaidLog.Order>) -> some View {
        Picker(title, selection: selection) {
            Text("Latest first").tag(RaidLog.Order.latest)
            Text("Most raids first").tag(RaidLog.Order.most)
            Text("Most spent first").tag(RaidLog.Order.spent)
            Text("Alphabetical").tag(RaidLog.Order.alphabetical)
        }
    }

    private func explained(_ text: LocalizedStringKey) -> some View {
        Text(text).lookFont(.footnote).foregroundStyle(.secondary)
    }

    private func take(_ file: Import) {
        let before = capture.rank.measurements.count
        file.run()
        clearsBeforeInsert = SharedStore.clearsBeforeInsert
        capture.rank = RankStore.load()
        capture.wars = WarStore.load()
        capture.item = LastItem.load()
        if let item = capture.item { capture.lastItem = item.name }
        Part.adopt(hasWars: !capture.wars.wars.isEmpty)
        capture.banners += 1 // the record page reads the picture again
        let added = capture.rank.measurements.count - before
        FrameSink.note("import done: \(Int(added)) days added")
        let lost = KeptKind.unreadable
        if !lost.isEmpty {
            FrameSink.note("import: not all saved, a saved file cannot be read")
            Notices.shared.show(Notice(lost.map(\.locked).joined(separator: " "), failed: true))
        } else if file.backup != nil {
            Notices.shared.show(Notice(String(localized: "Settings restored, \(added) days added.")))
        } else {
            let message = String(localized: "\(added) days added.") + " "
                + String(localized: "\(file.unread.count) lines not read.")
                + (file.unread.isEmpty ? "" : " " + String(localized: "First: \(file.unread[0])"))
            Notices.shared.show(Notice(message, failed: !file.unread.isEmpty))
        }
    }
}

/// What the reader is doing, for when something goes wrong: nothing here is needed to use the app.
struct DiagnosticsPage: View {
    @ObservedObject var capture: Capture
    @AppStorage(FrameSink.diagnosticsKey) private var saveDiagnostics = false
    @AppStorage(FrameSink.screenTextKey) private var saveScreenText = false
    @AppStorage(TextReading.everyKey) private var timeEvery = false
    @AppStorage(TextReading.cpuKey) private var onCPU = false
    @AppStorage(TextReading.priorityKey) private var userPriority = false
    @AppStorage(TextReading.bufferKey) private var pixelBuffer = false
    @State private var asksRemoval = false
    @State private var removed = false
    @State private var removedScreenText = false
    @State private var hasSaved = false
    @State private var zipping = false
    @State private var exitsOnHang = SharedStore.exitsOnHang
    @Environment(\.look) private var look

    var body: some View {
        ThemedForm {
            Section {
                Toggle("Save diagnostics", isOn: $saveDiagnostics)
                    // The line that says the switch went off is written although it is off.
                    .onChange(of: saveDiagnostics) {
                        SharedStore.diagnostics = saveDiagnostics
                        FrameSink.note("save diagnostics \(saveDiagnostics ? "on, \(BuildInfo.identity)" : "off")", evenWhenOff: true)
                        hasSaved = FrameSink.hasSavedDiagnostics
                    }
                Toggle("Also save the text of the screen", isOn: $saveScreenText)
                    .disabled(!saveDiagnostics)
                    .onChange(of: saveScreenText) {
                        removedScreenText = !saveScreenText
                        if saveScreenText { FrameSink.note("save screen text on") } else { FrameSink.removeScreenText() }
                        hasSaved = FrameSink.hasSavedDiagnostics
                    }
                Toggle("Restart a stuck keyboard (test)", isOn: $exitsOnHang)
                    .onChange(of: exitsOnHang) {
                        SharedStore.exitsOnHang = exitsOnHang
                        FrameSink.note("setting restart a stuck keyboard: \(exitsOnHang ? "on" : "off")")
                    }
                Text("On: a keyboard that starts to close and never finishes ends its own process, so that a new one can start. This tests whether the keyboard then stops coming up empty after a screenshot.").lookFont(.footnote)
                if removedScreenText { Text("The text of the screen and the frames are removed.").lookFont(.footnote) }
                DestructiveButton("Remove the log and the frames") { asksRemoval = true }
                    .confirmationDialog("Remove the log and the frames?", isPresented: $asksRemoval, titleVisibility: .visible) {
                        Button("Remove", role: .destructive) {
                            FrameSink.removeDiagnostics()
                            SharedStore.removeKeyboardLog()
                            removed = true
                            hasSaved = FrameSink.hasSavedDiagnostics
                        }
                    }
                Text("The button does not reach the log the keyboard keeps without Full Access. The keyboard removes it when it is next shown with Save diagnostics off.").lookFont(.footnote)
                if removed { Text("The log and the frames are removed.").lookFont(.footnote) }
                Button {
                    FrameSink.note("share debug log: tapped")
                    zipping = true
                    Task {
                        await ShareDebugLog.run()
                        zipping = false
                    }
                } label: {
                    Text("Share the debug log").frame(maxWidth: .infinity)
                }
                // What most visits to the page are for.
                .prominentButton().controlSize(.large).buttonRow(look)
                .disabled(!hasSaved || zipping)
                Text("The file is not cleaned. It can hold names, chat and notifications from your screen. Look through it before you send it, above all to a public place.").lookFont(.footnote)
                if !hasSaved { Text("Nothing is saved to share. Turn on Save diagnostics first.").lookFont(.footnote) }
            } footer: {
                Text("Diagnostics is the debug log of what the app and its keyboard do, and of every notification as it was worded, with the system's reports of the app's crashes and hangs. The app's log is in its Documents folder. The second switch adds all text on the screen, from any app, also other players' names, and the latest frames; turning it off removes them. The log goes on until you remove it here or delete the app.")
                    .footerFont()
            }
            Section {
                Toggle("Time every reading", isOn: $timeEvery)
                    .onChange(of: timeEvery) { FrameSink.note("setting time every reading: \(timeEvery ? "on" : "off")") }
                Toggle("Read on the processor only", isOn: $onCPU)
                    .onChange(of: onCPU) { FrameSink.note("setting read on the processor: \(onCPU ? "on" : "off")") }
                Toggle("Read at a higher priority", isOn: $userPriority)
                    .onChange(of: userPriority) { FrameSink.note("setting read at a higher priority: \(userPriority ? "on" : "off")") }
                Toggle("Read the frame as captured", isOn: $pixelBuffer)
                    .onChange(of: pixelBuffer) { FrameSink.note("setting read the frame as captured: \(pixelBuffer ? "on" : "off")") }
            } header: {
                Heading("Reading speed")
            } footer: {
                Text("For test runs. Save diagnostics has to be on. A reading that takes over a second is always written to the log; the first switch writes every one. The other three change how the text is read, to compare.").footerFont()
            }
            Section {
                LabeledContent("Status", value: capture.status)
                LabeledContent("Notifications", value: capture.notifications)
                LabeledContent("Frames", value: "\(capture.frames)").monospacedDigit()
                LabeledContent("Last item", value: capture.lastItem)
                VStack(alignment: .leading) {
                    Text("Text last read")
                    Text(capture.seen).font(.footnote.monospaced())
                }
            } header: {
                Heading("Now")
            }
            Section {
                Text(verbatim: BuildInfo.identity).font(.footnote.monospaced()).textSelection(.enabled)
            } header: {
                Heading("Build")
            }
        }
        .onAppear { hasSaved = FrameSink.hasSavedDiagnostics }
        // The title is inside the terminal, so that it is drawn as the rest of it.
        .themedTitle("Diagnostics")
        .terminalPage()
    }
}

/// Whether the Raids page offers one of its views.
private struct RaidViewToggle: View {
    let pane: RaidLog.Pane
    @AppStorage private var on: Bool

    init(pane: RaidLog.Pane) {
        self.pane = pane
        _on = AppStorage(wrappedValue: pane.onByDefault, pane.key)
    }

    var body: some View {
        Toggle(isOn: $on) { RaidsView.name(pane) }
            .onChange(of: on) { FrameSink.note("setting raids view \(pane.rawValue): \(on ? "on" : "off")") }
    }
}
