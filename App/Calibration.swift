import GogglesCore
import SwiftUI
import UIKit

/// Fits the keyboard to the player's touch: a text is typed on the keyboard, shown here inside the app, and
/// since the text is known, so is the key each touch aimed at. Nothing typed anywhere else is ever recorded.
struct Calibration: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var run = CalibrationRun()
    @State private var asksRemoval = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 12) {
                    Text("Calibrate keyboard to your touch").lookFont(.title3, heading: true)
                    Text("Type the text below at your usual speed, holding the phone as you usually do. Do not correct anything: a touch that misses still counts, and the text moves on.")
                        .lookFont(.footnote).foregroundStyle(.secondary)
                    Text("\(Text(run.text.prefix(run.at)).foregroundStyle(.secondary))\(Text(run.text.dropFirst(run.at)).bold())")
                        .font(.callout.monospaced())
                        .padding(10)
                        .frame(maxWidth: .infinity)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(.secondary))
                    Text(run.result).lookFont(.footnote).frame(maxWidth: .infinity, alignment: .leading)
                    if !run.saved.offsets.isEmpty { CalibrationSummary(saved: run.saved) }
                    HStack {
                        if run.at > 0 { Button(run.at == run.text.count ? "Another round" : "Start over") { run.restart() }.secondaryButton() }
                        Button("Done") { dismiss() }.prominentButton()
                    }
                    // On a row of its own, away from the ones used every time.
                    if !run.saved.offsets.isEmpty {
                        Button("Remove calibration", role: .destructive) { asksRemoval = true }
                            .secondaryButton()
                            .confirmationDialog("Remove calibration?", isPresented: $asksRemoval, titleVisibility: .visible) {
                                Button("Remove", role: .destructive) { run.remove() }
                            } message: {
                                Text("The calibration on this phone will be removed.")
                            }
                    }
                }
                .padding()
            }
            .themedPage()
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
        result = saved.offsets.isEmpty ? String(localized: "No calibration yet.")
            : saved.layout != layout ? String(localized: "The calibration in use is for the \(saved.layout.name) letters. One saved for \(layout.name) replaces it.")
            : saved.rounds == 0 ? String(localized: "A calibration is in use, from before touches were kept. The next one saved replaces it.")
            : String(localized: "A calibration is in use. Typing the text again adds to it.")
    }

    func remove() {
        TouchModel.removeTouchesFile(in: FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0])
        let (touches, rounds) = (SharedStore.calibrationTouches.count, SharedStore.calibrationRounds)
        (SharedStore.calibration, SharedStore.calibrationTouches, SharedStore.calibrationRounds) = ([:], [], 0)
        FrameSink.note("calibration removed: \(Int(touches)) touches, \(Int(rounds)) rounds")
        restart()
        result = String(localized: "The calibration is removed.")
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
            FrameSink.note("calibration not saved: \(all.count) touches, wrong keys \(Int(plain)) without it and \(Int(checked)) with it")
            result = String(localized: "Not saved. Of \(all.count) touches, the wrong key would have come from \(plain) with no correction and \(checked) with a calibration like this one, so it would not help. Typing the text again may give another result.")
                + (earlier.isEmpty ? "" : " " + String(localized: "The calibration from before is unchanged. If you now hold the phone in another way, remove it first."))
            return
        }
        SharedStore.calibration = fitted.mapValues { CGPoint(x: $0.dx, y: $0.dy) }
        SharedStore.calibrationLayout = SharedStore.layout
        SharedStore.calibrationTouches = earlier + touches.compactMap { touch in keys[touch.aimed].map { TouchModel.Touch(aimed: touch.aimed, x: touch.x - $0.x, y: touch.y - $0.y) } }
        SharedStore.calibrationRounds = (same ? saved.rounds : 0) + 1
        FrameSink.note("calibration saved: \(all.count) touches, round \(Int(SharedStore.calibrationRounds)), wrong keys \(Int(plain)) without it and \(Int(checked)) with it")
        saved = SavedCalibration()
        let lift = SharedStore.touchLift == 0 ? "" : String(localized: ", \(lifted) with the fixed \(SharedStore.touchLift) pt")
        let x = Int(abs(mean.dx).rounded()), y = Int(abs(mean.dy).rounded())
        let across = mean.dx < 0 ? String(localized: "\(x) pt to the left of") : String(localized: "\(x) pt to the right of")
        let down = mean.dy < 0 ? String(localized: "\(y) pt above") : String(localized: "\(y) pt below")
        result = String(localized: "Saved. Of \(all.count) touches, the wrong key would have come from \(plain) with no correction\(lift) and \(checked) with a calibration like this one (each half judged by the other half). On average you land \(across) and \(down) the key's centre.")
        #if DEBUG
        // Debug builds keep the touches, to compare ways of choosing the key later.
        let lines = touches.map { "\($0.aimed) \($0.x) \($0.y)" } + frames.sorted { $0.key < $1.key }.map { "# \($0.key) \($0.value.minX) \($0.value.minY) \($0.value.width) \($0.value.height)" }
        let file = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent(TouchModel.touchesFile)
        try? lines.joined(separator: "\n").write(to: file, atomically: true, encoding: .utf8)
        #endif
    }
}

