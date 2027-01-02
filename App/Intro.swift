import GogglesCore
import SwiftUI
import UserNotifications

/// Whether the introduction is due, kept in the app's Documents folder. It is not part of the export.
enum IntroStore {
    private static let file = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent(IntroFile.name)

    static var isDue: Bool { IntroFile.lastOpened(at: file) == nil }

    /// This version has been opened and the introduction seen. If it cannot be saved, the introduction is shown again.
    static func seen() {
        do { try IntroFile.write(BuildInfo.version, at: file) } catch { FrameSink.note("intro: not saved, \(FrameSink.code(error))") }
    }
}

/// What the app does and how to start, on one sheet: the first time the app is opened, and from About.
struct IntroView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.look) private var look
    /// Whether iOS has yet to ask about notifications, which it does once the sheet is closed.
    @State private var asks = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    VStack(spacing: 8) {
                        AppLogo()
                        // Its own width, so that the name stands in the middle.
                        AppName().fixedSize()
                    }
                    .frame(maxWidth: .infinity)
                    // Air between the name and the first paragraph.
                    .padding(.bottom, 10)
                    Text("Goggles reads Orna from your screen and tells you how good your items are. It also keeps your player record.")
                    let steps: [LocalizedStringKey] = (asks ? ["Allow notifications when the phone asks. The results are shown on top of the game."] : [])
                        + ["Tap Start capture and share the screen.", "Open an item in Orna. The game must be in English."]
                    ForEach(steps.indices, id: \.self) { index in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(verbatim: "\(index + 1).").frame(minWidth: 24)
                            Text(steps[index])
                        }
                        .lookFont(.subheadline)
                        .accessibilityElement(children: .combine)
                    }
                    Divider()
                    point(symbol: "keyboard", "Keyboard", "The Goggles keyboard types the name for you. Add it in Settings › General › Keyboard › Keyboards.")
                    point(symbol: "photo.on.rectangle", "Screenshots", "Scan screenshots reads pictures you choose, without sharing the screen.")
                    // Left out for a player who has turned one of them on: the words would not be true.
                    if !Part.kingdom.isOn() && !RaidLog.isOn() {
                        point(symbol: "gearshape", "More to scan", "Kingdom war and raids are off. Turn them on behind the gear, under Sections.")
                    }
                    Text("Everything is processed and stored on your phone. Nothing is sent to me.")
                        .lookFont(.footnote).foregroundStyle(Look.quiet)
                }
                .padding(.horizontal, 16).padding(.top, 20).padding(.bottom, 8)
            }
            // Under the text and outside what scrolls, so that it is in reach at any text size.
            Button { dismiss() } label: { Text("Got it").frame(maxWidth: .infinity) }
                .prominentButton().controlSize(.large)
                .padding(.horizontal, 16).padding(.vertical, 8)
        }
        .presentationDragIndicator(.visible)
        .task { asks = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .notDetermined }
    }

    private func point(symbol: String, _ title: LocalizedStringKey, _ words: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol).foregroundStyle(.tint).frame(minWidth: 24).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).bold()
                Text(words)
            }
            .lookFont(.subheadline)
        }
        .accessibilityElement(children: .combine)
    }
}
