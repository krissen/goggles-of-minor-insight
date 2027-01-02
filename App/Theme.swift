import SwiftUI
import UIKit

/// The app's two looks, as chosen in the settings. The game's is the default.
enum Appearance: String, CaseIterable {
    case game, system
    static let key = "appearance"
}

/// How a page is drawn. In the system's look every piece here leaves the page as SwiftUI draws it.
enum Look {
    case game, system, terminal

    // Measured in screenshots of the game.
    static let bar = Color(red: 0x1a / 255, green: 0x15 / 255, blue: 0x12 / 255)
    static let rule = Color(red: 0x74 / 255, green: 0x6c / 255, blue: 0x65 / 255)
    // The rules' grey made lighter, so that a button's text can be read on black.
    static let tint = Color(red: 0x8a / 255, green: 0x80 / 255, blue: 0x78 / 255)
    static let phosphor = Color(red: 0.2, green: 1, blue: 0.4)

    /// The secondary colour where it has to be read as well as the rest: the system's own is under 4.5:1 on white.
    static let quiet = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? .secondaryLabel : UIColor(white: 0.43, alpha: 1) })

    static let text = "MerriweatherSansRoman-Light"
    static let headings = "CinzelDecorative-Bold"

    /// The look's font for a text style, growing with the phone's text size; nil leaves the system's.
    func font(_ style: Font.TextStyle, heading: Bool = false) -> Font? {
        switch self {
        case .system: return nil
        case .terminal: return .system(style, design: .monospaced)
        case .game:
            // The system's own sizes at the standard text size.
            let sizes: [Font.TextStyle: CGFloat] = [.title2: 22, .title3: 20, .headline: 17, .callout: 16, .subheadline: 15, .footnote: 13, .caption2: 11]
            return .custom(heading ? Self.headings : Self.text, size: sizes[style] ?? 17, relativeTo: style)
        }
    }
}

extension EnvironmentValues {
    @Entry var look = Look.system
}

/// Set once around the whole app. Only values change with the choice, so that no page is rebuilt and the player
/// stays where they are.
private struct Themed: ViewModifier {
    @AppStorage(Appearance.key) private var appearance = Appearance.game

    func body(content: Content) -> some View {
        let look: Look = appearance == .game ? .game : .system
        content
            .environment(\.look, look)
            .environment(\.font, look.font(.body))
            .tint(look == .game ? Look.tint : nil)
            .preferredColorScheme(look == .game ? .dark : nil)
    }
}

/// A list or form on the look's ground, with rows as wide as the screen.
private struct Page: ViewModifier {
    @Environment(\.look) private var look

    func body(content: Content) -> some View {
        // Air under the last row, so that the foot of a page does not sit against the tab bar.
        let page = content.contentMargins(.bottom, 20, for: .scrollContent)
        if look == .system {
            page
        } else {
            page.listStyle(.plain).scrollContentBackground(.hidden).background(.black)
        }
    }
}

private struct PageTitle: ViewModifier {
    @Environment(\.look) private var look
    let title: LocalizedStringKey
    let small: Bool

    func body(content: Content) -> some View {
        // The plain title stays for the back button; the look's own is drawn over it.
        content.navigationTitle(title)
            .navigationBarTitleDisplayMode(look == .system && !small ? .automatic : .inline)
            .toolbar {
                if look != .system {
                    ToolbarItem(placement: .principal) {
                        Text(title).font(look.font(.headline, heading: true))
                            .foregroundStyle(look == .terminal ? Look.phosphor : .white)
                            .accessibilityAddTraits(.isHeader)
                    }
                }
            }
    }
}

/// The diagnostics page as a green phosphor screen.
private struct Terminal: ViewModifier {
    @Environment(\.look) private var look

    func body(content: Content) -> some View {
        if look == .system {
            content
        } else {
            content
                .foregroundStyle(Look.phosphor)
                .tint(Color(red: 0.1, green: 0.55, blue: 0.22))
                .font(Look.terminal.font(.body))
                .environment(\.look, .terminal)
                .overlay {
                    Canvas { context, size in
                        for y in stride(from: 0, to: size.height, by: 3) {
                            context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(.black.opacity(0.25)))
                        }
                    }
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
        }
    }
}

