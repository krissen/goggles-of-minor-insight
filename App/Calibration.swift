import GogglesCore
import SwiftUI
import UIKit

/// Fits the keyboard to the player's touch: a text is typed on the keyboard, shown here inside the app, and
/// since the text is known, so is the key each touch aimed at. Nothing typed anywhere else is ever recorded.
struct Calibration: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var run = CalibrationRun()

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 12) {
                    Text("Calibrate keyboard to your touch").font(.title3)
                    Text("Type the text below at your usual speed, holding the phone as you usually do. Do not correct anything: a touch that misses still counts, and the text moves on.")
                        .font(.footnote).foregroundStyle(.secondary)
                    (Text(run.text.prefix(run.at)).foregroundColor(.secondary) + Text(run.text.dropFirst(run.at)).bold())
                        .font(.callout.monospaced())
                        .padding(10)
                        .frame(maxWidth: .infinity)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(.secondary))
                    Text(run.result).font(.footnote)
                    HStack {
                        if run.at > 0 { Button(run.at == run.text.count ? "Another round" : "Start over") { run.restart() } }
                        if !run.saved.offsets.isEmpty { Button("Remove calibration") { run.remove() } }
                        Button("Done") { dismiss() }.buttonStyle(.borderedProminent)
                    }
                }
                .padding()
            }
            // The keyboard's own view, set at the bottom as a plain part of the page and as high as its keys make it.
            // Shown as an app's keyboard instead (inputViewController) it never appeared.
            CalibrationKeyboard(landed: run.landed).frame(height: 266)
                .background(Color(uiColor: .systemGray5))  // the keys are white, as on the keyboard's own grey
        }
    }
}

/// What is kept of the calibration, read once and not at every touch.
struct SavedCalibration {
    let layout = KeyboardLayout.named(SharedStore.calibrationLayout ?? SharedStore.layout)
    let offsets = SharedStore.calibration
    let rounds = SharedStore.calibrationRounds
    let touches = SharedStore.calibrationTouches
}

final class CalibrationRun: ObservableObject {
    let text = CalibrationText.text(for: KeyboardLayout.named(SharedStore.layout).language)
    @Published var at = 0
    @Published var result = ""
    @Published var saved = SavedCalibration()
    private var touches: [TouchModel.Touch] = []

    init() { restart() }

    func restart() {
        (at, touches, saved) = (0, [], SavedCalibration())
        let layout = KeyboardLayout.named(SharedStore.layout)
        result = saved.offsets.isEmpty ? "No calibration yet."
            : saved.layout != layout ? "The calibration in use is for the \(saved.layout.name) letters. One saved for \(layout.name) replaces it."
            : saved.rounds == 0 ? "A calibration is in use, from before touches were kept. The next one saved replaces it."
            : "A calibration is in use. Typing the text again adds to it."
    }

    func remove() {
        (SharedStore.calibration, SharedStore.calibrationTouches, SharedStore.calibrationRounds) = ([:], [], 0)
        restart()
    }

    func landed(_ point: CGPoint, frames: [String: CGRect]) {
        let characters = Array(text)
        guard at < characters.count else { return }
        let aimed = characters[at] == " " ? "space" : String(characters[at])
        guard let frame = frames[aimed] else { return }
        // A touch far from the aimed key was meant for something else (shift, a slip of the eye): the text waits.
        guard frame.insetBy(dx: -30, dy: -30).contains(point) else { return }
        if aimed != "space" { touches.append(.init(aimed: aimed, x: point.x, y: point.y)) }
        at += 1
        if at == characters.count { finish(frames) }
    }

    private func finish(_ frames: [String: CGRect]) {
        let keys = frames.mapValues { TouchModel.Key(x: $0.midX, y: $0.midY, width: $0.width, height: $0.height) }
        // Earlier rounds count too, if they were typed on the same letters.
        let same = saved.layout == KeyboardLayout.named(SharedStore.layout)
        let earlier = same ? saved.touches : []
        let all = earlier.compactMap { touch in keys[touch.aimed].map { TouchModel.Touch(aimed: touch.aimed, x: $0.x + touch.x, y: $0.y + touch.y) } } + touches
        let fitted = TouchModel.fit(all, keys: keys)
        let plain = TouchModel.wrong(all, keys: keys, offsets: [:])
        let lifted = TouchModel.wrong(all, keys: keys, offsets: [:], fallback: .init(dx: 0, dy: Double(SharedStore.touchLift)))
        let checked = TouchModel.wrongCrossChecked(all, keys: keys)
        let mean = fitted[TouchModel.every] ?? .init(dx: 0, dy: 0)
        // A calibration that gives more wrong keys than none, on touches it has not seen, would make typing worse.
        guard checked <= plain else {
            result = "Not saved. Of \(all.count) touches, the wrong key would have come from \(plain) with no correction and \(checked) with a calibration like this one, so it would not help. Typing the text again may give another result.\(earlier.isEmpty ? "" : " The calibration from before is unchanged. If you now hold the phone in another way, remove it first.")"
            return
        }
        SharedStore.calibration = fitted.mapValues { CGPoint(x: $0.dx, y: $0.dy) }
        SharedStore.calibrationLayout = SharedStore.layout
        SharedStore.calibrationTouches = earlier + touches.compactMap { touch in keys[touch.aimed].map { TouchModel.Touch(aimed: touch.aimed, x: touch.x - $0.x, y: touch.y - $0.y) } }
        SharedStore.calibrationRounds = (same ? saved.rounds : 0) + 1
        saved = SavedCalibration()
        result = "Saved. Of \(all.count) touches, the wrong key would have come from \(plain) with no correction\(SharedStore.touchLift == 0 ? "" : ", \(lifted) with the fixed \(SharedStore.touchLift) pt") and \(checked) with a calibration like this one (each half judged by the other half). On average you land \(Int(mean.dx.rounded())) pt to the right of and \(Int(mean.dy.rounded())) pt below the key's centre."
        #if DEBUG
        // Debug builds keep the touches, to compare ways of choosing the key later.
        let lines = touches.map { "\($0.aimed) \($0.x) \($0.y)" } + frames.sorted { $0.key < $1.key }.map { "# \($0.key) \($0.value.minX) \($0.value.minY) \($0.value.width) \($0.value.height)" }
        let file = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("calibration-touches.txt")
        try? lines.joined(separator: "\n").write(to: file, atomically: true, encoding: .utf8)
        #endif
    }
}

private struct CalibrationKeyboard: UIViewControllerRepresentable {
    let landed: (CGPoint, [String: CGRect]) -> Void

    func makeUIViewController(context: Context) -> KeyboardViewController {
        let keyboard = KeyboardViewController()
        keyboard.typesNowhere = true
        keyboard.landed = landed
        return keyboard
    }
    func updateUIViewController(_ keyboard: KeyboardViewController, context: Context) {}
}
