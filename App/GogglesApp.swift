// The app: starts the screen capture, reads each frame, assesses the item and shares its name with the keyboard.

import CoreImage
import GogglesCore
@preconcurrency import ScreenCaptureKit
import SwiftUI
import UserNotifications
import Vision

@main
struct GogglesApp: App {
    /// Gives the keyboard the words of the game's item names, which its autocorrection must leave alone.
    init() {
        let words = Set(Catalog.bundled.items.flatMap { $0.name.lowercased().split { !$0.isLetter }.map(String.init) })
        if words != SharedStore.names { SharedStore.names = words }
    }
    @StateObject private var capture = Capture()
    @AppStorage(FrameSink.templateKey) private var template = NameTemplate.standard
    @AppStorage(FrameSink.diagnosticsKey) private var saveDiagnostics = false

    var body: some Scene {
        WindowGroup {
            NavigationStack {
            ScrollView {
            VStack(spacing: 16) {
                HStack(spacing: 12) {
                    // Drawn on a 32 by 32 grid, so it is enlarged without smoothing.
                    Image("Logo").interpolation(.none).resizable().frame(width: 56, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    Text("Orna Goggles").font(.title)
                }
                Text(capture.status).multilineTextAlignment(.center)
                Text("Frames: \(capture.frames)").monospacedDigit()
                Text("Last item: \(capture.lastItem)")
                Text("Notifications: \(capture.notifications)")
                Text("OCR saw: \(capture.seen)").font(.footnote).lineLimit(6)
                Button(capture.isCapturing ? "Stop capture" : "Start capture") {
                    capture.isCapturing ? capture.stop() : capture.start()
                }
                .buttonStyle(.borderedProminent)
                templateEditor
                NavigationLink("Keyboard settings") { KeyboardSettings() }
                Toggle("Save diagnostics", isOn: $saveDiagnostics)
                Text("Writes all text on screen, from any app, and the latest frames to the app's Documents folder while capture runs.")
                    .font(.footnote).foregroundStyle(.secondary)
                Text("Enable the keyboard under Settings › General › Keyboard › Keyboards.")
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .padding()
            }
            // Asked at launch: asked together with the system picker, the prompt never appeared.
            .task { await capture.requestNotifications() }
            }
        }
    }
}

extension GogglesApp {
    /// The name template: free text with variables, presets to start from, and a live preview.
    private var templateEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Name template").font(.headline)
            HStack {
                TextField("Name template", text: $template)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                Menu("Presets") {
                    ForEach(NameTemplate.presets, id: \.self) { preset in
                        Button(preset) { template = preset }
                    }
                }
            }
            // The item last scanned shows what the template does to the player's own item; before that, an example.
            Text("Preview: \(NameTemplate.render(template, scan: capture.lastScan ?? .sample))")
            Text(NameTemplate.variables.map { "{\($0.name)}" }.joined(separator: " "))
                .font(.footnote).foregroundStyle(.secondary)
        }
    }
}

@MainActor
final class Capture: NSObject, ObservableObject {
    @Published var status = Catalog.bundled.items.isEmpty ? Capture.noCatalog : "Idle"
    /// Without the catalog nothing can be assessed, and the player must be told why nothing happens.
    static let noCatalog = "No item catalog in this build. See Building in the README."
    @Published var frames = 0
    @Published var lastItem = "–"
    @Published var lastScan: Scan?
    @Published var isCapturing = false
    @Published var notifications = "not asked"
    @Published var seen = "–"

    func requestNotifications() async {
        do {
            let granted = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
            notifications = granted ? "allowed" : "denied"
        } catch {
            notifications = "error: \(error.localizedDescription)"
        }
    }

    private let picker = SCContentSharingPicker.shared
    private let sink = FrameSink()
    private var stream: SCStream?

    func start() {
        sink.onScan = { [weak self] scan in Task { @MainActor in self?.lastScan = scan } }
        sink.onUpdate = { [weak self] frames, item, seen in
            Task { @MainActor in
                self?.frames = frames
                self?.seen = seen
                if let item { self?.lastItem = item }
            }
        }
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
            status = "Stopped"
            // Nothing is on screen to name any more.
            SharedStore.write(name: "", status: "capture stopped")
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
            status = Catalog.bundled.items.isEmpty ? Self.noCatalog : "Capturing. Switch to Orna."
        } catch {
            status = "Start failed: \(error.localizedDescription)"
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
        Task { @MainActor in status = "Picker failed: \(error.localizedDescription)" }
    }

    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        Task { @MainActor in
            // A late word about a stream that has since been replaced says nothing about the one running.
            guard stream === self.stream else { return }
            SharedStore.write(name: "", status: "capture stopped: \(error.localizedDescription)")
            self.stream = nil
            isCapturing = false
            status = "Stopped by system: \(error.localizedDescription)"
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

    private var frames = 0
    private var lastOCR = Date.distantPast
    private var lastItem = ""
    private var lastUnknown = ""
    private var lastHeld = 0
    private var lastSeen = Date.distantPast
    private var tracker = Tracker()
    private var searching = false
    private var waiting: CMSampleBuffer?
    private var scheduled = false
    private var ticks = 0
    private let ciContext = CIContext()
    private let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]

    /// A new capture starts with nothing held, so that the item on screen is announced again, and with a new log.
    func reset() {
        queue.async { [self] in
            (lastItem, lastUnknown, lastHeld, tracker, searching, waiting) = ("", "", 0, Tracker(), false, nil)
            try? FileManager.default.removeItem(at: documents.appendingPathComponent("log.txt"))
        }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sampleBuffer.imageBuffer != nil else { return }
        frames += 1
        consider(sampleBuffer)
    }

