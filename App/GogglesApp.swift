// The app: starts the screen capture, reads each frame, assesses the item and shares its name with the keyboard.

import CoreImage
import GogglesCore
@preconcurrency import ScreenCaptureKit
import PhotosUI
import SwiftUI
import UserNotifications
import Vision

@main
struct GogglesApp: App {
    /// Gives the keyboard the words of the game's item names, which its autocorrection must leave alone.
    init() {
        let words = Set(Catalog.bundled.items.flatMap { $0.name.lowercased().split { !$0.isLetter }.map(String.init) })
        if words != SharedStore.names { SharedStore.names = words }
        #if DEBUG
        // For tools/icon_probe.sh: a notification a few seconds after launch, to see the icon it is shown with.
        if CommandLine.arguments.contains("-testNotification") {
            let content = UNMutableNotificationContent()
            content.title = "Icon test"
            UNUserNotificationCenter.current().add(UNNotificationRequest(
                identifier: "icon-test", content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 6, repeats: false)))
        }
        #endif
    }
    @StateObject private var capture = Capture()

    var body: some Scene {
        WindowGroup {
            // The things the app does are its tabs. The settings are behind the gear on each.
            TabView {
                Tab("Assess", systemImage: "eyeglasses") {
                    NavigationStack { AssessView(capture: capture).toolbar { gear } }
                }
                Tab("Record", systemImage: "chart.line.uptrend.xyaxis") {
                    NavigationStack { RankView(capture: capture).toolbar { gear } }
                }
                Tab("War", systemImage: "shield.lefthalf.filled") {
                    NavigationStack { WarView(capture: capture).toolbar { gear } }
                }
            }
            // Asked at launch: asked together with the system picker, the prompt never appeared.
            .task { await capture.requestNotifications() }
            .screenshotResult(capture)
            .themed()
        }
    }

    @ToolbarContentBuilder private var gear: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            NavigationLink { SettingsView(capture: capture) } label: { Label("Settings", systemImage: "gearshape") }
        }
    }
}

/// Assessing items: the capture, the item last read and the name it gets.
struct AssessView: View {
    @ObservedObject var capture: Capture
    @AppStorage(FrameSink.templateKey) private var template = NameTemplate.standard
    @State private var screenshots: [PhotosPickerItem] = []
    @State private var clearsBeforeInsert = SharedStore.clearsBeforeInsert
    @Environment(\.look) private var look

