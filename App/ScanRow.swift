import SwiftUI

/// One of the things the app scans for, as a row on Start: its name, what was read last and when. What an unfinished
/// reading has left to do stands in place of what was read, with a mark. The whole row opens the thing's page.
struct ScanRow: View {
    let name: LocalizedStringKey
    let text: String
    /// Nil before anything is read.
    let when: String?
    let isLeft: Bool
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack {
                VStack(alignment: .leading) {
                    // In large type the time goes under the name, so that neither is cut.
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(name)
                            Spacer()
                            time
                        }
                        VStack(alignment: .leading) {
                            // Without this a name of two lines was cut to one.
                            Text(name).fixedSize(horizontal: false, vertical: true)
                            time
                        }
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        if isLeft { Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange) }
                        Text(verbatim: text).foregroundStyle(.secondary)
                    }
                    .lookFont(.footnote)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").lookFont(.footnote).foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .bareButton()
        // Read as one: the name, how it stands and when.
        .accessibilityLabel(Text(name))
        .accessibilityValue(Text(verbatim: [text, when].compactMap { $0 }.joined(separator: ", ")))
    }

    @ViewBuilder private var time: some View {
        if let when { Text(verbatim: when).lookFont(.footnote).foregroundStyle(.secondary) }
    }
}
