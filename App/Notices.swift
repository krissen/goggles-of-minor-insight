import GogglesCore
import SwiftUI
import UIKit
import UserNotifications

/// The one notice the app shows about what an action led to. A new one takes the place of the one before.
@MainActor final class Notices: ObservableObject {
    static let shared = Notices()
    @Published private(set) var queue = NoticeQueue()

    /// Whether the player cannot see the notice: a sheet or a full-screen cover lies over it, or the app is not in front.
    static var covered: Bool {
        UIApplication.shared.applicationState != .active || UIApplication.shared.connectedScenes
            .contains { ($0 as? UIWindowScene)?.keyWindow?.rootViewController?.presentedViewController != nil }
    }

    func close() { queue.close() }

    func show(_ notice: Notice) {
        queue.show(notice, covered: Self.covered)
        FrameSink.note("notice in the app: \(notice.failed ? "failure" : "success"): \(notice.text) | \((notice.detail ?? "").replacingOccurrences(of: "\n", with: " / "))")
        var said = AttributedString(notice.text)
        said.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(said).post()
    }
}

/// What a notification offers to do. Clearing a war opens the app, which asks before it is done. A raid is marked
/// where the player is, without leaving the game.
@MainActor final class NoticeActions: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = NoticeActions()
    nonisolated static let category = "war-read"
    nonisolated static let warKey = "war"
    nonisolated private static let readAgainAction = "read-again"
    /// A raid's notice offers what the raid is not: Duo for one counted as Single, and the other way round.
    nonisolated static let raidAlone = "raid-alone", raidDuo = "raid-duo", raidKey = "raid"
    nonisolated private static let thisRaidAction = "this-raid", fromNowOnAction = "from-now-on"
    /// The war to ask about, until the Kingdom tab has taken it up.
    @Published var readAgain: UUID?
    /// The page of Kingdom asked for from outside the tab, until the tab has taken it up.
    @Published var side: KingdomSide?
    /// The tab asked for by a tapped notification, until the app has opened it.
    @Published var part: Part?
    /// Set when iOS's notification settings ask for the app's own.
    @Published var showsSettings = false

    /// The identifiers that stay in Notification Center when the app is opened: a notification that has a button to be
    /// used from there is added here.
    nonisolated static let kept: Set<String> = ["raid"]

    /// What was told before the app is opened is no news any more.
    nonisolated static func clearDelivered() {
        UNUserNotificationCenter.current().getDeliveredNotifications { delivered in
            let old = delivered.map(\.request.identifier).filter { !kept.contains($0) }
            UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: old)
            if !old.isEmpty { FrameSink.note("notices: \(Int(old.count)) removed, the app is opened") }
        }
    }

    func register() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let again = UNNotificationAction(identifier: Self.readAgainAction, title: String(localized: "Reset war"), options: [.foreground, .destructive])
        func raid(_ category: String, _ this: String, _ all: String) -> UNNotificationCategory {
            UNNotificationCategory(identifier: category, actions: [UNNotificationAction(identifier: Self.thisRaidAction, title: this),
                                                                   UNNotificationAction(identifier: Self.fromNowOnAction, title: all)], intentIdentifiers: [])
        }
        center.setNotificationCategories([
            UNNotificationCategory(identifier: Self.category, actions: [again], intentIdentifiers: []),
            raid(Self.raidAlone, String(localized: "Duo, only this raid"), String(localized: "Duo, from now on")),
            raid(Self.raidDuo, String(localized: "Single, only this raid"), String(localized: "Single, from now on")),
        ])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, openSettingsFor notification: UNNotification?) {
        FrameSink.note("notices: settings asked for from iOS")
        DispatchQueue.main.async { MainActor.assumeIsolated { self.showsSettings = true } }
    }

    /// Asked only while the app is in front, where the system shows no notice unless told to. The war's is asked
    /// for: it can come seconds after the player has switched here, and it is how they learn that the war is read.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        let war = notification.request.identifier == "war"
        FrameSink.note("notice \(war ? "shown" : "not shown"), the app is in front: \(notification.request.identifier)")
        nonisolated(unsafe) let done = completionHandler
        DispatchQueue.main.async { done(war ? [.banner, .list, .sound] : []) }
    }

    // The system's completion takes a snapshot of the app and has to be called on the main thread. The async form of
    // this method calls it wherever its task happens to run, which ended the app.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let request = response.notification.request
        let asked = response.actionIdentifier == Self.readAgainAction
        // A raid's notice from a version that did not send the kind can still lie there, and its identifier is the kind.
        let kind = NoticeKind(rawValue: request.content.userInfo[NoticeKind.infoKey] as? String ?? request.identifier)
        let marks = [Self.thisRaidAction, Self.fromNowOnAction].contains(response.actionIdentifier)
        FrameSink.note("notice tapped: \(request.identifier), \(asked ? "reset war" : marks ? "raid marked" : "opened")")
        if marks, let raid = (request.content.userInfo[Self.raidKey] as? String).flatMap(UUID.init) {
            let duo = request.content.categoryIdentifier == Self.raidAlone
            RaidStore.mark(raid, duo: duo)
            if response.actionIdentifier == Self.fromNowOnAction {
                UserDefaults.standard.set(duo, forKey: RaidLog.duoKey)
                FrameSink.note("setting new raids as Duo: \(duo ? "on" : "off"), from the notice")
            }
        }
        // A tap on the notice itself, not on one of its buttons.
        let tapped = response.actionIdentifier == UNNotificationDefaultActionIdentifier
        let war = asked ? (request.content.userInfo[Self.warKey] as? String).flatMap(UUID.init) : nil
        nonisolated(unsafe) let done = completionHandler
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                if let war { self.readAgain = war }
                if tapped, let kind, let side = KingdomSide.of(kind) { self.side = side }
                if tapped, let kind, let part = Part.of(kind) { self.part = part }
                done()
            }
        }
    }
}