    var body: some View {
        List {
            Section {
                HStack(spacing: 12) {
                    // Drawn on a 32 by 32 grid, so it is enlarged without smoothing.
                    Image("Logo").interpolation(.none).resizable().frame(width: 56, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading) {
                        Text("Orna Goggles").lookFont(.title2, heading: true)
                        Text(capture.status).lookFont(.footnote).foregroundStyle(capture.failed ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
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
                // What the press led to is felt as well as read: a tap for started and stopped, a buzz for failed.
                .sensoryFeedback(trigger: capture.isCapturing) { _, on in on ? .success : .impact }
                .sensoryFeedback(.error, trigger: capture.failed) { _, failed in failed }
                // A card gives the button its margin; without cards the row has to.
                .listRowInsets(look == .system ? EdgeInsets() : EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                // For the player who would not have the screen recorded: the same reading, from pictures they choose.
                PhotosPicker(selection: $screenshots, matching: .screenshots) {
                    Text("Read screenshots").frame(maxWidth: .infinity)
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
                Text("Several screenshots of one item, from the top down to its slots, are read as one scroll. Screenshots of the player record are saved under Record.")
                    .footerFont()
            }
            Section {
                LabeledContent("Item", value: capture.lastItem)
                // The item last scanned shows what the template does to the player's own item; before that, an example.
                LabeledContent(capture.lastScan == nil ? "Name, for an example" : "Name",
                               value: NameTemplate.render(template, scan: capture.lastScan ?? .sample))
            } header: {
                Heading("Latest item")
            }
            if let scan = capture.lastScan {
                ForEach(WishlistStore.load().itemLines(item: scan.item.id, wearing: scan.wearing), id: \.kind) { group in
                    Section {
                        ForEach(Array(group.lines.enumerated()), id: \.offset) { _, line in
                            Text(verbatim: line).lookFont(.footnote)
                        }
                    } header: {
                        Heading(group.kind == .lists ? "What the lists want" : "On the item")
                    }
                }
            }
            Section {
                Text(template).monospaced()
                NavigationLink("Change the template") { TemplatePage(capture: capture) }
                Toggle("Empty the field before the name is inserted", isOn: $clearsBeforeInsert)
                    .onChange(of: clearsBeforeInsert) { SharedStore.clearsBeforeInsert = clearsBeforeInsert }
                    // An import behind the gear may have changed it while this page was underneath.
                    .onAppear { clearsBeforeInsert = SharedStore.clearsBeforeInsert }
            } header: {
                Heading("Name template")
            } footer: {
                Text("With this on, the key with the name on the keyboard replaces what is in the field, and the Clear key is left out to give the name more room.").footerFont()
            }
            Section {
                NavigationLink("Your lists") { WishlistsPage() }
            } header: {
                Heading("Wishlists")
            }
            if !capture.notificationsAllowed {
                Section {
                    LabeledContent("Notifications", value: capture.notifications)
                } footer: {
                    Text("The quality of an item is told in a notification.").footerFont()
                }
            }
        }
        .themedPage()
    }
}

extension View {
    /// Tells what reading the chosen screenshots gave.
    func screenshotResult(_ capture: Capture) -> some View {
        sheet(isPresented: Binding(get: { capture.asksDay }, set: { capture.asksDay = $0 }),
              onDismiss: { let day = capture.chosenDay; Task { await capture.finishScreenshots(day: day) } }) {
            DayQuestion { capture.chosenDay = $0; capture.asksDay = false }
        }
        .alert("Screenshots read", isPresented: Binding(get: { capture.screenshotResult != nil }, set: { if !$0 { capture.screenshotResult = nil } })) {
            Button("OK") {}
        } message: {
            Text(capture.screenshotResult ?? "")
        }
    }
}

/// Asks which day screenshots without a date of their own were taken. No day is chosen beforehand, so that
/// none is saved by a tap that was not meant as an answer.
struct DayQuestion: View {
    /// The day, or nil for Cancel.
    let answer: (String?) -> Void
    @State private var days: Set<DateComponents> = []

    var body: some View {
        NavigationStack {
            ThemedForm {
                Section {
                    // The range ends on today: the calendar takes the whole day of its bound.
                    MultiDatePicker("Which day?", selection: $days, in: ..<Date.now)
                        // It can hold several days: the one tapped last is the answer.
                        .onChange(of: days) { old, new in if new.count > 1 { days = new.subtracting(old) } }
                } footer: {
                    Text("These screenshots of the player record carry no date. Choose the day they were taken.").footerFont()
                }
            }
            .themedTitle("Which day?")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { answer(nil) } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        answer(days.first.flatMap { Calendar.current.date(from: $0) }.map { RankLog.day(of: $0) })
                    }
                    .disabled(days.count != 1)
                }
            }
        }
    }
}

@MainActor
final class Capture: NSObject, ObservableObject {
    @Published var status = Catalog.bundled.items.isEmpty ? Capture.noCatalog : String(localized: "Idle")
    /// Without the catalog nothing can be assessed, and the player must be told why nothing happens.
    static let noCatalog = String(localized: "No item catalog in this build. See Building in the README.")
    @Published var frames = 0
    @Published var lastItem = "–"
    @Published var lastScan: Scan?
    @Published var isCapturing = false
    /// The last press on Start did not start a capture; the page shows and says it.
    @Published var failed = false
    @Published var notifications = String(localized: "not asked")
    @Published var notificationsAllowed = false
    @Published var seen = "–"
    @Published var rank = RankStore.load()
    @Published var wars = WarStore.load()
    /// Counts the banners saved, so that the picture on the record page is read again.
    @Published var banners = 0
    /// What reading the chosen screenshots gave, for the dialog shown afterwards.
    @Published var screenshotResult: String?
    /// Screenshots of the record without a date wait for the player to say their day.
    @Published var asksDay = false
    var chosenDay: String?
    /// What has been read from the screenshots chosen last, until it is told.
    private var told: (opened: Int, chosen: Int, names: [String], pairs: Int, headless: Bool)?

    override init() {
        super.init()
        sink.onScan = { [weak self] scan in Task { @MainActor in self?.lastScan = scan } }
        sink.onUpdate = { [weak self] frames, item, seen in
            Task { @MainActor in
                self?.frames = frames
                self?.seen = seen
                if let item { self?.lastItem = item }
            }
        }
        sink.onRank = { [weak self] log in Task { @MainActor in self?.rank = log } }
        sink.onWar = { [weak self] log in Task { @MainActor in self?.wars = log } }
        sink.onBanner = { [weak self] in Task { @MainActor in self?.banners += 1 } }
    }

    /// Reads the pictures in the order they were chosen, as the frames of one capture.
    func read(screenshots: [PhotosPickerItem]) async {
        var images: [CIImage] = []
        for item in screenshots {
            if let data = try? await item.loadTransferable(type: Data.self), let image = CIImage(data: data) { images.append(image) }
        }
        let found = await sink.read(screenshots: images)
        rank = RankStore.load()
        wars = WarStore.load()
        told = (images.count, screenshots.count, found.names, found.pairs, found.headless)
        chosenDay = nil
        if found.undated > 0 { asksDay = true } else { tell(days: found.days, notSaved: 0) }
    }

    /// Saves the screenshots that waited for a day, or with nil leaves them unsaved, and tells what was read.
    func finishScreenshots(day: String?) async {
        let done = await sink.finishUndated(day: day)
        rank = RankStore.load()
        tell(days: done.days, notSaved: done.notSaved)
    }

    /// Said in a dialog: nothing else on the page changes when pictures are read, and a notification is not shown while the app is open.
    private func tell(days: [String], notSaved: Int) {
        guard let told else { return }
        self.told = nil
        var lines = [String(localized: "\(told.opened) of \(told.chosen) screenshots could be opened.")]
        if !told.names.isEmpty { lines.append(String(localized: "Items: \(told.names.joined(separator: ", ")).")) }
        for day in days {
            let count = rank.measurements.last { $0.day == day }?.stats.count ?? 0
            lines.append(String(localized: "Player record of \(day): \(count) values saved."))
        }
        if notSaved > 0 { lines.append(String(localized: "\(notSaved) screenshots of the player record had no date and were not saved.")) }
        if told.pairs > 0 { lines.append(String(localized: "Kingdom war: \(told.pairs) pairs read, saved under War.")) }
        if told.names.isEmpty, told.headless {
            lines.append(String(localized: "An item screenshot starts below the item's name. Take it from the top of the item, with “Inventory” showing."))
        } else if told.names.isEmpty, days.isEmpty, notSaved == 0, told.pairs == 0 { lines.append(String(localized: "No item, player record or kingdom war was found in them.")) }
        screenshotResult = lines.joined(separator: "\n")
        status = lines.dropFirst().joined(separator: " ")
    }

    func requestNotifications() async {
        do {
            let granted = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
            notificationsAllowed = granted
            notifications = granted ? String(localized: "allowed") : String(localized: "denied")
        } catch {
            notifications = String(localized: "error: \(error.localizedDescription)")
        }
    }

    private let picker = SCContentSharingPicker.shared
    private let sink = FrameSink()
    private var stream: SCStream?

    func start() {
        Place.shared.refresh()
        if !picker.isActive {
            picker.add(self)
            picker.isActive = true
        }
        picker.present()
    }

    func stop() {
        Task {
            try? await stream?.stopCapture()
            stream = nil
            isCapturing = false
            status = String(localized: "Stopped")
            sink.end(status: "capture stopped")
        }
    }

    fileprivate func begin(with filter: SCContentFilter) async {
        try? await stream?.stopCapture()
        sink.reset()
        let config = SCStreamConfiguration()
        do {
            let new = SCStream(filter: filter, configuration: config, delegate: self)
            try new.addStreamOutput(sink, type: .screen, sampleHandlerQueue: sink.queue)
            try await new.startCapture()
            stream = new
            isCapturing = true
            failed = false
            status = Catalog.bundled.items.isEmpty ? Self.noCatalog : String(localized: "Capturing. Switch to Orna.")
        } catch {
            status = String(localized: "Start failed: \(error.localizedDescription)")
            failed = true
        }
    }
}

extension Capture: SCContentSharingPickerObserver, SCStreamDelegate {
    nonisolated func contentSharingPicker(
        _ picker: SCContentSharingPicker, didUpdateWith filter: SCContentFilter, for stream: SCStream?
    ) {
        Task { @MainActor in await begin(with: filter) }
    }

    nonisolated func contentSharingPicker(_ picker: SCContentSharingPicker, didCancelFor stream: SCStream?) {}

    nonisolated func contentSharingPickerStartDidFailWithError(_ error: Error) {
        Task { @MainActor in
            status = String(localized: "Picker failed: \(error.localizedDescription)")
            failed = true
        }
    }

    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        Task { @MainActor in
            // A late word about a stream that has since been replaced says nothing about the one running.
            guard stream === self.stream else { return }
            sink.end(status: "capture stopped: \(error.localizedDescription)")
            self.stream = nil
            isCapturing = false
            status = String(localized: "Stopped by system: \(error.localizedDescription)")
        }
    }
}

/// Receives frames on its own queue, runs OCR every two seconds and publishes the result.
/// While the item on screen has no exact quality it may be adorned, and OCR runs twice a second
/// so that no adornment row scrolls past unread.
final class FrameSink: NSObject, SCStreamOutput, @unchecked Sendable {
    static let templateKey = "nameTemplate"
    static let diagnosticsKey = "saveDiagnostics"
    let queue = DispatchQueue(label: "goggles.frames")
    var onUpdate: (@Sendable (Int, String?, String) -> Void)?
    var onScan: ((Scan) -> Void)?
    var onRank: ((RankLog) -> Void)?
    var onBanner: (() -> Void)?
    var onWar: ((WarLog) -> Void)?

