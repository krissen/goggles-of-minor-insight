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
    @AppStorage(RaidLog.key) private var raids = false
    @AppStorage(NoticeChoice.item.key) private var itemNotices = true
    @AppStorage(NoticeChoice.record.key) private var recordNotices = true
    @AppStorage(NoticeChoice.war.key) private var war = true
    @AppStorage(NoticeChoice.warRead.key) private var warRead = true
    @AppStorage(NoticeKind.warReadVibrationKey) private var warReadVibration = false
    @AppStorage(FrameSink.stopsKey) private var byStops = true
    @AppStorage(FrameSink.stopSignalKey) private var stopSignal = StopSignal.standard
    @AppStorage(QuietTime.key) private var quiet = QuietTime.standard
    /// Whether iOS lets none of the app's notices through.
    @State private var refused = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    /// The signal at a stop and the three vibrations stand under Kingdom war, and are the items' and the record's too.
    private var others: Bool { inventory && itemNotices || record && recordNotices }

    var body: some View {
        ThemedForm {
            if refused {
                Section {
                    Text("Notifications are off in iOS")
                    Button("Open iOS Settings") {
                        FrameSink.note("notices: iOS Settings opened")
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                    }
                }
            }
            if inventory {
                Section {
                    NoticeSwitch(.item, "Item notifications", "Off: no notifications; the name still goes to the keyboard. On: a notification for each item.")
                } header: {
                    Heading("Items")
                }
            }
            if record {
                Section {
                    NoticeSwitch(.record, "Record notifications", "Off: no notifications of the ranks or the record; both are still saved. On: a notification when the scan starts, when the ranks are read and when the record is saved.")
                } header: {
                    Heading("Player record")
                }
            }
            if kingdom || others {
                Section {
                    if kingdom { NoticeSwitch(.war, "War notifications", "Off: no war notifications or scroll-on signals. On: as chosen below.") }
                    if kingdom, war {
                        NoticeSwitch(.warStart, "The scan starts", "Off: no notifications. On: a notification when the war page is seen.")
                        NoticeSwitch(.warList, "A list is read", "Off: no notifications. On: a notification that Attack or Defense is read.")
                        NoticeSwitch(.warRead, "The war is read", "Off: no notifications. On: a notification when both lists are complete.")
                    }
                    if kingdom && war && warRead || others {
                        Explained("Off: only the notification. On: the phone also vibrates three times when both lists are complete, and when the player record or an adorned item has been read.") {
                            Toggle("Vibrate when the war is read", isOn: $warReadVibration)
                                .onChange(of: warReadVibration) { FrameSink.note("setting vibrate when the war is read: \(warReadVibration ? "on" : "off")") }
                        }
                    }
                    if kingdom, war {
                        NoticeSwitch(.warAgain, "War already read", "Off: no notifications. On: a notification when you open a war already read, and later one about new outcomes or that nothing is new.")
                    }
                    if kingdom && war && byStops || others {
                        NavigationLink { StopSettings() } label: { LabeledContent("Scroll-on signal") { Text(stopSignal.title) } }
                    }
                } header: {
                    Heading("Kingdom war")
                }
            }
            if kingdom && war || record && recordNotices {
                Section {
                    Explained("No notifications or scroll-on signals when you open the same war or the player record again. New outcomes and ranks are still told.") {
                        Picker("Quiet after reading", selection: $quiet) {
                            Text("Off").tag(0.0)
                            ForEach(QuietTime.choices.filter { $0 > 0 }, id: \.self) {
                                Text(Duration.seconds($0), format: .units(allowed: [.hours, .minutes], width: .abbreviated)).tag($0)
                            }
                        }
                        .onChange(of: quiet) { FrameSink.note("setting quiet after reading: \(Int(quiet)) s") }
                    }
                } header: {
                    Heading("War and record")
                }
            }
            if raids {
                Section {
                    NoticeSwitch(.raid, "Raid notifications", "Off: no notifications; raids are still counted. On: a notification for each raid you start.")
                } header: {
                    Heading("Kingdom raids")
                }
            }
            Section {
                NoticeSwitch(.captureStopped, "Capture stopped", "Off: no notifications. On: a notification when the capture stops, unless you stop it in Goggles.")
            } header: {
                Heading("Capture")
            }
        }
        .themedTitle("Notifications")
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

/// How a stop of a scrolled page is signalled. A row that would change nothing is not shown.
struct StopSettings: View {
    @AppStorage(FrameSink.stopSignalKey) private var stopSignal = StopSignal.standard
    @AppStorage(FrameSink.stopSignalTimeKey) private var time = StopSignalTime.standard
    @AppStorage(FrameSink.stopVibrationKey) private var vibration = StopVibration.standard
    @AppStorage(NoticeKind.stopSignalInReadWarKey) private var inReadWar = true
    @AppStorage(FrameSink.stopsKey) private var byStops = true
    @AppStorage(NoticeChoice.war.key) private var war = true
    @AppStorage(Part.kingdom.key) private var kingdom = Part.kingdom.onByDefault

    var body: some View {
        ThemedForm {
            Section {
                Explained("You feel a vibration at once. A notification takes a moment.") {
                    Picker("Scroll-on signal", selection: $stopSignal) {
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
                if stopSignal != .none, kingdom, war, byStops {
                    Explained("Off: no signal at a stop in a war that is already read. On: a signal at each stop until both lists have been seen again.") {
                        Toggle("Also in a war already read", isOn: $inReadWar)
                            .onChange(of: inReadWar) { FrameSink.note("setting stop signal in a war already read: \(inReadWar ? "on" : "off")") }
                    }
                }
            } footer: {
                Text("With “Nothing”, no notification about stops is sent, not even that all are read. You are still told when stops were missed and a list has to be scrolled again.").footerFont()
            }
        }
        .themedTitle("Scroll-on signal", small: true)
    }
}

private extension StopSignal {
    var title: LocalizedStringKey {
        switch self {
        case .none: "Nothing"
        case .silent: "Silent notification"
        case .sound: "Notification with sound"
        case .vibration: "Vibration"
        }
    }
}
