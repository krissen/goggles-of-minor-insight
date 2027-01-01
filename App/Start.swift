import GogglesCore
import PhotosUI
import SwiftUI

/// Where the app opens: the capture, the screenshots and what is read from them.
struct StartView: View {
    @ObservedObject var capture: Capture
    /// Goes to the tab of what a row is about.
    var opens: (Part) -> Void = { _ in }
    @State private var screenshots: [PhotosPickerItem] = []
    @AppStorage(Part.inventory.key) private var inventory = Part.inventory.onByDefault
    @AppStorage(Part.record.key) private var record = Part.record.onByDefault
    @AppStorage(Part.kingdom.key) private var kingdom = Part.kingdom.onByDefault
    @AppStorage(RaidLog.key) private var raids = false
    @ObservedObject private var counted = Raids.shared
    @Environment(\.look) private var look

    var body: some View {
        List {
            Section {
                // Goggles is never made smaller: where it does not fit beside the logo, the text goes under it.
                ViewThatFits(in: .horizontal) {
                    // The text is centred beside the logo when no taller than it, else starts at the logo's top.
                    HStack(alignment: .top, spacing: 12) {
                        AppLogo()
                        titles.frame(minHeight: 56)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        AppLogo()
                        titles
                    }
                }
                .listRowBackground(Color.clear)
            }
            Section {
                // The one thing most visits are for, so the one prominent button of the page.
                Button {
                    capture.isCapturing ? capture.stop() : capture.start()
                } label: {
                    Text(capture.isCapturing ? "Stop capture" : "Start capture").frame(maxWidth: .infinity)
                }
                .prominentButton().controlSize(.large)
                // What the press led to is felt as well as read; a failure is told and felt by the notice.
                .sensoryFeedback(trigger: capture.isCapturing) { _, on in on ? .success : .impact }
                // A card gives the button its margin; without cards the row has to.
                .listRowInsets(look == .system ? EdgeInsets() : EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                // For the player who would not have the screen recorded: the same reading, from pictures they choose.
                PhotosPicker(selection: $screenshots, matching: .images) {
                    Text("Scan screenshots").frame(maxWidth: .infinity)
                }
                    .secondaryButton().controlSize(.large)
                    .listRowInsets(look == .system ? EdgeInsets(top: 8, leading: 0, bottom: 0, trailing: 0) : EdgeInsets(top: 0, leading: 16, bottom: 8, trailing: 16))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .onChange(of: screenshots) { _, chosen in
                        guard !chosen.isEmpty else { return }
                        Task {
                            await capture.read(screenshots: chosen)
                            screenshots = []
                        }
                    }
            } footer: {
                Text("Take several screenshots of one item from the top down to its slots, and the app reads them as one scroll.")
                    .footerFont()
            }
            if !capture.notificationsAllowed {
                Section {
                    LabeledContent("Notifications", value: capture.notifications)
                } footer: {
                    Text("You get notifications about what the app finds during a capture.").footerFont()
                }
            }
            Section {
                row("Items", .inventory, on: inventory, String(localized: "Open an item in your inventory.")) { _ in capture.item?.lastRead }
                row("Player record", .record, on: record, String(localized: "Open Player Record under Achievements in the game and scroll to the end.")) { capture.rank.lastRead(now: $0) }
                row("Kingdom war", .kingdom, side: .war, on: kingdom, String(localized: "Open your kingdom's War page and scroll Attack and Defense to their ends.")) { capture.wars.lastRead(now: $0) }
                row("Kingdom raids", .kingdom, side: .raids, on: raids, String(localized: "Open a raid of your kingdom, wait until its cost shows, and start it.")) { _ in counted.log.lastRead }
            } header: {
                Heading("The app scans for")
            }
        }
        .themedPage()
    }

    /// The app's name over its status. Only Goggles asks for its width, so that it alone decides where the text goes.
    private var titles: some View {
        // Closer than the typefaces set them, so that three lines fit beside the logo.
        VStack(alignment: .leading, spacing: -2) {
            AppName()
            Text(capture.status).lookFont(.footnote).foregroundStyle(capture.failed ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                .frame(idealWidth: 0, maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Drawn anew each minute, since a day that goes by changes both what a row says and when it says it was.
    private func row(_ name: LocalizedStringKey, _ part: Part, side: KingdomSide? = nil, on: Bool, _ prompt: String, last: @escaping (Date) -> LastRead?) -> some View {
        TimelineView(.everyMinute) { minute in
            if on {
                let last = last(minute.date)
                ScanRow(name: name, text: last?.what ?? prompt, when: last?.when(now: minute.date), isLeft: last?.isLeft == true) {
                    if let side { NoticeActions.shared.side = side }
                    opens(part)
                }
            } else {
                VStack(alignment: .leading) {
                    Text(name)
                    Text("Off. Turn it on behind the gear, under Sections.").lookFont(.footnote)
                }
                .foregroundStyle(.secondary)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// The app's logo, as Start and About have it. Drawn on a 32 by 32 grid, so it is enlarged without smoothing.
struct AppLogo: View {
    var body: some View {
        Image("Logo").interpolation(.none).resizable().frame(width: 56, height: 56).clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

/// The app's name as its heading: Goggles, which alone asks for its width, over the rest.
struct AppName: View {
    var body: some View {
        VStack(alignment: .leading, spacing: -2) {
            Text("Goggles").lookFont(.title2, heading: true)
            Text(verbatim: "of Minor Insight").lookFont(.caption2, heading: true).lineLimit(1).minimumScaleFactor(0.4)
                .frame(idealWidth: 0, maxWidth: .infinity, alignment: .leading)
        }
        // Read as the one name it is.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "Goggles of Minor Insight"))
        .accessibilityAddTraits(.isHeader)
    }
}

/// Items: the one last read, the lists it is looked up in and the name it gets.
struct InventoryView: View {
    @ObservedObject var capture: Capture
    @AppStorage(FrameSink.templateKey) private var template = NameTemplate.standard
    @AppStorage(QualityChoice.key) private var choice = QualityChoice.lowest
    @State private var items = FrameSink.readItems.load()
    @State private var showsAll = false
    @State private var kept = KeptState()

    var body: some View {
        List {
            KeptRow(kind: .items, file: FrameSink.readItems.file, state: kept)
            Section {
                if capture.lastScan == nil && capture.lastItem == "–" {
                    Text("No item has been read yet. Start a capture or scan a screenshot on Start.").foregroundStyle(.secondary)
                } else {
                    if let scan = capture.lastScan, let list = WishlistStore.load().first(where: { !$0.entries(for: scan.item.id).isEmpty }) {
                        NavigationLink { WishlistPage(list: list, focus: scan.item.id) } label: {
                            LabeledContent("Item", value: capture.lastItem)
                        }
                    } else {
                        LabeledContent("Item", value: capture.lastItem)
                    }
                    if let scan = capture.lastScan {
                        LabeledContent("Name", value: NameTemplate.render(template, scan: scan, quality: choice))
                        if scan.dropped != nil { Text("Assessed as \(scan.item.name).").lookFont(.footnote).foregroundStyle(.secondary) }
                        ItemLinesRows(item: scan.item.id, wearing: scan.wearing)
                    }
                }
            } header: {
                Heading("Latest item")
            }
            RecentItems(capture: capture, items: items, showsAll: $showsAll)
            Section {
                NavigationLink("Your lists") { WishlistsPage() }
            } header: {
                Heading("Wishlists")
            }
            Section {
                Text(template).monospaced()
                // What the template does to the player's own item; before one is read, to an example.
                if capture.lastScan == nil {
                    LabeledContent("Name, for an example", value: NameTemplate.render(template, scan: .sample, quality: choice))
                }
                NavigationLink("Change the template") { TemplatePage(capture: capture) }
            } header: {
                Heading("Name template")
            }
        }
        .themedPage()
        .themedTitle("Inventory")
        .followsItems($items)
        .keptWarning(FrameSink.readItems.file, $kept) { items = FrameSink.readItems.load() }
        .navigationDestination(isPresented: $showsAll) { AllItemsView(capture: capture) }
    }
}
