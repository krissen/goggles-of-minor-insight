// What the player is told about a saved file that cannot be read: a row at the top of the page it belongs to.

import GogglesCore
import SwiftUI

/// The words for one saved file. A new file of this kind needs a case here, `keptWarning` on its page and a `KeptRow` in it.
enum KeptKind {
    case raids, wars, record, wishlists, items

    var title: LocalizedStringKey {
        switch self {
        case .raids: "Saved raids"
        case .wars: "Saved wars"
        case .record: "Saved record"
        case .wishlists: "Saved wishlists"
        case .items: "Saved items"
        }
    }

    var cannotRead: String {
        switch self {
        case .raids: String(localized: "The app cannot read your saved raids.")
        case .wars: String(localized: "The app cannot read your saved wars.")
        case .record: String(localized: "The app cannot read your saved player record.")
        case .wishlists: String(localized: "The app cannot read your saved wishlists.")
        case .items: String(localized: "The app cannot read your saved item list.")
        }
    }

    /// The file is there and cannot be read, so nothing is saved to it.
    var locked: String {
        switch self {
        case .raids: String(localized: "The app cannot read your saved raids. It saves no raids until it can read them.")
        case .wars: String(localized: "The app cannot read your saved wars. It saves no wars until it can read them.")
        case .record: String(localized: "The app cannot read your saved player record. It saves no record until it can read it.")
        case .wishlists: String(localized: "The app cannot read your saved wishlists. It saves no wishlists until it can read them.")
        case .items: String(localized: "The app cannot read your saved item list. It saves no items until it can read it.")
        }
    }

    var lacking: String {
        switch self {
        case .raids: String(localized: "The export lacks your saved raids. The app cannot read them.")
        case .wars: String(localized: "The export lacks your saved wars. The app cannot read them.")
        case .record: String(localized: "The export lacks your saved player record. The app cannot read it.")
        case .wishlists: String(localized: "The export lacks your saved wishlists. The app cannot read them.")
        case .items: String(localized: "The export lacks your saved item list. The app cannot read it.")
        }
    }

    fileprivate func setAside(_ aside: KeptAside) -> String {
        let (started, until) = (Self.day(aside.date), Self.day(aside.removed))
        return switch self {
        case .raids: String(localized: "The app cannot read your saved raids. It started a new file on \(started) and keeps the old until \(until). An update might restore your raids before then.")
        case .wars: String(localized: "The app cannot read your saved wars. It started a new file on \(started) and keeps the old until \(until). An update might restore your wars before then.")
        case .record: String(localized: "The app cannot read your saved player record. It started a new file on \(started) and keeps the old until \(until). An update might restore your record before then.")
        case .wishlists: String(localized: "The app cannot read your saved wishlists. It started a new file on \(started) and keeps the old until \(until). An update might restore your wishlists before then.")
        case .items: String(localized: "The app cannot read your saved item list. It started a new file on \(started) and keeps the old until \(until). An update might restore your items before then.")
        }
    }

    fileprivate var stays: LocalizedStringKey {
        switch self {
        case .raids: "You can remove the old file now. Your new raids stay."
        case .wars: "You can remove the old file now. Your new wars stay."
        case .record: "You can remove the old file now. Your new record stays."
        case .wishlists: "You can remove the old file now. Your new wishlists stay."
        case .items: "You can remove the old file now. Your new list stays."
        }
    }

    fileprivate static func day(_ date: Date) -> String { date.formatted(.dateTime.day().month(.wide)) }

    /// The saved files that cannot be read now.
    static var unreadable: [KeptKind] {
        [(raids, RaidStore.file.read() == nil), (wars, WarStore.file.read() == nil),
         (record, RankStore.file.read() == nil), (wishlists, WishlistStore.file.read() == nil),
         (items, FrameSink.readItems.file.read() == nil)].filter(\.1).map(\.0)
    }
}

/// What a page knows of its saved file.
struct KeptState: Equatable {
    var locked = false
    var asides: [KeptAside] = []
}

private struct KeptWarning<Value: Codable>: ViewModifier {
    let file: KeptFile<Value>
    @Binding var state: KeptState
    /// The page's own data is read again when a file that was locked can be read.
    let recovered: () -> Void
    @Environment(\.scenePhase) private var phase

    // shortcut: looked at when the page appears and the app is opened, not while the page stays on screen in a capture.
    func body(content: Content) -> some View {
        content.onAppear(perform: look).onChange(of: phase) { if phase == .active { look() } }
    }

    private func look() {
        Task {
            // Off the main thread: a long file takes a while to decode.
            let new = await Task.detached { [file] in KeptState(locked: file.read() == nil, asides: file.asides()) }.value
            let was = state.locked
            state = new
            if was, !new.locked { recovered() }
        }
    }
}

extension View {
    func keptWarning<Value: Codable>(_ file: KeptFile<Value>, _ state: Binding<KeptState>, recovered: @escaping () -> Void) -> some View {
        modifier(KeptWarning(file: file, state: state, recovered: recovered))
    }
}

/// The first row of the page, and nothing when all is well. A locked file has no page: there is nothing to do but wait.
struct KeptRow<Value: Codable>: View {
    let kind: KeptKind
    let file: KeptFile<Value>
    let state: KeptState

    var body: some View {
        if state.locked {
            Section { warning(Text(verbatim: kind.locked), nil).accessibilityElement(children: .combine) }
        } else if let first = state.asides.first {
            Section {
                NavigationLink {
                    KeptPage(kind: kind, file: file)
                } label: {
                    warning(Text(verbatim: kind.cannotRead), Text("It keeps the old file until \(KeptKind.day(first.removed))."))
                }
            }
        }
    }

    private func warning(_ words: Text, _ detail: Text?) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                words
                detail?.lookFont(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}

/// The files set aside, one at a time: what happened, and what can be done with the file.
private struct KeptPage<Value: Codable>: View {
    let kind: KeptKind
    let file: KeptFile<Value>
    @State private var asides: [KeptAside] = []
    @State private var at = 0
    @State private var asksRemoval = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ThemedForm {
            if asides.indices.contains(at) {
                let aside = asides[at]
                Section {
                    if asides.count > 1 {
                        HStack {
                            step(-1, "Earlier", "chevron.left").disabled(at == 0)
                            Text(verbatim: KeptKind.day(aside.date)).frame(maxWidth: .infinity)
                            step(1, "Later", "chevron.right").disabled(at == asides.count - 1)
                        }
                    }
                    Text(verbatim: kind.setAside(aside))
                }
                Section {
                    ShareLink("Share the file", item: aside.url)
                        .simultaneousGesture(TapGesture().onEnded { FrameSink.note("unreadable file: share tapped") })
                }
                Section {
                    DestructiveButton("Remove the file") { asksRemoval = true }
                        .confirmationDialog("Remove the file?", isPresented: $asksRemoval, titleVisibility: .visible) {
                            Button("Remove", role: .destructive) { remove(aside) }
                        }
                } footer: {
                    Text(kind.stays).footerFont()
                }
            }
        }
        .themedTitle(kind.title)
        .onAppear { asides = file.asides() }
    }

    private func step(_ count: Int, _ label: LocalizedStringKey, _ image: String) -> some View {
        Button { at += count } label: {
            Label(label, systemImage: image).labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        }
        .bareButton()
        .foregroundStyle(.tint)
    }

    private func remove(_ aside: KeptAside) {
        file.remove(aside)
        asides = file.asides()
        at = min(at, max(asides.count - 1, 0))
        if asides.isEmpty { dismiss() }
    }
}