    private var frames = 0
    private var lastOCR = Date.distantPast
    private var announcer = Announcer()
    private var lastSeen = Date.distantPast
    private var tracker = Tracker()
    private var waiting: CMSampleBuffer?
    /// When the player record last gave something, whether its last section has been in view, and how many
    /// values the player has been told are saved.
    private var lastRecord = Date.distantPast
    private var recordEnd = false
    private var recordTold = 0
    /// Whether the ranks have been told in this capture, so that reading them again says so once.
    private var ranksTold = false
    /// The days whose record was read from the screenshots chosen last.
    private var recordDays: [String] = []
    /// Screenshots with values of the record and no date of their own, until the player says the day.
    private var undated: [(found: [(box: CGRect, text: String)], image: CIImage)] = []
    /// Whether one of the screenshots being read shows an item's stats without its header.
    private var headless = false
    /// The war screens among the screenshots being read. They are filed when all are read, so that those before the
    /// first one that names the kingdoms go to its war. Nil during a capture, when each screen is filed as it comes.
    private var warScreens: [War.Screen]?
    /// How many pairs of the war the player has been told are read.
    private var warTold = 0
    private var scheduled = false
    private var ticks = 0
    /// Whether this run of the app has named its build in the log.
    private static var named = false
    private let ciContext = CIContext()
    private let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]

