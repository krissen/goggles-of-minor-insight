import GogglesCore
import SwiftUI

/// What the app is, who makes it and what it is made with.
struct AboutView: View {
    /// The address for questions about the app, made for it.
    static let email = "goggles.gomi.app@gmail.com"
    private static let repository = "https://github.com/krissen/goggles-of-minor-insight"
    @Environment(\.openURL) private var openURL

    var body: some View {
        ThemedForm {
            Section {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        AppLogo()
                        AppName()
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        AppLogo()
                        AppName()
                    }
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                Text("GoMI is a companion app for Orna. It reads your screen and tells you whether an item is gomi (Japanese: trash) or ornate. Its keyboard can insert the name for you (\("199% Gnome's Hat")). GoMI also keeps your player record, your kingdom's wars and the raids you start. Everything happens on your phone.")
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            Section {
                Text("I am Kristian Niemi (IGN: ShaidarHaran). Made the app to scratch my own, highly subjective itches. Maybe you’ll find some of it useful, too?")
            } header: {
                Heading("Who makes it")
            }
            Section {
                link("Documentation", Self.repository + "#documentation")
                link("Report a fault", Self.repository + "/issues")
                link("Source code", Self.repository)
            } header: {
                Heading("Help")
            } footer: {
                Text("All faults in the app are mine. I will gladly fix them if I hear of them.").footerFont()
            }
            Section {
                // Discord has no lasting link to a person, so the name is copied.
                contactRow("Discord", "krissen.", "doc.on.doc") { copy("krissen.") { FrameSink.note("about: Discord name copied") } }
                contactRow("Reddit", "u/krisniem", "arrow.up.right") { open("https://www.reddit.com/user/krisniem") }
                contactRow("Bluesky", "@hurlumhei.bsky.social", "arrow.up.right") { open("https://bsky.app/profile/hurlumhei.bsky.social") }
                contactRow(String(localized: "Email"), Self.email, "arrow.up.right") { mail() }
            } header: {
                Heading("Contact")
            }
            Section {
                credit("YACO (OrnaCodex), 67au", "Assessment formulas and base stats. MIT licence.")
                credit("Orna Fight Tracker, Pokrzywnik", "The list of element words.")
                credit("Cinzel Decorative, Merriweather Sans", "Typefaces. SIL Open Font License 1.1.")
                NavigationLink("Licences") { LicencesView() }
            } header: {
                Heading("Thanks to")
            }
            Section {
                link("Privacy", Self.repository + "/blob/HEAD/docs/privacy.md")
                contactRow(String(localized: "Version"), BuildInfo.version, "doc.on.doc") { copy(BuildInfo.identity) { FrameSink.note("about: version copied") } }
            } footer: {
                Text("A fan project, not affiliated with Northern Forge Studios. The game, its names and its art belong to them. GoMI is free software under the MIT licence.").footerFont()
            }
        }
        .themedTitle("About")
    }

    private func link(_ title: LocalizedStringKey, _ address: String) -> some View {
        Button(title) { open(address) }
    }

    private func open(_ address: String) {
        FrameSink.note("about: a link opened")
        if let url = URL(string: address) { openURL(url) }
    }

    /// A phone without a mail app has nothing to open the address with, so it is copied.
    private func mail() {
        guard let url = URL(string: "mailto:\(Self.email)?subject=GoMI") else { return }
        openURL(url) { accepted in
            if accepted {
                FrameSink.note("about: a mail begun")
            } else {
                copy(Self.email) { FrameSink.note("about: no mail app, the address copied") }
            }
        }
    }

    private func copy(_ text: String, line: () -> Void) {
        UIPasteboard.general.string = text
        line()
        Notices.shared.show(Notice(String(localized: "Copied")))
    }

    /// A row that shows what it copies or where it leads; the sign at its end says which.
    private func contactRow(_ name: String, _ value: String, _ sign: String, _ tapped: @escaping () -> Void) -> some View {
        Button(action: tapped) {
            HStack {
                Text(verbatim: name)
                Spacer()
                Text(verbatim: value).foregroundStyle(.secondary)
                Image(systemName: sign).accessibilityHidden(true)
            }
        }
    }

    private func credit(_ name: String, _ what: LocalizedStringKey) -> some View {
        VStack(alignment: .leading) {
            Text(verbatim: name)
            Text(what).lookFont(.footnote).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The licences of what the app is made with, as THIRD-PARTY-NOTICES.md has them; the file is part of the app.
struct LicencesView: View {
    private let paragraphs = Bundle.main.url(forResource: "THIRD-PARTY-NOTICES", withExtension: "md")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) }.map(LicenceText.paragraphs) ?? []

    var body: some View {
        ThemedForm {
            ForEach(paragraphs.indices, id: \.self) { index in
                // Read as Markdown for the links in it; the words are the file's.
                Text((try? AttributedString(markdown: paragraphs[index], options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
                    ?? AttributedString(paragraphs[index]))
                    .lookFont(.footnote)
                    .listRowSeparator(.hidden)
            }
        }
        .themedTitle("Licences")
    }
}
