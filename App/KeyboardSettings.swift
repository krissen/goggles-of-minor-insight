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
        ThemedForm {
            Section {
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
            } header: {
                Heading("Sound and feel")
            } footer: {
                Text("For haptics, also turn on Allow Full Access under Settings › General › Keyboard › Keyboards › Goggles. The app uses it for nothing else, so leave it off unless you want haptics. The keyboard has no network code and sends nothing anywhere.").footerFont()
            }
            Section {
                Toggle("Correct misspelt words", isOn: $autocorrect)
                    .onChange(of: autocorrect) {
                        SharedStore.autocorrect = autocorrect
                        FrameSink.note("setting correct misspelt words: \(autocorrect ? "on" : "off")")
                    }
                Picker("Keyboard letters", selection: $keyboardLayout) {
                    ForEach(KeyboardLayout.all, id: \.name) { Text($0.name).tag($0.name) }
                }
                .onChange(of: keyboardLayout) {
                    SharedStore.layout = keyboardLayout
                    FrameSink.note("setting keyboard letters: \(keyboardLayout)")
                }
            } header: {
                Heading("Text")
            } footer: {
                Text("A misspelt word is replaced when you end it with a space or a full stop, in the language of the keyboard letters. Delete straight afterwards puts your own word back. The words of the game's item names are left alone. Words with a capital inside a sentence are taken as names and left alone.").footerFont()
            }
            Section {
                Toggle("Keys type at the touch", isOn: $typesOnTouch)
                    .onChange(of: typesOnTouch) {
                        SharedStore.typesOnTouch = typesOnTouch
                        FrameSink.note("setting keys type at the touch: \(typesOnTouch ? "on" : "off")")
                    }
                Text("Off: a key types when the finger lifts, as on the system keyboard, so you can slide to another key first. On: it types as soon as the finger lands, which is quickest.")
                    .lookFont(.footnote).foregroundStyle(.secondary)
                Button("Calibrate keyboard to your touch") { calibrating = true }
                Text("Type a short text and the keyboard learns where you touch each key. This replaces the fixed distance below. Each time you type it again, the keyboard learns more.")
                    .lookFont(.footnote).foregroundStyle(.secondary)
                Stepper("Aim \(touchLift) pt above the touch", value: $touchLift, in: 0...12)
                    .onChange(of: touchLift) { SharedStore.touchLift = touchLift }
                    // Stepped to a value a point at a time, so the line is written when the page is left.
                    .noteEdit("setting aim above the touch: \(Double(touchLift)) pt", of: touchLift, editing: true)
                Text("A finger lands a little below the key it aims at. Raise the value if you often hit the key below, lower it if you hit the key above.")
                    .lookFont(.footnote).foregroundStyle(.secondary)
            } header: {
                Heading("Touch and aim")
            }
        }
        .fullScreenCover(isPresented: $calibrating) { Calibration() }
        .themedTitle("Keyboard")
    }
}
