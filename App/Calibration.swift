import GogglesCore
import SwiftUI
import UIKit

/// Fits the keyboard to the player's touch: a text is typed on the keyboard, shown here inside the app, and
/// since the text is known, so is the key each touch aimed at. Nothing typed anywhere else is ever recorded.
struct Calibration: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var run = CalibrationRun()

    var body: some View {
        VStack(spacing: 16) {
            Text("Calibrate keyboard to your touch").font(.title2)
            Text("Type the text below at your usual speed, holding the phone as you usually do. Do not correct anything: a touch that misses still counts, and the text moves on.")
                .font(.footnote).foregroundStyle(.secondary)
            (Text(run.text.prefix(run.at)).foregroundColor(.secondary) + Text(run.text.dropFirst(run.at)).bold())
                .font(.title3.monospaced())
                .padding()
                .frame(maxWidth: .infinity)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(.secondary))
                // The field lies over the text: it is what the keyboard types into, and a tap on it brings the keyboard up.
                .overlay(CalibrationField(run: run))
            Text("Tap the text if the keyboard is not showing.").font(.footnote).foregroundStyle(.secondary)
            #if DEBUG
            Text(run.state).font(.caption2.monospaced()).foregroundStyle(.secondary)
            #endif
            Text(run.result).font(.footnote)
            HStack {
                Button(run.exists || run.at > 0 ? "Start over" : "Calibrate") { run.restart(); run.focus() }
                if run.exists { Button("Remove calibration") { SharedStore.calibration = [:]; run.restart() } }
                Button("Done") { dismiss() }.buttonStyle(.borderedProminent)
            }
            Spacer()
        }
        .padding()
    }
}

final class CalibrationRun: ObservableObject {
    // shortcut: English pangrams, so letters such as å, ä and ö get the mean of all keys; add a text per layout if that proves too coarse
    let text = "the quick brown fox jumps over the lazy dog. pack my box with five dozen liquor jugs. how vexingly quick daft zebras jump. sphinx of black quartz judge my vow. the five boxing wizards jump quickly."
        .replacingOccurrences(of: ".", with: "")
    @Published var at = 0
    @Published var result = SharedStore.calibration.isEmpty ? "No calibration yet." : "A calibration is in use. Typing the text again replaces it."
    @Published var exists = !SharedStore.calibration.isEmpty
    /// Debug builds show whether the field got the keyboard, to tell why when it does not come up.
    @Published var state = ""
    /// Brings the keyboard up; set by the field.
    var focus: () -> Void = {}
    private var touches: [TouchModel.Touch] = []

    func restart() {
        (at, touches) = (0, [])
        exists = !SharedStore.calibration.isEmpty
        result = SharedStore.calibration.isEmpty ? "No calibration yet." : "A calibration is in use. Typing the text again replaces it."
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
        let fitted = TouchModel.fit(touches, keys: keys)
        SharedStore.calibration = fitted.mapValues { CGPoint(x: $0.dx, y: $0.dy) }
        exists = true
        let plain = TouchModel.wrong(touches, keys: keys, offsets: [:])
        let lifted = TouchModel.wrong(touches, keys: keys, offsets: [:], fallback: .init(dx: 0, dy: Double(SharedStore.touchLift)))
        let checked = TouchModel.wrongCrossChecked(touches, keys: keys)
        let mean = fitted[TouchModel.every] ?? .init(dx: 0, dy: 0)
        result = "Saved. Of \(touches.count) touches, the wrong key would have come from \(plain) with no correction, \(lifted) with the fixed \(SharedStore.touchLift) pt, and \(checked) with a calibration like this one (each half judged by the other half). On average you land \(Int(mean.dx.rounded())) pt to the right of and \(Int(mean.dy.rounded())) pt below the key's centre."
        #if DEBUG
        // Debug builds keep the touches, to compare ways of choosing the key later.
        let lines = touches.map { "\($0.aimed) \($0.x) \($0.y)" } + frames.sorted { $0.key < $1.key }.map { "# \($0.key) \($0.value.minX) \($0.value.minY) \($0.value.width) \($0.value.height)" }
        let file = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("calibration-touches.txt")
        try? lines.joined(separator: "\n").write(to: file, atomically: true, encoding: .utf8)
        #endif
    }
}

/// A see-through field that takes the keyboard's own view as its keyboard, inside the app.
private struct CalibrationField: UIViewRepresentable {
    let run: CalibrationRun

    func makeUIView(context: Context) -> Field {
        let field = Field()
        field.keyboard.landed = { [run] in run.landed($0, frames: $1) }
        run.focus = { [weak field] in field?.focus() }
        field.report = { [run] in run.state = $0 }
        field.addGestureRecognizer(UITapGestureRecognizer(target: field, action: #selector(Field.focus)))
        return field
    }
    func updateUIView(_ field: Field, context: Context) {}

    final class Field: UIView, UIKeyInput {
        let keyboard: KeyboardViewController = {
            let keyboard = KeyboardViewController()
            // Inside an app an input view has no height of its own unless it may size itself from its keys.
            keyboard.inputView?.allowsSelfSizing = true
            return keyboard
        }()
        override var canBecomeFirstResponder: Bool { true }
        var report: (String) -> Void = { _ in }
        @objc func focus() {
            let became = becomeFirstResponder()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                guard let self else { return }
                report("asked \(became), first \(isFirstResponder), field \(Int(bounds.width))x\(Int(bounds.height)), keyboard \(Int(keyboard.view.frame.width))x\(Int(keyboard.view.frame.height)), in window \(keyboard.view.window != nil)")
            }
        }
        // Asked for once the field is on screen: asked earlier, the keyboard never came up.
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.focus() } }
        }
        override var inputViewController: UIInputViewController? { keyboard }
        var hasText: Bool { false }
        func insertText(_ text: String) {}
        func deleteBackward() {}
    }
}
