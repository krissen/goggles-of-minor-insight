import GogglesCore
import SwiftUI

/// The name template, built from blocks: a live preview, the blocks in their order and the blocks there are to add.
struct TemplatePage: View {
    @ObservedObject var capture: Capture
    @AppStorage(FrameSink.templateKey) private var template = NameTemplate.standard
    @State private var name = NameBlocks("")

    var body: some View {
        Form {
            Section(capture.lastScan == nil ? "Preview, for an example" : "Preview") {
                Text(NameTemplate.render(template, scan: capture.lastScan ?? .sample))
            }
            Section {
                ForEach($name.blocks) { $block in
                    switch block.kind {
                    case .variable: Text(block.text).monospaced()
                    case .space: Text("Space").foregroundStyle(.secondary)
                    case .text:
                        TextField("Your text", text: $block.text)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                    }
                }
                .onMove { name.move(fromOffsets: $0, toOffset: $1) }
                .onDelete { name.remove(atOffsets: $0) }
                Button("Add text") { name.add("", as: .text) }
                Button("Add a space") { name.add(" ", as: .space) }
                Menu("Presets") {
                    ForEach(NameTemplate.presets, id: \.self) { preset in
                        Button(preset) { template = preset }
                    }
                }
            } header: {
                Text("Name")
            } footer: {
                Text("Drag a block to move it and swipe it to remove it, or tap Edit.")
            }
            Section("Add a block") {
                ForEach(NameTemplate.variables, id: \.name) { variable in
                    Button {
                        name.add("{\(variable.name)}", as: .variable)
                    } label: {
                        VStack(alignment: .leading) {
                            Text("{\(variable.name)}").monospaced()
                            Text(variable.meaning).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .navigationTitle("Name template")
        .toolbar { EditButton() }
        // Also when the template is set from elsewhere: a preset, or an import while this page stays open.
        .onChange(of: template, initial: true) { if name.template != template { name = NameBlocks(template) } }
        .onChange(of: name) { template = name.template }
    }
}