    /// A new capture starts with nothing held, so that the item on screen is announced again, and with a new log.
    func reset() {
        queue.async { [self] in
            (announcer, tracker, waiting) = (Announcer(), Tracker(), nil)
            (recordEnd, recordTold, ranksTold, warTold) = (false, 0, false, 0)
            try? FileManager.default.removeItem(at: documents.appendingPathComponent("log.txt"))
        }
    }

    /// Nothing is on screen to name any more. A frame still waiting to be read is dropped, or it would write the last name back.
    func end(status: String) {
        queue.async { [self] in
            waiting = nil
            SharedStore.write(name: "", status: status)
        }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sampleBuffer.imageBuffer != nil else { return }
        frames += 1
        consider(sampleBuffer)
    }

    /// Reads pictures the player chose, with nothing held from before, and returns the names it gave.
    func read(screenshots: [CIImage]) async -> (names: [String], days: [String], undated: Int, pairs: Int, headless: Bool) {
        await withCheckedContinuation { done in
            queue.async { [self] in
                (announcer, tracker, waiting) = (Announcer(), Tracker(), nil)
                (recordEnd, recordTold, ranksTold) = (false, 0, false)
                (recordDays, undated) = ([], [])
                warScreens = []
                headless = false
                let names: [String] = screenshots.compactMap { image in
                    // A screenshot says when it was taken, and its record belongs to that day.
                    let taken = (image.properties["{Exif}"] as? [String: Any])?["DateTimeOriginal"] as? String
                    return read(image, from: nil, day: RankLog.day(exif: taken))
                }
                // Asked only when one of them is evidently of the record; others only look like it.
                let log = RankStore.load()
                if !undated.contains(where: { log.holds(Self.screen($0.found)) }) { undated = [] }
                let pairs = file(War.filingOrder(warScreens ?? [])).pairs
                warScreens = nil
                done.resume(returning: (names, recordDays, undated.count, pairs, headless))
            }
        }
    }

