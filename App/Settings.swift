import SwiftUI

/// What is set once and seldom changed, behind the gear: the keyboard, the place, the data and the diagnostics.
struct SettingsView: View {
    @ObservedObject var capture: Capture
    @AppStorage(Place.key) private var savePlace = false
    @State private var importing = false
    @State private var message = ""
    @State private var messageFailed = false
    @Environment(\.openURL) private var openURL
    @AppStorage(Appearance.key) private var appearance = Appearance.game

    var body: some View {
        ThemedForm {
            Section {
                Picker("Appearance", selection: $appearance) {
                    Text("Game").tag(Appearance.game)
                    Text("System").tag(Appearance.system)
                }
            }
            // The app follows the phone's language; iOS Settings is where it is chosen, for this app alone too.
            Section {
                Button("Language") {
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
                    .onChange(of: savePlace) { Place.shared.refresh() }
            } header: {
                Heading("Player record")
            } footer: {
                Text("A regional rank is for a region of the map, by a community guide a square of ten degrees around your origin town. With this on, each measurement keeps where the phone was when the capture started, to about a kilometre, and the chart draws each square as a line of its own. Away from your origin town the square may be the wrong one. The place stays on this phone and in the files you export.").footerFont()
            }
            Section {
                ShareLink("Export all data", item: Backup.current, preview: SharePreview("Orna Goggles data"))
                Button("Import data") { importing = true }
                    // A file that could not be read, or was read in part, is felt as a failure.
                    .sensoryFeedback(trigger: message) { _, new in new.isEmpty ? nil : messageFailed ? .error : .success }
                if !message.isEmpty { Text(message).lookFont(.footnote) }
            } header: {
                Heading("Data")
            } footer: {
                Text("The export holds the record, the name template, the keyboard settings and the calibration. Import takes such a file, or a list of ranks with the lines Date;Global;Regional;Competitive.").footerFont()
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
            guard let data = try? Data(contentsOf: url) else { return (message, messageFailed) = (String(localized: "The file could not be read."), true) }
            let before = capture.rank.measurements.count
            if let backup = try? JSONDecoder().decode(Backup.self, from: data) {
                backup.restore()
                capture.rank = RankStore.load()
                (message, messageFailed) = (String(localized: "Settings restored, \(capture.rank.measurements.count - before) days added."), false)
            } else {
                var unread: [String] = []
                capture.rank = RankStore.update { unread = $0.importCSV(String(decoding: data, as: UTF8.self)) }
                messageFailed = !unread.isEmpty
                message = String(localized: "\(capture.rank.measurements.count - before) days added.") + " "
                    + String(localized: "\(unread.count) lines not read.")
                    + (unread.isEmpty ? "" : " " + String(localized: "First: \(unread[0])"))
            }
        }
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
