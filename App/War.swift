import GogglesCore
import PhotosUI
import SwiftUI

/// The wars read, kept in a file like the player record.
enum WarStore {
    private static let lock = NSLock()
    private static let file = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("wars.json")

    static func load() -> WarLog {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(WarLog.self, from: $0) } ?? WarLog()
    }

    /// Where the kingdom keeps its wars on the web, as the player has typed it. Empty until then.
    static let trackerKey = "warTracker"

    /// Fetches the page of the kingdom's war tracker and takes in its rosters. Throws when the page cannot
    /// be fetched, and returns nil when it holds no rosters. The app reaches the network for nothing else.
    static func learn(from address: String) async throws -> WarLog? {
        let typed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: typed.contains("://") ? typed : "https://" + typed), url.scheme == "https" else { throw URLError(.badURL) }
        let (data, _) = try await URLSession.shared.data(from: url)
        guard let rosters = WarLog.rosters(inTracker: String(decoding: data, as: UTF8.self)) else { return nil }
        return update { $0.learn(rosters) }
    }

    /// Frames are read on one queue and files are imported on another, so a change reads and writes the file in one go.
    @discardableResult
    static func update(_ change: (inout WarLog) -> Void) -> WarLog {
        lock.lock()
        defer { lock.unlock() }
        var log = load()
        let before = log
        change(&log)
        if log != before { try? JSONEncoder().encode(log).write(to: file, options: .atomic) }
        return log
    }
}

/// A war as it is shared. A ShareLink runs no code of the app's, so the line is written as the content is handed over.
private struct SharedPicture: Transferable {
    let file: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .png) {
            FrameSink.note("war share as a picture")
            return SentTransferredFile($0.file)
        }
    }
}

private struct SharedTable: Transferable {
    let csv: String

    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation { (table: SharedTable) -> String in
            FrameSink.note("war share as a table")
            return table.csv
        }
    }
}

/// The kingdom's wars: the pairs of the one chosen with their results, and a picture of them to share.
struct WarView: View {
    @ObservedObject var capture: Capture
    @State private var chosen: UUID?
    @State private var asksRemoval = false
    /// The list in view, Attack until the player chooses.
    @State private var shown: War.List? = .attack
    @State private var screenshots: [PhotosPickerItem] = []
    /// The name being corrected, as it stands, and what the player has typed for it.
    @State private var correcting: String?
    @State private var spelling = ""
    @Environment(\.look) private var look

    /// The lists as the game names them, and last the pairs whose list is not known.
    static let lists: [War.List?] = [.attack, .defence, nil]

    static func title(_ list: War.List?) -> String {
        switch list {
        case .attack: "Attack"
        case .defence: "Defense"
        case nil: String(localized: "List not known")
        }
    }

    static func result(_ war: War) -> String {
        switch war.outcome {
        case "VICTORY": String(localized: "Victory")
        case "DEFEAT": String(localized: "Defeat")
        case "DRAW": String(localized: "Draw")
        default: String(localized: "Not decided when read")
        }
    }

    /// The attacks each kingdom has won, which is what the page counts at its top.
    static func score(_ war: War) -> String {
        let lines = war.lines
        return "\(lines.filter { $0.list == .attack && $0.won == true }.count) – \(lines.filter { $0.list == .defence && $0.won == false }.count)"
    }

    private func correct(_ name: String) {
        spelling = name
        correcting = name
    }

    /// The picture of a war, and a file of it to share: shared as a bare picture it has no name, and is saved under a hidden one.
    @MainActor private func picture(_ entry: WarLog.Entry) -> (image: Image, file: URL) {
        let renderer = ImageRenderer(content: WarCard(entry: entry))
        renderer.scale = 3
        let image = renderer.uiImage ?? UIImage()
        let name = ["War", entry.day, entry.war.theirs ?? ""].joined(separator: " ").filter { $0.isLetter || $0.isNumber || " -".contains($0) }.trimmingCharacters(in: .whitespaces)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(name + ".png")
        try? image.pngData()?.write(to: file, options: .atomic)
        return (Image(uiImage: image), file)
    }