private extension View {
    /// How a button shows that it is pressed: it sinks and dims, and takes long enough about it that a quick tap is seen.
    func pressed(_ isPressed: Bool) -> some View {
        opacity(isPressed ? 0.45 : 1)
            .scaleEffect(isPressed ? 0.93 : 1)
            .animation(.easeOut(duration: 0.12), value: isPressed)
    }
}

/// A button of the app's own style does not dim by itself when it is disabled, as the system's do.
private struct Unavailable: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View { content.opacity(isEnabled ? 1 : 0.35) }
}

/// On the black ground the list's own highlight does not show, so a row's button shows the press itself.
private struct Pressed: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(configuration.role == .destructive ? AnyShapeStyle(.red) : AnyShapeStyle(.tint))
            // The style book: only a row action has its text at the leading edge.
            .frame(maxWidth: .infinity, alignment: configuration.role == .destructive ? .center : .leading)
            .contentShape(Rectangle())
            .pressed(configuration.isPressed)
    }
}

private struct Bare: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(Rectangle()).pressed(configuration.isPressed).modifier(Unavailable())
    }
}

/// The page's main button: the system's own in its look, and in the others a filled bar that sinks while it is held.
private struct Prominent: ViewModifier {
    @Environment(\.look) private var look

    func body(content: Content) -> some View {
        if look == .system {
            content.buttonStyle(.borderedProminent)
        } else {
            content.buttonStyle(Filled())
        }
    }

    private struct Filled: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .padding(.vertical, 12).padding(.horizontal, 16)
                .foregroundStyle(.white)
                .background(.tint, in: Capsule())
                .pressed(configuration.isPressed)
                .modifier(Unavailable())
        }
    }
}

/// A page's second action, beside or under its main button: the same shape and centred text, outlined and not filled.
private struct Secondary: ViewModifier {
    @Environment(\.look) private var look

    func body(content: Content) -> some View {
        if look == .system {
            content.buttonStyle(.bordered)
        } else {
            content.buttonStyle(Outlined())
        }
    }

    private struct Outlined: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .padding(.vertical, 12).padding(.horizontal, 16)
                .foregroundStyle(configuration.role == .destructive ? AnyShapeStyle(.red) : AnyShapeStyle(.tint))
                .background(Capsule().strokeBorder(configuration.role == .destructive ? AnyShapeStyle(.red) : AnyShapeStyle(.tint)))
                .contentShape(Capsule())
                .pressed(configuration.isPressed)
                .modifier(Unavailable())
        }
    }
}

/// A page's destructive action: the second button, in red and as wide as the main one.
struct DestructiveButton: View {
    private let title: LocalizedStringKey
    private let action: () -> Void
    @Environment(\.look) private var look

    init(_ title: LocalizedStringKey, action: @escaping () -> Void) { (self.title, self.action) = (title, action) }

    var body: some View {
        Button(role: .destructive, action: action) { Text(title).frame(maxWidth: .infinity) }
            .secondaryButton().controlSize(.large).buttonRow(look)
    }
}

/// A form in the system's look. A form keeps its cards whatever the list style, so the other looks use a list.
struct ThemedForm<Content: View>: View {
    @Environment(\.look) private var look
    @ViewBuilder let content: Content

    var body: some View {
        if look == .system {
            Form { content }.themedPage().scrollDismissesKeyboard(.immediately)
        } else {
            List { content }.themedPage().buttonStyle(Pressed()).scrollDismissesKeyboard(.immediately)
        }
    }
}

