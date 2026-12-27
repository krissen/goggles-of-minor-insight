// Feasibility spike keyboard: shows what the app last saw and inserts it into the active text field.
// Runs without Full Access; it only reads the App Group container.

import UIKit

final class KeyboardViewController: UIInputViewController {
    private var timer: Timer?
    private var insert = UIButton()
    private var shift = UIButton()
    private var letterKeys: [(key: UIButton, letter: Character)] = []
    private let haptic = UIImpactFeedbackGenerator(style: .light)

    override func viewDidLoad() {
        super.viewDidLoad()
        // The top row stands where the system keyboard has its suggestions: the name itself is the key that inserts it.
        insert = button("") { [weak self] in
            // No name means no assessed item on screen; inserting anything else would misname the item.
            if let name = SharedStore.read()?.name, !name.isEmpty { self?.textDocumentProxy.insertText(name) }
        }
        insert.configuration?.titleLineBreakMode = .byTruncatingMiddle
        // A keyboard cannot select text in the app it types into, so the field is emptied instead.
        let clear = button("Clear") { [weak self] in self?.clearField() }
        clear.setContentHuggingPriority(.required, for: .horizontal)
        let top = UIStackView(arrangedSubviews: [clear, insert])
        top.spacing = 6

        // Laid out as the system keyboard, so that it need not be switched for searching and small edits.
        // shortcut: English letters and a few signs, with no autocorrect or long-press; add a layout per language if that is asked for
        func row(_ keys: String, _ leading: UIButton? = nil, _ trailing: UIButton? = nil) -> UIStackView {
            let row = UIStackView(arrangedSubviews: [leading].compactMap { $0 } + keys.map { key in
                let made = button(String(key)) { [weak self] in
                    guard let self else { return }
                    textDocumentProxy.insertText(shift.isSelected ? key.uppercased() : String(key))
                    setShift(false)
                }
                if key.isLetter { letterKeys.append((made, key)) }
                return made
            } + [trailing].compactMap { $0 })
            row.distribution = .fillEqually
            row.spacing = 4
            return row
        }
        func delete() -> UIButton {
            let key = button("⌫") { [weak self] in self?.textDocumentProxy.deleteBackward() }
            key.accessibilityLabel = "Delete"
            return key
        }
        shift = button("⇧") { [weak self] in self.map { $0.setShift(!$0.shift.isSelected) } }
        shift.accessibilityLabel = "Shift"
        shift.changesSelectionAsPrimaryAction = false
        let middle = row("asdfghjkl")
        middle.isLayoutMarginsRelativeArrangement = true
        middle.directionalLayoutMargins = .init(top: 0, leading: 18, bottom: 0, trailing: 18)
        let letters = UIStackView(arrangedSubviews: [row("qwertyuiop"), middle, row("zxcvbnm", shift, delete())])
        let signs = UIStackView(arrangedSubviews: [row("1234567890"), row("-/:;()&@\"+"), row(".,?!'%", nil, delete())])
        signs.isHidden = true
        for panel in [letters, signs] {
            panel.axis = .vertical
            panel.spacing = 6
            panel.distribution = .fillEqually
        }

        var other = UIButton()
        other = button("123") { [weak letters, weak signs] in
            letters?.isHidden.toggle()
            signs?.isHidden.toggle()
            other.configuration?.title = letters?.isHidden == true ? "ABC" : "123"
        }
        let space = button("space") { [weak self] in self?.textDocumentProxy.insertText(" ") }
        let enter = button("return") { [weak self] in self?.textDocumentProxy.insertText("\n") }
        let bottom = UIStackView(arrangedSubviews: [other, space, enter])
        bottom.spacing = 4
        space.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let stack = UIStackView(arrangedSubviews: [top, letters, signs, bottom])
        stack.axis = .vertical
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 4),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -4),
            stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 6),
            stack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -4),
            letters.heightAnchor.constraint(equalToConstant: 138),
            signs.heightAnchor.constraint(equalTo: letters.heightAnchor),
            top.heightAnchor.constraint(equalToConstant: 40),
            bottom.heightAnchor.constraint(equalToConstant: 42),
        ])
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // No switch key of our own: the system shows one, and asking whether it does (needsInputModeSwitchKey)
        // crashed the keyboard here every second time it came up, leaving it empty.
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.refresh() }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        timer?.invalidate()
    }

    /// The letter keys show what they will type, as on the system keyboard.
    private func setShift(_ on: Bool) {
        shift.isSelected = on
        for (key, letter) in letterKeys { key.configuration?.title = on ? letter.uppercased() : String(letter) }
    }

    private func clearField() {
        let proxy = textDocumentProxy
        proxy.adjustTextPosition(byCharacterOffset: proxy.documentContextAfterInput?.count ?? 0)
        // The proxy shows only the text near the cursor, so delete until nothing is left before it.
        for _ in 0..<500 where proxy.hasText { proxy.deleteBackward() }
    }

    private func refresh() {
        let latest = SharedStore.read()
        let name = latest.map { $0.name.isEmpty ? "No item seen yet" : $0.name } ?? "Cannot read the shared container"
        if insert.configuration?.title != name { insert.configuration?.title = name }
    }

    private func button(_ title: String, action: @escaping () -> Void) -> UIButton {
        var config = UIButton.Configuration.gray()
        config.title = title
        let button = UIButton(configuration: config, primaryAction: UIAction { _ in action() })
        button.accessibilityLabel = title
        // A pressed key lights up, and shift stays lit while it is on.
        button.configurationUpdateHandler = { key in
            key.configuration?.baseBackgroundColor = key.isHighlighted ? .label : key.isSelected ? .systemGray : nil
            key.configuration?.baseForegroundColor = key.isHighlighted ? .systemBackground : .label
        }
        // Felt when the finger lands, not when it lifts. The app's setting turns it off.
        button.addAction(UIAction { [weak self] _ in
            if SharedStore.haptics { self?.haptic.impactOccurred() }
        }, for: .touchDown)
        return button
    }
}