    var body: some View {
        let entry = capture.wars.wars.first { $0.id == chosen } ?? capture.wars.wars.last
        List {
            if let entry {
                let lines = entry.war.lines
                Section {
                    if capture.wars.wars.count > 1 {
                        Picker("War", selection: Binding(get: { entry.id }, set: { chosen = $0 })) {
                            ForEach(capture.wars.wars.reversed()) { war in
                                Text(verbatim: "\(war.war.theirs ?? "?") · \(war.day)").tag(war.id)
                            }
                        }
                    }
                    if let ours = entry.war.ours { LabeledContent("Kingdom", value: ours).onTapGesture { correct(ours) } }
                    LabeledContent("Against", value: entry.war.theirs ?? "?").onTapGesture { entry.war.theirs.map(correct) }
                    LabeledContent("Read", value: entry.day)
                    LabeledContent("Result", value: Self.result(entry.war))
                    LabeledContent("Attacks won", value: Self.score(entry.war))
                } header: {
                    Heading("War")
                }
                // One list at a time, as in the game: both under each other is a long page.
                let lists = Self.lists.filter { list in lines.contains { $0.list == list } }
                let list = lists.contains(shown) ? shown : lists.first ?? nil
                Section {
                    if lists.count > 1 {
                        Picker("List", selection: Binding(get: { list }, set: { shown = $0 })) {
                            ForEach(lists, id: \.self) { Text(LocalizedStringKey(Self.title($0))).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                    ForEach(Array(lines.filter { $0.list == list }.enumerated()), id: \.offset) { WarRow(line: $0.element, correct: correct) }
                } header: {
                    Heading(LocalizedStringKey(Self.title(list)))
                }
                Section {
                    let picture = picture(entry)
                    ShareLink(item: SharedPicture(file: picture.file), preview: SharePreview(Text(verbatim: "\(entry.war.ours ?? "?") – \(entry.war.theirs ?? "?")"), image: picture.image)) {
                        Text("Share as a picture").frame(maxWidth: .infinity)
                    }
                    .prominentButton().controlSize(.large).buttonRow(look)
                    ShareLink(item: SharedTable(csv: entry.csv), preview: SharePreview(Text(verbatim: "\(entry.war.ours ?? "?") – \(entry.war.theirs ?? "?")"))) { Text("Share as a table").frame(maxWidth: .infinity) }
                        .secondaryButton().controlSize(.large).buttonRow(look)
                } footer: {
                    Text("A pair is read when both names are in view. Open both Attack and Defense in the game and scroll each list to its end. Tap a name that was misread to correct it: the app keeps your spelling and uses it when the name is read again.")
                        .footerFont()
                }
            } else {
                Text("Nothing read yet. Start a capture and open the War page of your kingdom in the game, or read screenshots of it. Open both Attack and Defense and scroll each list to its end.")
            }
            Section {
                PhotosPicker(selection: $screenshots, matching: .images) {
                    Text("Read screenshots").frame(maxWidth: .infinity)
                }
                .secondaryButton().controlSize(.large).buttonRow(look)
                .onChange(of: screenshots) { _, chosen in
                    guard !chosen.isEmpty else { return }
                    FrameSink.note("war page: \(chosen.count) screenshots chosen")
                    Task {
                        await capture.read(screenshots: chosen)
                        screenshots = []
                    }
                }
            } header: {
                Heading("Add")
            }
            Section {
                NavigationLink("Names") { TrackerNamesPage(capture: capture) }
            }
            if let entry {
                Section {
                    // A war that is read is only cleared to be read again; either way what was read of it goes.
                    Button(entry.isRead ? "Read again from the start" : "Remove this war", role: .destructive) { asksRemoval = true }
                        .secondaryButton().controlSize(.large).buttonRow(look)
                        .confirmationDialog(entry.isRead ? "Read this war again from the start?" : "Remove this war?", isPresented: $asksRemoval, titleVisibility: .visible) {
                            Button(entry.isRead ? "Clear" : "Remove", role: .destructive) {
                                capture.wars = WarStore.update { $0.remove(entry.id) }
                                FrameSink.note("war removed")
                                chosen = nil
                            }
                        } message: {
                            Text("What was read of it is deleted from this phone.")
                        }
                }
            }
        }
        .onChange(of: NoticeActions.shared.readAgain, initial: true) { _, war in
            guard let war else { return }
            NoticeActions.shared.readAgain = nil
            // The war may have been cleared since its notice was sent.
            guard capture.wars.wars.contains(where: { $0.id == war }) else { return }
            (chosen, asksRemoval) = (war, true)
        }
        .themedPage()
        // Scrolling the page puts the keyboard away; nothing else on the page does.
        .scrollDismissesKeyboard(.immediately)
        .themedTitle("Kingdom war")
        .alert("Correct the name", isPresented: Binding(get: { correcting != nil }, set: { if !$0 { correcting = nil } }), presenting: correcting) { read in
            TextField("Name", text: $spelling).autocorrectionDisabled().textInputAutocapitalization(.never)
            Button("Save") {
                capture.wars = WarStore.update { $0.correct(read, to: spelling) }
                FrameSink.note("war name correction saved")
            }
            Button("Cancel", role: .cancel) {}
        } message: { read in
            Text("Read as \(read). Your spelling is kept, and used when the name is read again.")
        }
    }
}

/// The kingdom's war tracker, where the names are spelt right: typed once and seldom used, so behind a link.
struct TrackerNamesPage: View {
    @ObservedObject var capture: Capture
    @AppStorage(WarStore.trackerKey) private var tracker = ""
    @State private var fetching = false
    @FocusState private var typingAddress: Bool
    @Environment(\.look) private var look

    var body: some View {
        ThemedForm {
            Section {
                TextField("Address of the kingdom's war tracker", text: $tracker)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                    .focused($typingAddress)
                    // What is typed gets one line when it is over, not one for each letter.
                    .onChange(of: tracker) { if !typingAddress { FrameSink.note("setting war tracker address changed") } }
                    .noteEdit("setting war tracker address changed", of: tracker, editing: typingAddress)
                Button {
                    fetching = true
                    Task {
                        do {
                            if let log = try await WarStore.learn(from: tracker) {
                                capture.wars = log
                                FrameSink.note("fetch names: \(log.rosters.values.joined().count) names of \(log.rosters.count) kingdoms")
                                Notices.shared.show(Notice(String(localized: "\(log.rosters.values.joined().count) names of \(log.rosters.count) kingdoms are known.")))
                            } else {
                                FrameSink.note("fetch names: no names on the page")
                                Notices.shared.show(Notice(String(localized: "No names were found on that page."), failed: true))
                            }
                        } catch {
                            // The domain and code only: the description could name the address.
                            FrameSink.note("fetch names failed: \((error as NSError).domain) \((error as NSError).code)")
                            Notices.shared.show(Notice(String(localized: "The page could not be fetched."), failed: true))
                        }
                        fetching = false
                    }
                } label: {
                    Text("Fetch names").frame(maxWidth: .infinity)
                }
                .secondaryButton().controlSize(.large).buttonRow(look)
                .disabled(fetching || tracker.trimmingCharacters(in: .whitespaces).isEmpty)
            } header: {
                Heading("Names")
            } footer: {
                Text("A kingdom that keeps its wars on a web page has the names spelt right there. The app fetches that page when you tap the button, and at no other time, and spells the kingdoms and players by it. A name you have corrected yourself stays as you wrote it.")
                    .footerFont()
            }
        }
        .themedTitle("Names")
    }
}

private extension View {
    /// A button that is a row of its own in a list: a card gives it its margin; without cards the row has to.
    func buttonRow(_ look: Look) -> some View {
        listRowInsets(look == .system ? EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0) : EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}

/// One pair: the kingdom's own player, how it went, and the other player. The loser is dimmed, as in the game.
struct WarRow: View {
    let line: War.Line
    /// Called with the name the player tapped, where names can be corrected.
    var correct: ((String) -> Void)?

    var body: some View {
        HStack(spacing: 8) {
            Text(verbatim: line.own).opacity(line.won == false ? 0.45 : 1).frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle()).onTapGesture { correct?(line.own) }
            Group {
                switch line.won {
                case true: Text("Won").foregroundStyle(.green)
                case false: Text("Lost").foregroundStyle(.red)
                default: Text(line.fought ? "Fought" : "No action").foregroundStyle(.gray)
                }
            }
            .font(.caption.bold())
            Text(verbatim: line.foe).opacity(line.won == true ? 0.45 : 1).multilineTextAlignment(.trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .contentShape(Rectangle()).onTapGesture { correct?(line.foe) }
        }
    }
}

/// The war as one picture to share: who it was against, how it went, and every pair of both lists.
struct WarCard: View {
    let entry: WarLog.Entry

    var body: some View {
        let lines = entry.war.lines
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: "\(entry.war.ours ?? "?") – \(entry.war.theirs ?? "?")").font(.title3.bold())
            Text(verbatim: "\(entry.day) · \(WarView.result(entry.war)) · \(WarView.score(entry.war))").font(.subheadline).foregroundStyle(.gray)
            ForEach(WarView.lists.filter { list in lines.contains { $0.list == list } }, id: \.self) { list in
                Text(verbatim: WarView.title(list)).font(.headline).padding(.top, 8)
                ForEach(Array(lines.filter { $0.list == list }.enumerated()), id: \.offset) { WarRow(line: $0.element).font(.footnote) }
            }
        }
        .padding(20)
        .frame(width: 440, alignment: .leading)
        .foregroundStyle(.white)
        .background(.black)
    }
}
