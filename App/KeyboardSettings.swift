import SwiftUI

/// Everything about the keyboard, on a page of its own so that the first page stays about the items.
struct KeyboardSettings: View {
    @State private var keyboardHaptics = SharedStore.haptics
    @State private var keyboardLayout = SharedStore.layout
    @State private var typesOnTouch = SharedStore.typesOnTouch
    @State private var touchLift = SharedStore.touchLift
    @State private var calibrating = false
    @State private var autocorrect = SharedStore.autocorrect
    @State private var sounds = SharedStore.sounds

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                // In a stack a menu picker shows no label of its own, so the row is given one.
                LabeledContent("Keyboard letters") {
                    Picker("Keyboard letters", selection: $keyboardLayout) {
                        ForEach(KeyboardLayout.all, id: \.name) { Text($0.name).tag($0.name) }
                    }
                }
                .onChange(of: keyboardLayout) {
                    SharedStore.layout = keyboardLayout
                    FrameSink.note("setting keyboard letters: \(keyboardLayout)")
                }
                Toggle("Keys type at the touch", isOn: $typesOnTouch)
                    .onChange(of: typesOnTouch) {
                        SharedStore.typesOnTouch = typesOnTouch
                        FrameSink.note("setting keys type at the touch: \(typesOnTouch ? "on" : "off")")
                    }
                Text("On, a key types as soon as the finger lands, which answers quickest. Off, it types when the finger lifts, as the system keyboard does, and a finger can slide to the next key first.")
                    .lookFont(.footnote).foregroundStyle(.secondary)
                Stepper("Aim \(touchLift) pt above the touch", value: $touchLift, in: 0...12)
                    .onChange(of: touchLift) { SharedStore.touchLift = touchLift }
                    // Stepped to a value a point at a time, so the line is written when the page is left.
                    .noteEdit("setting aim above the touch: \(Double(touchLift)) pt", of: touchLift, editing: true)
                Text("A finger lands a little below the key it aims at. Raise this if you often get the key below the one you meant, lower it if you get the one above.")
                    .lookFont(.footnote).foregroundStyle(.secondary)
                Button("Calibrate keyboard to your touch") { calibrating = true }
                    .fullScreenCover(isPresented: $calibrating) { Calibration() }
                Text("You type a short text, and the keyboard learns where your touches land on each key. This replaces the fixed distance above. Each time you type it again adds to what is known.")
                    .lookFont(.footnote).foregroundStyle(.secondary)
                Toggle("Correct misspelt words", isOn: $autocorrect)
                    .onChange(of: autocorrect) {
                        SharedStore.autocorrect = autocorrect
                        FrameSink.note("setting correct misspelt words: \(autocorrect ? "on" : "off")")
                    }
                Text("A misspelt word is replaced when you end it with a space or a full stop, in the language of the letters above. Delete straight afterwards puts your own word back. The words of the game's item names are left alone. Words with a capital inside a sentence are taken as names and left alone.")
                    .lookFont(.footnote).foregroundStyle(.secondary)
                Toggle("Key clicks", isOn: $sounds)
                    .onChange(of: sounds) {
                        SharedStore.sounds = sounds
                        FrameSink.note("setting key clicks: \(sounds ? "on" : "off")")
                    }
                Toggle("Keyboard haptics", isOn: $keyboardHaptics)
                    .onChange(of: keyboardHaptics) {
                        SharedStore.haptics = keyboardHaptics
                        FrameSink.note("setting keyboard haptics: \(keyboardHaptics ? "on" : "off")")
                    }
                Text("Haptics also need Allow Full Access for the keyboard, under Settings › General › Keyboard › Keyboards › Orna Goggles. Nothing else does, and we suggest leaving Full Access off unless you want haptics. The keyboard has no network code and sends nothing anywhere.")
                    .lookFont(.footnote).foregroundStyle(.secondary)
            }
            .padding()
        }
        .themedPage()
        .themedTitle("Keyboard")
    }
}
