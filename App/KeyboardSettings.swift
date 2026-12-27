import SwiftUI

/// Everything about the keyboard, on a page of its own so that the first page stays about the items.
struct KeyboardSettings: View {
    @State private var keyboardHaptics = SharedStore.haptics
    @State private var keyboardLayout = SharedStore.layout
    @State private var typesOnTouch = SharedStore.typesOnTouch
    @State private var touchLift = SharedStore.touchLift
    @State private var calibrating = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Picker("Keyboard letters", selection: $keyboardLayout) {
                    ForEach(KeyboardLayout.all, id: \.name) { Text($0.name).tag($0.name) }
                }
                .onChange(of: keyboardLayout) { SharedStore.layout = keyboardLayout }
                Toggle("Keys type at the touch", isOn: $typesOnTouch)
                    .onChange(of: typesOnTouch) { SharedStore.typesOnTouch = typesOnTouch }
                Text("On, a key types as soon as the finger lands, which answers quickest. Off, it types when the finger lifts, as the system keyboard does, and a finger can slide to the next key first.")
                    .font(.footnote).foregroundStyle(.secondary)
                Stepper("Aim \(touchLift) pt above the touch", value: $touchLift, in: 0...12)
                    .onChange(of: touchLift) { SharedStore.touchLift = touchLift }
                Text("A finger lands a little below the key it aims at. Raise this if you often get the key below the one you meant, lower it if you get the one above.")
                    .font(.footnote).foregroundStyle(.secondary)
                Button("Fit the keyboard to your touch") { calibrating = true }
                    .fullScreenCover(isPresented: $calibrating) { Calibration() }
                Text("You type a short text, and the keyboard learns where your touches land on each key. This replaces the fixed distance above.")
                    .font(.footnote).foregroundStyle(.secondary)
                Toggle("Keyboard haptics", isOn: $keyboardHaptics)
                    .onChange(of: keyboardHaptics) { SharedStore.haptics = keyboardHaptics }
                Text("Haptics also need Allow Full Access for the keyboard, under Settings › General › Keyboard › Keyboards › Orna Goggles. Nothing else does, and we suggest leaving Full Access off unless you want haptics. The keyboard has no network code and sends nothing anywhere.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .padding()
        }
        .navigationTitle("Keyboard")
    }
}
