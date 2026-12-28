import GogglesCore
import SwiftUI
import UIKit

/// The one notice the app shows about what an action led to. A new one takes the place of the one before.
@MainActor final class Notices: ObservableObject {
    static let shared = Notices()
    @Published var current: Notice?

    func show(_ notice: Notice) {
        current = notice
        FrameSink.note("notice in the app: \(notice.failed ? "failure" : "success")")
        var said = AttributedString(notice.text)
        said.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(said).post()
    }
}

/// The notice at the top of the app. Set inside `themed`, so that it has the app's look.
struct NoticeBar: ViewModifier {
    @ObservedObject private var notices = Notices.shared
    @State private var whole: Notice?
    @Environment(\.look) private var look
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let notice = notices.current {
                    bar(notice)
                        .id(notice.id)
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                        .task {
                            guard let seconds = notice.lifetime(voiceOver: false) else { return }
                            try? await Task.sleep(for: .seconds(seconds))
                            // Asked as the time is up: VoiceOver may have been turned on meanwhile.
                            if !Task.isCancelled, notice.lifetime(voiceOver: UIAccessibility.isVoiceOverRunning) != nil { notices.current = nil }
                        }
                }
            }
            .animation(.default, value: notices.current)
            .sensoryFeedback(trigger: notices.current) { _, new in new.map { $0.failed ? .error : .success } }
            .alert(whole?.text ?? "", isPresented: Binding(get: { whole != nil }, set: { if !$0 { whole = nil } }), presenting: whole) { _ in
                Button("OK") {}
            } message: { notice in
                Text(verbatim: notice.detail ?? "")
            }
    }

    private func close() {
        notices.current = nil
        FrameSink.note("notice in the app closed")
    }

    private func bar(_ notice: Notice) -> some View {
        HStack(spacing: 10) {
            Button {
                if notice.detail != nil {
                    whole = notice
                    FrameSink.note("notice in the app: the whole text opened")
                    notices.current = nil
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