    /// The record of the waiting screenshots under the day the player gave, or dropped without one.
    func finishUndated(day: String?) async -> (days: [String], notSaved: Int) {
        await withCheckedContinuation { done in
            queue.async { [self] in
                if let day { for picture in undated { record(picture.found, in: picture.image, day: day, live: false) } }
                let notSaved = day == nil ? undated.count : 0
                undated = []
                done.resume(returning: (recordDays, notSaved))
            }
        }
    }

    private static func screen(_ found: [(box: CGRect, text: String)]) -> PlayerScreen {
        PlayerScreen(rows: found.map { (left: $0.box.minX, right: $0.box.maxX, y: 1 - $0.box.midY, text: $0.text) })
    }

    /// Reads the frame if it is time, and otherwise keeps it until it is. The system sends no frames while
    /// the screen stands still, so a frame that came too early may be the only one of what is now showing.
    private func consider(_ frame: CMSampleBuffer) {
        // The fast pace is for an item being scrolled; it ends when that item has not been seen for a while.
        // The player record is a long list scrolled past, and is read at the fast pace too.
        let scrolling = announcer.searching && Date().timeIntervalSince(lastSeen) < 30 || Date().timeIntervalSince(lastRecord) < 10
        let pace: TimeInterval = scrolling ? 0.5 : 2
        let wait = pace - Date().timeIntervalSince(lastOCR)
        guard wait > 0 else { read(frame); return }
        waiting = frame
        guard !scheduled else { return }
        scheduled = true
        queue.asyncAfter(deadline: .now() + wait) { [weak self] in
            guard let self else { return }
            scheduled = false
            if let frame = waiting { consider(frame) }
        }
    }

    private func read(_ sampleBuffer: CMSampleBuffer) {
        guard let pixels = sampleBuffer.imageBuffer else { return }
        read(CIImage(cvPixelBuffer: pixels), from: sampleBuffer)
    }