/// What the calibration rests on, and a picture of where it has moved each letter.
private struct CalibrationSummary: View {
    let saved: SavedCalibration

    var body: some View {
        // Fewer touches than this and the mean of all keys weighs more than the key's own (the weight in TouchModel.fit).
        let enough = 5
        let kept = TouchModel.withoutStrays(saved.touches)
        let counts = Dictionary(grouping: kept, by: \.aimed).mapValues(\.count)
        let letters = saved.layout.rows.joined().map(String.init)
        let few = letters.filter { counts[$0, default: 0] < enough }
        VStack(spacing: 4) {
            if saved.rounds > 0 {
                let rounds = String(localized: "\(saved.rounds) rounds"), touches = String(localized: "\(kept.count) touches")
                let stray = saved.touches.count - kept.count
                let left = stray == 0 ? "" : String(localized: ", with \(stray) stray ones left out")
                Text("Rests on \(rounds) and \(touches)\(left).")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(saved.layout.rows, id: \.self) { row in
                HStack(spacing: 1) {
                    ForEach(row.map(String.init), id: \.self) { letter in
                        key(letter, count: saved.rounds > 0 ? counts[letter, default: 0] : nil, enough: enough)
                    }
                }
            }
            Text("The dot shows where each key has been moved from its centre, drawn twice as far.")
                .foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            if saved.rounds > 0, !few.isEmpty {
                Text("Too few touches for an offset of their own, so moved mostly or wholly by the average (dashed): \(few.joined(separator: " "))")
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .font(.footnote)
    }

    /// What VoiceOver says for a key.
    private static func spoken(_ letter: String, across: Int, down: Int, count: Int?) -> String {
        let x = abs(across), y = abs(down)
        let sideways = across < 0 ? String(localized: "\(x) points left") : String(localized: "\(x) points right")
        let upright = down < 0 ? String(localized: "\(y) points up") : String(localized: "\(y) points down")
        let said = String(localized: "\(letter), moved \(sideways) and \(upright)")
        return count.map { said + ", " + String(localized: "\($0) touches") } ?? said
    }

    private func key(_ letter: String, count: Int?, enough: Int) -> some View {
        let offset = saved.offsets[letter] ?? saved.offsets[TouchModel.every] ?? .zero
        let dot = CGSize(width: min(max(2 * offset.x, -13), 13), height: min(max(2 * offset.y, -18), 18))
        let across = Int(offset.x.rounded()), down = Int(offset.y.rounded())
        return ZStack {
            RoundedRectangle(cornerRadius: 5)
                .stroke(.secondary, style: StrokeStyle(lineWidth: 1, dash: count.map { $0 < enough } == true ? [3] : []))
            Path { path in
                path.move(to: CGPoint(x: 15, y: 20))
                path.addLine(to: CGPoint(x: 15 + dot.width, y: 20 + dot.height))
            }
            .stroke(.tint, lineWidth: 1.5)
            Circle().fill(.tint).frame(width: 5, height: 5).offset(dot)
        }
        .frame(width: 30, height: 40)
        .overlay(alignment: .topLeading) { Text(verbatim: letter).padding(.leading, 3) }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.spoken(letter, across: across, down: down, count: count))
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