    /// Reads the frame if it is time, and otherwise keeps it until it is. The system sends no frames while
    /// the screen stands still, so a frame that came too early may be the only one of what is now showing.
    private func consider(_ frame: CMSampleBuffer) {
        // The fast pace is for an item being scrolled; it ends when that item has not been seen for a while.
        let pace: TimeInterval = searching && Date().timeIntervalSince(lastSeen) < 30 ? 0.5 : 2
        let wait = pace - Date().timeIntervalSince(lastOCR)
        guard wait > 0 else { return read(frame) }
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
        waiting = nil
        lastOCR = Date()

        let started = Date()
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        try? VNImageRequestHandler(cvPixelBuffer: pixels).perform([request])
        let read = (request.results ?? []).compactMap { result in
            result.topCandidates(1).first.map { (1 - result.boundingBox.midY, $0.string) }
        }
        let lines = read.map(\.1)
        let ocrSeconds = Date().timeIntervalSince(started)

        // The last valid item stays when the item screen is no longer visible (rename dialog, keyboard).
        // The item stays held while its screen is scrolled, and the adornment rows that pass are collected.
        var changed: String?
        let reading = tracker.read(lines: lines, whole: read.filter { Adornments.readable.contains($0.0) }.map(\.1))
        if let scan = reading.scan {
            searching = !scan.result.exact
            (lastSeen, lastUnknown) = (Date(), "")
            // An item no single quality explains is adorned or misread: the template shows "?" for it.
            let template = UserDefaults.standard.string(forKey: Self.templateKey) ?? NameTemplate.standard
            let name = NameTemplate.render(template, scan: scan)
            // Reading the slot count ends the scroll: the player is told the outcome either way.
            let slotsRead = reading.slotsRead
            // Another item with the same name is announced too: without that it looks unread.
            if name != lastItem || tracker.items != lastHeld || (slotsRead && !scan.result.exact) {
                (lastItem, lastHeld) = (name, tracker.items)
                changed = name
                onScan?(scan)
                notify(name, detail: scan.result.exact
                    ? "\(scan.screen.displayName), level \(scan.screen.level)"
                        + (scan.screen.rating == nil ? "" : scan.ratingAgrees == false
                            ? ", from the game's rating. The stats give another quality." : ", from the game's rating")
                    : slotsRead ? "The adornments were read, but no single quality fits. A row may have been missed: scroll through them again, slowly."
                    : "No single quality fits (\(scan.result.range.lowerBound)–\(scan.result.range.upperBound)%). If it is adorned, scroll slowly down to Slots under DETAILS.")
            }
        }
        // An item screen that cannot be assessed must not leave the previous item's name to insert.
        else if reading.lost {
            searching = false
            lastItem = ""
        }
        else if let screen = reading.screen, screen.displayName != lastUnknown {
            searching = false
            (lastItem, lastUnknown) = ("", screen.displayName)
            notify(screen.displayName, detail: "Not in the catalog, or no stat to assess")
        }
        if UserDefaults.standard.bool(forKey: Self.diagnosticsKey) {
            let held = tracker.held.map { "\($0.displayName), \(tracker.adornments.kinds.count) kinds of adornment, slots \(tracker.adornments.used.map(String.init) ?? "unread")" }
            // "~" marks a line outside the band that adornment rows are read from, so that a log can be replayed.
            diagnose(pixels, lines: read.map { Adornments.readable.contains($0.0) ? $0.1 : "~" + $0.1 }, ocrSeconds: ocrSeconds,
                     outcome: "name '\(lastItem)', holding \(held ?? "nothing")\(changed == nil ? "" : ", notified")\(reading.scan?.ratingAgrees.map { $0 ? ", rating agrees" : ", RATING DISAGREES" } ?? "")")
        }
        let time = Date().formatted(date: .omitted, time: .standard)
        SharedStore.write(
            name: lastItem,
            status: "frame \(frames) at \(time), \(lines.count) text lines"
        )
        onUpdate?(frames, changed, lines.prefix(8).joined(separator: " | "))
    }

    /// Diagnostics, off unless switched on in the app. Pulled from the device with `devicectl device copy from`:
    /// a log line per OCR pass and the five most recent frames as JPEG.
    private func diagnose(_ pixels: CVPixelBuffer, lines: [String], ocrSeconds: Double, outcome: String) {
        ticks += 1
        let time = Date().formatted(date: .omitted, time: .standard)
        let size = "\(CVPixelBufferGetWidth(pixels))x\(CVPixelBufferGetHeight(pixels))"
        let line = "\(time) tick \(ticks) frame \(frames) \(size) ocr \(Int(ocrSeconds * 1000)) ms [\(outcome)]: "
            + lines.joined(separator: " | ") + "\n"
        let log = documents.appendingPathComponent("log.txt")
        if let handle = try? FileHandle(forWritingTo: log) {
            handle.seekToEndOfFile()
            handle.write(Data(line.utf8))
            try? handle.close()
        } else {
            try? Data(line.utf8).write(to: log)
        }
        if let space = CGColorSpace(name: CGColorSpace.sRGB) {
            try? ciContext.writeJPEGRepresentation(
                of: CIImage(cvPixelBuffer: pixels),
                to: documents.appendingPathComponent("frame-\(ticks % 5).jpg"), colorSpace: space)
        }
    }

    private func notify(_ item: String, detail: String) {
        let content = UNMutableNotificationContent()
        content.title = item
        content.body = detail
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: "latest-scan", content: content, trigger: nil))
    }
}