    /// Returns the name given to the item in the picture, when the picture brought a new one.
    @discardableResult
    private func read(_ image: CIImage, from sampleBuffer: CMSampleBuffer?, day: String? = nil) -> String? {
        waiting = nil
        lastOCR = Date()

        let started = Date()
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        try? VNImageRequestHandler(ciImage: image).perform([request])
        let found = (request.results ?? []).compactMap { result in
            result.topCandidates(1).first.map { (box: result.boundingBox, text: $0.string) }
        }
        let read = found.map { (1 - $0.box.midY, $0.text) }
        war(found, in: image)
        if sampleBuffer != nil {
            record(found, in: image, day: Date().formatted(.iso8601.year().month().day().dateSeparator(.dash)), live: true)
        } else if let day {
            record(found, in: image, day: day, live: false)
        } else if Self.screen(found).stats.isEmpty {
            // Nothing that belongs to a day: at most the banner is kept, as from any picture.
            record(found, in: image, day: "", live: false)
        } else {
            undated.append((found, image))
        }
        let lines = read.map(\.1)
        // Only of a screenshot, which is being read while `warScreens` collects: a capture's frames pass by the header.
        if warScreens == nil {
        } else if ItemScreen.isHeadless(lines) {
            headless = true
            Self.note("item screenshot without its header")
        } else if ItemScreen.isUnread(lines) {
            Self.note("item screenshot with a header that did not read as an item's")
        }
        let ocrSeconds = Date().timeIntervalSince(started)

        // The last valid item stays when the item screen is no longer visible (rename dialog, keyboard).
        // The item stays held while its screen is scrolled, and the adornment rows that pass are collected.
        var changed: String?
        let band = Adornments.readable(width: image.extent.width, height: image.extent.height)
        let reading = tracker.read(lines: lines, whole: read.filter { band.contains($0.0) }.map(\.1))
        if reading.scan != nil { lastSeen = Date() }
        let template = UserDefaults.standard.string(forKey: Self.templateKey) ?? NameTemplate.standard
        // The slot count ends a scroll through the adornments: what is missing is told then, also when the
        // item's quality was known before and there is nothing else new.
        var notice = announcer.take(reading, items: tracker.items, template: template)
        if let scan = reading.scan, let wearing = scan.wearing, reading.slotsRead {
            let compared = WishlistStore.load().adornmentLines(item: scan.item.id, wearing: wearing)
            if !compared.isEmpty {
                Self.note("adornments compared, \(Int(compared.count)) lines, \(Int(wearing.worn.reduce(0) { $0 + $1.count })) named, \(Int(wearing.unread)) unread")
            }
            if !wearing.qualityLines.isEmpty {
                Self.note("adornment qualities told, \(Int(wearing.pieces.reduce(0) { $0 + $1.count })) pieces, \(Int(wearing.pieces.filter { $0.percent != nil }.reduce(0) { $0 + $1.count })) with a per cent")
            }
            if notice == nil, !compared.isEmpty || !wearing.qualityLines.isEmpty { notice = Announcer.Notice(title: announcer.name, detail: "") }
        }
        if let scan = reading.scan, reading.slotsRead || notice != nil { onScan?(scan) }
        if let notice {
            var told = notice
            if let scan = reading.scan {
                changed = notice.title
                let lists = WishlistStore.load()
                let low = lists.wants(item: scan.item.id).count
                if low > 0 { Self.note("wishlist notice, \(Int(low)) lists want a stat low") }
                let fitted = lists.marked(notice, item: scan.item.id,
                                          mark: UserDefaults.standard.string(forKey: WishlistStore.markKey) ?? WishlistStore.standardMark,
                                          wearing: scan.wearing, qualities: reading.slotsRead)
                if fitted.listsLeft > 0 { Self.note("notice shortened, \(Int(fitted.listsLeft)) list names left out") }
                if fitted.linesLeft > 0 { Self.note("notice shortened, \(Int(fitted.linesLeft)) lines left to the app") }
                told = fitted.notice
            }
            notify(told.title, detail: told.detail)
        }
        if UserDefaults.standard.bool(forKey: Self.diagnosticsKey) {
            let held = tracker.held.map { "\($0.displayName), \(tracker.adornments.kinds.count) kinds of adornment, slots \(tracker.adornments.used.map(String.init) ?? "unread")" }
            // "~" marks a line outside the band that adornment rows are read from, so that a log can be replayed.
            diagnose(image, lines: read.map { band.contains($0.0) ? $0.1 : "~" + $0.1 }, ocrSeconds: ocrSeconds,
                     outcome: "name '\(announcer.name)', holding \(held ?? "nothing")\(changed == nil ? "" : ", notified")\(reading.scan?.ratingAgrees.map { $0 ? ", rating agrees" : ", RATING DISAGREES" } ?? "")")
        }
        let time = Date().formatted(date: .omitted, time: .standard)
        SharedStore.write(
            name: announcer.name,
            status: "frame \(frames) at \(time), \(lines.count) text lines"
        )
        onUpdate?(frames, changed, lines.prefix(8).joined(separator: " | "))
        // A still screen sends no second frame, so a doubted reading is looked at again, or the item before it would keep its name.
        if tracker.doubtful, waiting == nil, let sampleBuffer { consider(sampleBuffer) }
        return changed
    }

