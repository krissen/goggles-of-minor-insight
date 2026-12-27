import SwiftUI

extension View {
    /// One line in the diagnostics log when the editing of a value is over, and only if the value differs from what
    /// it was as the editing began. Editing lasts while `editing` is true; leaving the page ends it too.
    func noteEdit<Value: Equatable>(_ line: String, of value: Value, editing: Bool) -> some View {
        modifier(NotedEdit(line: line, value: value, editing: editing))
    }
}

private struct NotedEdit<Value: Equatable>: ViewModifier {
    let line: String
    let value: Value
    let editing: Bool
    @State private var before: Value?

    func body(content: Content) -> some View {
        content
            .onAppear { if editing { before = value } }
            .onChange(of: editing) { if editing { before = value } else { end() } }
            .onDisappear(perform: end)
    }

    private func end() {
        if let before, before != value { FrameSink.note(line) }
        before = nil
    }
}