/// A section's heading: in the game's look a bar between two rules. Its typeface is hard to read at length
/// and with digits, so a heading is a word or two; dates and other detail go in the text under it.
struct Heading: View {
    @Environment(\.look) private var look
    private let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) { self.title = title }

    var body: some View {
        switch look {
        case .system: Text(title)
        case .terminal: Text(title).font(look.font(.headline)).textCase(nil).foregroundStyle(Look.phosphor)
        case .game:
            Text(title).font(look.font(.headline, heading: true)).textCase(nil).foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Look.bar)
                .overlay(alignment: .top) { Look.rule.frame(height: 1) }
                .overlay(alignment: .bottom) { Look.rule.frame(height: 1) }
                .listRowInsets(EdgeInsets())
        }
    }
}

/// The heading of a part of a section, a level under `Heading`.
struct SubHeading: View {
    @Environment(\.look) private var look
    private let title: Text

    init(_ title: LocalizedStringKey) { self.title = Text(title) }
    init(verbatim title: String) { self.title = Text(verbatim: title) }

    var body: some View {
        // In the game's look it is as large as the rows under it: at the system's 15 points it read as less than they are.
        title.font(look == .game ? .custom(Look.text, size: 17, relativeTo: .subheadline) : look.font(.subheadline) ?? .subheadline).bold().foregroundStyle(.secondary).accessibilityAddTraits(.isHeader)
    }
}

private struct LookFont: ViewModifier {
    @Environment(\.look) private var look
    let style: Font.TextStyle
    let heading: Bool

    func body(content: Content) -> some View {
        content.font(look.font(style, heading: heading) ?? .system(style))
    }
}

/// A second text in a button's label. `.secondary` there dims the tint once more, to 2:1 on black, so the game's look
/// leaves it in the tint, and the system's sets it as ordinary text: its secondary grey is under 4.5:1 on white too.
private struct ButtonAside: ViewModifier {
    @Environment(\.look) private var look

    func body(content: Content) -> some View {
        content.foregroundStyle(look == .system ? AnyShapeStyle(Color.primary) : AnyShapeStyle(.tint))
    }
}

/// For a section's footer, which in the system's look keeps the style the list gives it.
private struct FooterFont: ViewModifier {
    @Environment(\.look) private var look

    func body(content: Content) -> some View {
        if look == .system {
            content
        } else {
            content.font(look.font(.footnote))
        }
    }
}

extension View {
    func footerFont() -> some View { modifier(FooterFont()) }
    func buttonAside() -> some View { modifier(ButtonAside()) }
    func prominentButton() -> some View { modifier(Prominent()) }
    func secondaryButton() -> some View { modifier(Secondary()) }
    /// A button as a row of its own, without the row's ground and separator.
    func buttonRow(_ look: Look) -> some View {
        listRowInsets(look == .system ? EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0) : EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
    /// A small choice among several in a row, such as the chart's presets.
    func chipButton() -> some View { buttonStyle(.bordered).controlSize(.small) }
    /// A filter over a list, filled while it narrows the list.
    @ViewBuilder func filterChip(on: Bool) -> some View {
        if on { buttonStyle(.borderedProminent).controlSize(.small).foregroundStyle(.black) } else { chipButton() }
    }
    /// A button drawn by what it holds, as the parts of the notice are.
    func bareButton() -> some View { buttonStyle(Bare()) }
    func themed() -> some View {
        #if DEBUG
        // A misnamed font is replaced without a word, so a debug build says so.
        assert(UIFont(name: Look.text, size: 17) != nil && UIFont(name: Look.headings, size: 17) != nil, "The bundled fonts are missing")
        #endif
        return modifier(Themed())
    }
    func themedPage() -> some View { modifier(Page()) }
    /// `small` for a title too long for the large one of iOS on a narrow phone.
    func themedTitle(_ title: LocalizedStringKey, small: Bool = false) -> some View { modifier(PageTitle(title: title, small: small)) }
    func terminalPage() -> some View { modifier(Terminal()) }
    /// In place of `font` wherever a page asks for a text style of its own.
    func lookFont(_ style: Font.TextStyle, heading: Bool = false) -> some View { modifier(LookFont(style: style, heading: heading)) }
}