    /// The game's Kingdom War page: its pairs and their results are added to the war it belongs to. How light
    /// each line is has to be measured, since the page tells the loser of a battle by dimming the name.
    private func war(_ found: [(box: CGRect, text: String)], in image: CIImage) {
        guard found.contains(where: { $0.text == "KINGDOM WAR" }) || found.filter({ $0.text == "VS" }).count > 1 else { return }
        let rows: [War.Row] = found.map { (x: $0.box.midX, y: 1 - $0.box.midY, light: lightness(of: $0.box, in: image), text: $0.text) }
        if warScreens != nil {
            let taken = (image.properties["{Exif}"] as? [String: Any])?["DateTimeOriginal"] as? String
            warScreens?.append((rows, WarLog.moment(exif: taken)))
            return
        }
        let (pairs, changed, log) = file([(rows, Date())])
        guard pairs > 0, let war = log.wars.last?.war else { return }
        lastRecord = Date()
        // A look that brought nothing new after some that did: the scroll has stopped, and the player is told what there is.
        if !changed, war.battles.count != warTold {
            warTold = war.battles.count
            let lists = war.lines.map(\.list)
            notify(String(localized: "Kingdom war read"),
                   detail: String(localized: "\(lists.filter { $0 == .attack }.count) pairs in Attack and \(lists.filter { $0 == .defence }.count) in Defense. Scroll both lists to the end to get them all."), id: "war")
        }
    }

    /// Reads screens of the War page into the log, and says how many pairs they held and whether the log changed.
    private func file(_ screens: [War.Screen]) -> (pairs: Int, changed: Bool, log: WarLog) {
        let day = Date().formatted(.iso8601.year().month().day().dateSeparator(.dash))
        var (pairs, changed) = (0, false)
        let log = WarStore.update { log in
            let before = log.wars.map(\.war)
            for screen in screens { pairs += log.read(screen.rows, at: Date(), day: day, taken: screen.taken) }
            changed = log.wars.map(\.war) != before
        }
        if changed { onWar?(log) }
        return (pairs, changed, log)
    }

    /// How light the text in a box is, 0 to 1: the mean of the lightest tenth of its pixels, so that the dark ground does not count.
    private func lightness(of box: CGRect, in image: CIImage) -> Double {
        let extent = image.extent
        let rect = CGRect(x: extent.minX + box.minX * extent.width, y: extent.minY + box.minY * extent.height,
                          width: box.width * extent.width, height: box.height * extent.height).integral.intersection(extent)
        let (width, height) = (Int(rect.width), Int(rect.height))
        guard width > 0, height > 0 else { return 0 }
        var grey = [UInt8](repeating: 0, count: width * height)
        ciContext.render(image, toBitmap: &grey, rowBytes: width, bounds: rect, format: .L8, colorSpace: CGColorSpaceCreateDeviceGray())
        let top = grey.sorted().suffix(max(grey.count / 10, 1))
        return Double(top.reduce(0) { $0 + Int($1) }) / Double(top.count) / 255
    }

