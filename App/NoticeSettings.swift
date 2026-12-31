import GogglesCore
import SwiftUI
import UIKit
import UserNotifications

/// Which notices are sent, behind the gear and behind the app's own link in iOS's notification settings. A part that
/// is off has no rows. What is turned off here is decided where the notice would be sent.
struct NoticeSettings: View {
    @AppStorage(Part.inventory.key) private var inventory = Part.inventory.onByDefault
    @AppStorage(Part.record.key) private var record = Part.record.onByDefault
    @AppStorage(Part.kingdom.key) private var kingdom = Part.kingdom.onByDefault
    @AppStorage(NoticeChoice.war.key) private var war = true
    @AppStorage(NoticeChoice.warRead.key) private var warRead = true
    @AppStorage(NoticeKind.warReadVibrationKey) private var warReadVibration = false
    @AppStorage(FrameSink.stopsKey) private var byStops = true
    @AppStorage(FrameSink.stopSignalKey) private var stopSignal = StopSignal.standard
    @AppStorage(FrameSink.warQuietKey) private var warQuiet = 3600.0
    /// Whether iOS lets none of the app's notices through.
    @State private var refused = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    var body: some View {
        ThemedForm {
            if refused {
                Section {
                    Text("Notices are off in iOS")
                    Button("Open iOS Settings") {
                        FrameSink.note("notices: iOS Settings opened")
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                    }
                }
            }
            if inventory {
                Section {
                    NoticeSwitch(.item, "Item notice", "Off: no notice; the name still goes to the keyboard. On: a notice for each item.")
                } header: {
                    Heading("Items")
                }
            }
            if record {
                Section {
                    NoticeSwitch(.record, "Record notice", "Off: no notice of the ranks or the record; both are still saved. On: a notice when the ranks are read and when the record is saved.")
                } header: {
                    Heading("Player record")
                }
            }
            if kingdom {
                Section {
                    NoticeSwitch(.war, "War notices", "Off: no notice or stop signal from the war. On: the ones chosen below.")
                    if war {
                        NoticeSwitch(.warStart, "The scan starts", "Off: no notice. On: a notice when the war page is seen.")
                        NoticeSwitch(.warList, "A list is read", "Off: no notice. On: a notice that Attack or Defense is read.")
                        NoticeSwitch(.warRead, "The war is read", "Off: no notice. On: a notice when both lists are complete.")
                        if warRead {
                            Explained("Off: only the notice. On: the phone also vibrates three times when both lists are complete.") {
                                Toggle("Vibrate when the war is read", isOn: $warReadVibration)
                                    .onChange(of: warReadVibration) { FrameSink.note("setting vibrate when the war is read: \(warReadVibration ? "on" : "off")") }
                            }
                        }
                        NoticeSwitch(.warAgain, "War already read", "Off: no notice. On: a notice at once that the war is read, then of new outcomes or that nothing is new.")
                        Picker("Repeat “nothing new” after", selection: $warQuiet) {
                            Text("Every look").tag(0.0)
                            ForEach([900, 3600, 14400], id: \.self) {
                                Text(Duration.seconds($0), format: .units(allowed: [.hours, .minutes], width: .abbreviated)).tag(Double($0))
                            }
                        }
                        .onChange(of: warQuiet) { FrameSink.note("setting nothing new said again after: \(Int(warQuiet)) s") }
                        if byStops {
                            NavigationLink { StopSettings() } label: { LabeledContent("Stops") { Text(stopSignal.title) } }
                        }
                    }
                } header: {
                    Heading("Kingdom war")
                }
            }
            Section {
                NoticeSwitch(.captureStopped, "Capture stopped", "Off: no notice. On: a notice when the system stops the capture.")
            } header: {
                Heading("Capture")
            }
        }
        .themedTitle("Notices")
        // Asked again on the way back from iOS Settings.
        .task(id: scenePhase) { refused = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied }
    }
}

/// A control with what its choices do under it.
private struct Explained<Control: View>: View {
    let help: LocalizedStringKey
    let control: Control

    init(_ help: LocalizedStringKey, @ViewBuilder control: () -> Control) { (self.help, self.control) = (help, control()) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            control
            Text(help).lookFont(.footnote).foregroundStyle(.secondary)
        }
    }
}

private struct NoticeSwitch: View {
    let choice: NoticeChoice
    let title, help: LocalizedStringKey
    @AppStorage private var on: Bool

    init(_ choice: NoticeChoice, _ title: LocalizedStringKey, _ help: LocalizedStringKey) {
        (self.choice, self.title, self.help) = (choice, title, help)
        _on = AppStorage(wrappedValue: true, choice.key)
    }

    var body: some View {
        Explained(help) {
            Toggle(title, isOn: $on)
                .onChange(of: on) { FrameSink.note("setting notices of \(choice.rawValue): \(on ? "on" : "off")") }
        }
    }
}

/// How a stop of the War page is signalled. A row that would change nothing is not shown.
struct StopSettings: View {
    @AppStorage(FrameSink.stopSignalKey) private var stopSignal = StopSignal.standard
    @AppStorage(FrameSink.stopSignalTimeKey) private var time = StopSignalTime.standard
    @AppStorage(FrameSink.stopVibrationKey) private var vibration = StopVibration.standard
    @AppStorage(NoticeKind.stopSignalInReadWarKey) private var inReadWar = true

    var body: some View {
        ThemedForm {
            Section {
                Explained("You feel a vibration at once. A notification comes with a delay.") {
                    Picker("Stop signal", selection: $stopSignal) {
                        ForEach(StopSignal.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .onChange(of: stopSignal) { FrameSink.note("setting stop signal: \(stopSignal)") }
                }
                if stopSignal != .none {
                    Explained("At once: as soon as the picture is taken. When the stop is read: a little later, when the names have been read.") {
                        Picker("The signal comes", selection: $time) {
                            Text("At once").tag(StopSignalTime.atOnce)
                            Text("When the stop is read").tag(StopSignalTime.whenRead)
                        }
                        .onChange(of: time) { FrameSink.note("setting the stop signal comes: \(time == .atOnce ? "at once" : "when read")") }
                    }
                }
                if stopSignal == .vibration {
                    Explained("Once: one vibration. Twice: two vibrations, 0.4 seconds apart.") {
                        Picker("Vibration pattern", selection: $vibration) {
                            Text("Once").tag(StopVibration.once)
                            Text("Twice").tag(StopVibration.twice)
                        }
                        .onChange(of: vibration) { FrameSink.note("setting vibration pattern: \(vibration == .once ? "once" : "twice")") }
                    }
                }
                if stopSignal != .none {
                    Explained("Off: no signal at a stop in a war that is already read. On: a signal at each stop until both lists have been seen again.") {
                        Toggle("Also in a war already read", isOn: $inReadWar)
                            .onChange(of: inReadWar) { FrameSink.note("setting stop signal in a war already read: \(inReadWar ? "on" : "off")") }
                    }
                }
            } footer: {
                Text("With Nothing, no notice about stops is sent, not even that all are read. You are still told when stops were missed and a list has to be scrolled again.").footerFont()
            }
        }
        .themedTitle("Stops")
    }
}

private extension StopSignal {
    var title: LocalizedStringKey {
        switch self {
        case .none: "Nothing"
        case .silent: "Silent notice"
        case .sound: "Notice with sound"
        case .vibration: "Vibration"
        }
    }
}