/// The notice at the top of the app. Set inside `themed`, so that it has the app's look.
struct NoticeBar: ViewModifier {
    @ObservedObject private var notices = Notices.shared
    @State private var whole: Notice?
    /// How long the notice has been in sight, in seconds.
    @State private var seen = 0.0
    @Environment(\.look) private var look
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let notice = notices.queue.current {
                    bar(notice)
                        .id(notice.id)
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                        .task {
                            seen = 0
                            guard let lifetime = notice.lifetime(voiceOver: false) else { return }
                            // Only the time it can be seen counts: under a sheet it waits for the sheet to close.
                            while seen < lifetime {
                                try? await Task.sleep(for: .seconds(0.5))
                                if Task.isCancelled { return }
                                if !Notices.covered { seen += 0.5 }
                            }
                            // Asked as the time is up: VoiceOver may have been turned on meanwhile.
                            if notice.lifetime(voiceOver: UIAccessibility.isVoiceOverRunning) != nil { notices.close() }
                        }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
                guard notices.queue.current?.goesWhenLeft(seen: seen, voiceOver: UIAccessibility.isVoiceOverRunning) == true else { return }
                notices.close()
                FrameSink.note("notice in the app closed, the app is left")
            }
            .animation(.default, value: notices.queue.current)
            .sensoryFeedback(trigger: notices.queue.current) { _, new in new.map { $0.failed ? .error : .success } }
            .alert(whole?.text ?? "", isPresented: Binding(get: { whole != nil }, set: { if !$0 { whole = nil } }), presenting: whole) { _ in
                Button("OK") {}
            } message: { notice in
                Text(verbatim: notice.detail ?? "")
            }
    }

    private func close() {
        notices.close()
        FrameSink.note("notice in the app closed")
    }

    private func bar(_ notice: Notice) -> some View {
        HStack(spacing: 10) {
            Button {
                if notice.detail != nil {
                    whole = notice
                    FrameSink.note("notice in the app: the whole text opened")
                    notices.close()
                } else {
                    close()
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: notice.failed ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(notice.failed ? .orange : .green)
                        .accessibilityLabel(notice.failed ? Text("Failed") : Text("Done"))
                    Text(verbatim: notice.text).lookFont(.footnote).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    if notice.detail != nil { Image(systemName: "chevron.right").accessibilityHidden(true) }
                }
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .bareButton()
            Button { close() } label: { Label("Close", systemImage: "xmark").labelStyle(.iconOnly).frame(minWidth: 32, minHeight: 32) }
                .bareButton()
        }
        .padding(12)
        .background(look == .system ? AnyShapeStyle(.regularMaterial) : AnyShapeStyle(Look.bar), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(look == .system ? AnyShapeStyle(.quaternary) : AnyShapeStyle(Look.rule)))
        .padding(.horizontal, 12)
        .gesture(DragGesture(minimumDistance: 20).onEnded { _ in close() })
    }
}