    /// The game's Player Record screen: what it says is added to the day's measurement, and the banner at its top is kept.
    private func record(_ found: [(box: CGRect, text: String)], in image: CIImage, day: String, live: Bool) {
        let screen = Self.screen(found)
        if !screen.stats.isEmpty {
            let ranks = [RankLog.global, RankLog.regional, RankLog.competitive]
            // To a hundredth of a degree, about a kilometre: enough for a region, and not an address.
            // The place is where the phone is now, which says nothing about where a screenshot was taken.
            let place = (live ? Place.shared.last : nil).map { (($0.latitude * 100).rounded() / 100, ($0.longitude * 100).rounded() / 100) }
            var (changed, news) = (false, [Int]())
            let log = RankStore.update { log in
                let before = log.measurements.last { $0.day == day }.map { day in ranks.map(day.number) }
                changed = log.take(screen, day: day, latitude: place?.0, longitude: place?.1)
                let after = log.measurements.last { $0.day == day }.map { day in ranks.map(day.number) } ?? []
                if after != before { news = after.compactMap { $0 } }
            }
            let count = log.measurements.last { $0.day == day }?.stats.count ?? 0
            if changed { onRank?(log) }
            // A record that was read earlier today changes nothing, and the player is told all the same:
            // what counts is that the record is in view under one of its headings, not that it is new.
            if changed || screen.headed {
                // Only these count as a day read: other screens have two columns too.
                if !recordDays.contains(day) { recordDays.append(day) }
                lastRecord = Date()
                recordEnd = recordEnd || screen.sections.contains("STATISTICS")
            }
            let today = log.measurements.last { $0.day == day }.map { day in ranks.compactMap(day.number) } ?? []
            if news.count == 3 || !ranksTold && today.count == 3 && ranks.allSatisfy({ screen.stats[$0] != nil }) {
                // The ranks are a third of the way down: the player is told that there is more to read below.
                ranksTold = true
                notify(news.count == 3 ? String(localized: "Rank saved") : String(localized: "Rank read, same as earlier today"),
                       detail: String(localized: "Global #\(String(today[0])) · Regional #\(String(today[1])) · Competitive #\(String(today[2])). Keep scrolling to add the rest of the record."), id: "rank")
            } else if !changed, recordEnd, count != recordTold {
                // The last section has been in view and this look brought nothing new: the scroll is over.
                recordTold = count
                notify(String(localized: "Player record saved"), detail: String(localized: "\(count) values read today."), id: "rank")
            }
        }
        // The banner sits a fixed way below the row of tabs: measured on a 1206 by 2622 screen, as parts of the width.
        let tabs = found.filter { ["Achievements", "Player Record", "Leaderboards"].contains($0.text) }
        if tabs.count == 3, let space = CGColorSpace(name: CGColorSpace.sRGB) {
            let (width, height) = (image.extent.width, image.extent.height)
            let top = (1 - tabs[0].box.midY) * height + 0.088 * width
            let banner = CGRect(x: image.extent.minX + 0.033 * width, y: image.extent.minY + height - top - 0.370 * width,
                                width: 0.934 * width, height: 0.370 * width)
            if image.extent.contains(banner),
               (try? ciContext.writeJPEGRepresentation(of: image.cropped(to: banner), to: RankStore.banner, colorSpace: space)) != nil {
                onBanner?()
            }
        }
    }

    /// Diagnostics, off unless switched on in the app. Pulled from the device with `devicectl device copy from`:
    /// a log line per OCR pass and the five most recent frames as JPEG.
    private func diagnose(_ image: CIImage, lines: [String], ocrSeconds: Double, outcome: String) {
        ticks += 1
        let time = Date().formatted(date: .omitted, time: .standard)
        let size = "\(Int(image.extent.width))x\(Int(image.extent.height))"
        let line = "\(time) tick \(ticks) frame \(frames) \(size) ocr \(Int(ocrSeconds * 1000)) ms [\(outcome)]: "
            + lines.joined(separator: " | ") + "\n"
        Self.log(line)
        if let space = CGColorSpace(name: CGColorSpace.sRGB) {
            try? ciContext.writeJPEGRepresentation(
                of: image,
                to: documents.appendingPathComponent("frame-\(ticks % 5).jpg"), colorSpace: space)
        }
    }

    private static let logLock = NSLock()

    /// A line in the diagnostics log with its time, when diagnostics are on.
    static func note(_ line: String) {
        guard UserDefaults.standard.bool(forKey: diagnosticsKey) else { return }
        log("\(Date().formatted(date: .omitted, time: .standard)) \(line)\n")
    }

    /// The pages write to the log as well as the frame queue does.
    private static func log(_ line: String) {
        logLock.lock()
        defer { logLock.unlock() }
        let log = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("log.txt")
        // A new file names its build, and so does a run that adds to a file that an earlier build may have begun.
        let head = "\(Date().formatted(date: .omitted, time: .standard)) \(BuildInfo.identity)\n"
        if let handle = try? FileHandle(forWritingTo: log) {
            handle.seekToEndOfFile()
            handle.write(Data((named ? line : head + line).utf8))
            try? handle.close()
        } else {
            try? Data((head + line).utf8).write(to: log)
        }
        named = true
    }

    private func notify(_ item: String, detail: String, id: String = "latest-scan") {
        // The log shows what the player was told, not only what was read.
        Self.note("notice '\(item)': \(detail)")
        let content = UNMutableNotificationContent()
        content.title = item
        content.body = detail
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }
}
