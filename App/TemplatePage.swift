import GogglesCore
import SwiftUI

/// The name template, built from blocks: a live preview, the blocks in their order and the blocks there are to add.
struct TemplatePage: View {
    @ObservedObject var capture: Capture
    @AppStorage(FrameSink.templateKey) private var template = NameTemplate.standard
    @AppStorage(QualityChoice.key) private var choice = QualityChoice.lowest
    @State private var name = NameBlocks("")
    @State private var editing = EditMode.inactive
    /// Whether a text of the player's own is being typed.
    @FocusState private var typing: Bool

    var body: some View {
        ThemedForm {
            Section(header: Heading("Preview")) {
                let shown = NameTemplate.render(template, scan: capture.lastScan ?? .sample, quality: choice)
                Text(verbatim: shown)
                if !NameTemplate.fits(shown) {
                    Text("Longer than the \(NameTemplate.limit) characters the game takes. An emoji counts as two or more.")
                        .lookFont(.footnote).foregroundStyle(.orange)
                }
                if capture.lastScan == nil { Text("An example, until an item has been read.").lookFont(.footnote).foregroundStyle(.secondary) }
            }
            Section {
                if editing.isEditing {
                    ForEach($name.blocks) { $block in
                        switch block.kind {
                        case .variable: Text(verbatim: block.text).monospaced()
                        case .space: Text("Space").foregroundStyle(.secondary)
                        case .text:
                            TextField("Your text", text: $block.text)
                                .focused($typing)
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.never)
                        }
                    }
                    .onMove { name.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { name.remove(atOffsets: $0) }
                } else {
                    // Read as the name is: the blocks side by side, a space as the mark typesetters use for one.
                    Flow {
                        ForEach(name.blocks) { block in
                            Text(verbatim: block.kind == .space ? "␣" : block.text.isEmpty ? "…" : block.text)
                                .monospaced()
                                .foregroundStyle(block.kind == .variable ? .primary : .secondary)
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
                                .accessibilityLabel(block.kind == .space ? String(localized: "Space") : block.text)
                                // Held, a block can be dragged onto another and takes its place.
                                .draggable(String(block.id))
                                .dropDestination(for: String.self) { ids, _ in
                                    guard let from = name.blocks.firstIndex(where: { String($0.id) == ids.first }),
                                          let to = name.blocks.firstIndex(where: { $0.id == block.id }), from != to else { return false }
                                    name.move(fromOffsets: [from], toOffset: to > from ? to + 1 : to)
                                    return true
                                }
                        }
                    }
                    .padding(.vertical, 4)
                }
            } header: {
                Heading("Name")
            } footer: {
                Text("Hold a block to drag it to another place. Tap Edit to remove a block or change its text.").footerFont()
            }
            Section {
                // Not among the blocks: there they looked like blocks that would not move.
                Menu("Presets") {
                    ForEach(NameTemplate.presets, id: \.self) { preset in
                        Button(preset) { template = preset }
                    }
                }
            } header: {
                Heading("Start from")
            }
            Section(header: Heading("Add a value")) {
                ForEach(NameTemplate.variables, id: \.name) { variable in
                    Button {
                        name.add("{\(variable.name)}", as: .variable)
                    } label: {
                        VStack(alignment: .leading) {
                            Text(verbatim: "{\(variable.name)}").monospaced()
                            Text(variable.meaning).lookFont(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Section(header: Heading("Add text")) {
                Button("A space") { name.add(" ", as: .space) }
                // The two separators found in players' own names; any other is typed as a text.
                Button("A slash") { name.add(" / ", as: .text) }
                Button("A hyphen") { name.add(" - ", as: .text) }
                // A new text has to be typed, which is done in the list.
                Button("Text of your own") { name.add("", as: .text); editing = .active }
            }
        }
        .themedTitle("Name template")
        .toolbar { EditButton() }
        // A block added or a preset chosen changes the page further up, out of sight on a small phone.
        .sensoryFeedback(.selection, trigger: template)
        .environment(\.editMode, $editing)
        // Also when the template is set from elsewhere: a preset, or an import while this page stays open.
        .onChange(of: template, initial: true) { old, new in
            // The first call, as the page appears, is no change.
            // What is typed gets one line when it is over, not one for each letter.
            if old != new, !typing { FrameSink.note("setting name template changed") }
            if name.template != template { name = NameBlocks(template) }
        }
        .onChange(of: name) { template = name.template }
        .noteEdit("setting name template changed", of: template, editing: typing)
    }
}

/// Lays its views out like words: side by side, on a new line when the row is full.
private struct Flow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = place(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: proposal.width ?? rows.width, height: rows.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, at) in zip(subviews, place(subviews, width: bounds.width).points) {
            view.place(at: CGPoint(x: bounds.minX + at.x, y: bounds.minY + at.y), proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }

    private func place(_ subviews: Subviews, width: CGFloat) -> (points: [CGPoint], width: CGFloat, height: CGFloat) {
        var points: [CGPoint] = [], x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            // A block wider than the row, as a long text or at a large text size, is held to the row and wraps inside.
            let size = view.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0, x + size.width > width { (x, y, row) = (0, y + row + spacing, 0) }
            points.append(CGPoint(x: x, y: y))
            (x, row, widest) = (x + size.width + spacing, max(row, size.height), max(widest, x + size.width))
        }
        return (points, widest, y + row)
    }
}
