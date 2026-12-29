import GogglesCore
import SwiftUI

/// What is set once and seldom changed, behind the gear: the keyboard, the place, the war tables, the data and the diagnostics.
struct SettingsView: View {
    @ObservedObject var capture: Capture
    @AppStorage(Place.key) private var savePlace = false
    @AppStorage(WarLog.Entry.Table.csv.key) private var tableAsFile = WarLog.Entry.Table.csv.asFileByDefault
    @AppStorage(WarLog.Entry.Table.markdown.key) private var markdownAsFile = WarLog.Entry.Table.markdown.asFileByDefault
    @State private var importing = false
    @State private var message = ""
    @State private var messageFailed = false
    /// Counts the imports done, so that each is felt, also one with the same words as the last.
    @State private var imports = 0
    /// A file that waits for the player to say that what it would replace may go.
    @State private var asked: (file: Import, losses: [String])?
    @Environment(\.openURL) private var openURL
    @AppStorage(Appearance.key) private var appearance = Appearance.game

    var body: some View {
        ThemedForm {
            Section {
                Picker("Appearance", selection: $appearance) {
                    Text("Game").tag(Appearance.game)
                    Text("System").tag(Appearance.system)
                }
                .onChange(of: appearance) { FrameSink.note("setting appearance: \(appearance)") }
            }
            // The app follows the phone's language; iOS Settings is where it is chosen, for this app alone too.
            Section {
                Button("Language") {
                    FrameSink.note("language: iOS Settings opened")
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            } footer: {
                Text("The language is chosen on this app's page in iOS Settings. If there is no Language row there, first add the language under Settings › General › Language & Region.").footerFont()
            }
            Section {
                NavigationLink("Keyboard") { KeyboardSettings() }
            } footer: {
                Text("Enable the keyboard under Settings › General › Keyboard › Keyboards.").footerFont()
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
                        FrameSink.note("record: region set on \(unplaced) measurements")
                    }
                }
            } header: {
                Heading("Player record")
            } footer: {
                Text("A regional rank is for a region of the map, by a community guide a square of ten degrees around your origin town. With this on, each measurement keeps where the phone was when the capture started, to about a kilometre, and the chart draws each square as a line of its own. Away from your origin town the square may be the wrong one. The place stays on this phone and in the files you export.").footerFont()
            }
            Section {
                Toggle("Share the CSV as a file", isOn: $tableAsFile)
                    .onChange(of: tableAsFile) { FrameSink.note("setting share the CSV as a file: \(tableAsFile ? "on" : "off")") }
                Toggle("Share the Markdown table as a file", isOn: $markdownAsFile)
                    .onChange(of: markdownAsFile) { FrameSink.note("setting share the Markdown table as a file: \(markdownAsFile ? "on" : "off")") }
            } header: {
                Heading("Kingdom war")
            } footer: {
                Text("Turn on to share as a file; it cannot be copied directly. Turn off to share as plain text.").footerFont()
            }
            Section {
                ShareLink("Export all data", item: Backup.current, preview: SharePreview("Orna Goggles data"))
                Button("Import data") { importing = true }
                    // A file that could not be read, or was read in part, is felt as a failure.
                    .sensoryFeedback(trigger: imports) { _, _ in messageFailed ? .error : .success }
                if !message.isEmpty { Text(message).lookFont(.footnote) }
            } header: {
                Heading("Data")
            } footer: {
                Text("The export holds the record, the wars, the wishlists, the name template, the keyboard settings and the calibration. Import takes such a file, or a list of ranks with the lines Date;Global;Regional;Competitive.").footerFont()
            }
            Section {
                NavigationLink("Diagnostics") { DiagnosticsPage(capture: capture) }
            }
        }
        .themedTitle("Settings")
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .commaSeparatedText, .plainText]) { result in
            guard let url = try? result.get() else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else {
                FrameSink.note("import: the file could not be read")
                (message, messageFailed) = (String(localized: "The file could not be read."), true)
                imports += 1
                return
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

    private func take(_ file: Import) {
        let before = capture.rank.measurements.count
        file.run()
        capture.rank = RankStore.load()
        capture.wars = WarStore.load()
        let added = capture.rank.measurements.count - before
        FrameSink.note("import done: \(added) days added")
        if file.backup != nil {
            (message, messageFailed) = (String(localized: "Settings restored, \(added) days added."), false)
        } else {
            messageFailed = !file.unread.isEmpty
            message = String(localized: "\(added) days added.") + " "
                + String(localized: "\(file.unread.count) lines not read.")
                + (file.unread.isEmpty ? "" : " " + String(localized: "First: \(file.unread[0])"))
        }
        imports += 1
    }
}

/// What the reader is doing, for when something goes wrong: nothing here is needed to use the app.
struct DiagnosticsPage: View {
    @ObservedObject var capture: Capture
    @AppStorage(FrameSink.diagnosticsKey) private var saveDiagnostics = false

    var body: some View {
        ThemedForm {
            Section {
                Toggle("Save diagnostics", isOn: $saveDiagnostics)
                    .onChange(of: saveDiagnostics) { FrameSink.note("setting save diagnostics: \(saveDiagnostics ? "on" : "off")") }
            } footer: {
                Text("Writes all text on screen, from any app, and the latest frames to the app's Documents folder while capture runs.")
                    .footerFont()
            }
            Section {
                LabeledContent("Status", value: capture.status)
                LabeledContent("Notifications", value: capture.notifications)
                LabeledContent("Frames", value: "\(capture.frames)").monospacedDigit()
                LabeledContent("Last item", value: capture.lastItem)
            } header: {
                Heading("Now")
            }
            Section {
                Text(verbatim: BuildInfo.identity).font(.footnote.monospaced()).textSelection(.enabled)
            } header: {
                Heading("Build")
            }
            Section {
                Text(capture.seen).font(.footnote.monospaced())
            } header: {
                Heading("Text last read")
            }
        }
        // The title is inside the terminal, so that it is drawn as the rest of it.
        .themedTitle("Diagnostics")
        .terminalPage()
    }
}
