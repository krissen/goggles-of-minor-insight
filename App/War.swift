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

/// The kingdom's wars: the pairs of the one chosen with their results, and a picture of them to share.
struct WarView: View {
    @ObservedObject var capture: Capture
    @State private var chosen: UUID?
    @State private var asksRemoval = false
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

    @MainActor private func picture(_ entry: WarLog.Entry) -> Image {
        let renderer = ImageRenderer(content: WarCard(entry: entry))
        renderer.scale = 3
        return Image(uiImage: renderer.uiImage ?? UIImage())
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
                ForEach(Self.lists.filter { list in lines.contains { $0.list == list } }, id: \.self) { list in
                    Section {
                        ForEach(Array(lines.filter { $0.list == list }.enumerated()), id: \.offset) { WarRow(line: $0.element, correct: correct) }
                    } header: {
                        Heading(LocalizedStringKey(Self.title(list)))
                    }
                }
                Section {
                    let picture = picture(entry)
                    ShareLink(item: picture, preview: SharePreview(Text(verbatim: "\(entry.war.ours ?? "?") – \(entry.war.theirs ?? "?")"), image: picture)) {
                        Text("Share as a picture").frame(maxWidth: .infinity)
                    }
                    .prominentButton().controlSize(.large).buttonRow(look)
                    ShareLink(item: entry.csv) { Text("Share as a table").frame(maxWidth: .infinity) }
                        .secondaryButton().controlSize(.large).buttonRow(look)
                } footer: {
                    Text("A pair is read when both names are in view. Open both Attack and Defense in the game and scroll each list to its end. Tap a name that was misread to correct it: the app keeps your spelling and uses it when the name is read again.")
                        .footerFont()
                }
            } else {
                Text("Nothing read yet. Start a capture and open the War page of your kingdom in the game, or read screenshots of it. Open both Attack and Defense and scroll each list to its end.")
            }
            Section {
                PhotosPicker(selection: $screenshots, matching: .screenshots) {
                    Text("Read screenshots").frame(maxWidth: .infinity)
                }
                .secondaryButton().controlSize(.large).buttonRow(look)
                .onChange(of: screenshots) { _, chosen in
                    guard !chosen.isEmpty else { return }
                    Task {
                        await capture.read(screenshots: chosen)
                        screenshots = []
                    }
                }
                if let entry {
                    Button("Remove this war", role: .destructive) { asksRemoval = true }
                        .secondaryButton().controlSize(.large).buttonRow(look)
                        .confirmationDialog("Remove this war?", isPresented: $asksRemoval, titleVisibility: .visible) {
                            Button("Remove", role: .destructive) {
                                capture.wars = WarStore.update { $0.remove(entry.id) }
                                chosen = nil
                            }
                        } message: {
                            Text("What was read of it is deleted from this phone.")
                        }
                }
            }
        }
        .themedPage()
        .themedTitle("Kingdom war")
        .alert("Correct the name", isPresented: Binding(get: { correcting != nil }, set: { if !$0 { correcting = nil } }), presenting: correcting) { read in
            TextField("Name", text: $spelling).autocorrectionDisabled().textInputAutocapitalization(.never)
            Button("Save") { capture.wars = WarStore.update { $0.correct(read, to: spelling) } }
            Button("Cancel", role: .cancel) {}
        } message: { read in
            Text("Read as \(read). Your spelling is kept, and used when the name is read again.")
        }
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
