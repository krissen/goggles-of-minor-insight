// The keyboard shows the name of the item the app last assessed and inserts it into the active text field.
// It needs no Full Access: it only reads the App Group container. Full Access is asked for so that those
// who want haptics can turn it on; iOS gives a keyboard no haptics without it.

import UIKit

final class KeyboardViewController: UIInputViewController {
    private var timer: Timer?
    private var insert = UIButton()
    private var shift = UIButton()
    private var letterKeys: [(key: UIButton, letter: Character)] = []
    private let haptic = UIImpactFeedbackGenerator(style: .light)
    private let bubble = UILabel()

    // The system keyboard's two greys: one for the keys that type, a darker one for the keys that do something.
    // In light mode the system's keys are a faint wash over the background, and the two kinds differ very little.
    private static let typing = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.42, alpha: 1) : UIColor(white: 1, alpha: 0.75) }
    private static let raised = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.62, alpha: 1) : .white }
    private static let acting = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.27, alpha: 1) : UIColor(white: 1, alpha: 0.45) }

    private var stack = KeyStack()
    private var typedCapital = false
    private var built: [String] = []
    private var lastSpace = Date.distantPast
    private var lastShift = Date.distantPast
    private var capsLock = false
    private var shiftImage = "shift"
    private var haptics = false
    private let picker = UIStackView()
    private var picked = 0

    /// The letters a long press on a key offers, as on the system keyboard.
    private static let more: [Character: String] = [
        "a": "àáâäæãåā", "e": "èéêëēėę", "i": "îïíīįì", "o": "ôöòóœøōõ", "u": "ûüùúū",
        "c": "çćč", "n": "ñń", "s": "ßśš", "y": "ÿ", "z": "žźż", "l": "ł",
    ]

    /// Builds the keys for the letter rows of the language chosen in the app.
    private func build(_ letterRows: [String]) {
        stack.removeFromSuperview()
        letterKeys = []
        // The top row stands where the system keyboard has its suggestions: the name itself is the key that inserts it.
        insert = button("", acting: true) { [weak self] in
            // No name means no assessed item on screen; inserting anything else would misname the item.
            if let name = SharedStore.read()?.name, !name.isEmpty { self?.textDocumentProxy.insertText(name) }
        }
        insert.configuration?.titleLineBreakMode = .byTruncatingMiddle
        // A keyboard cannot select text in the app it types into, so the field is emptied instead.
        let clear = button("Clear", acting: true) { [weak self] in self?.clearField() }
        clear.widthAnchor.constraint(equalToConstant: 70).isActive = true
        let top = UIStackView(arrangedSubviews: [clear, insert])
        top.spacing = 6

        // Laid out as the system keyboard, so that it need not be switched for searching and small edits.
        // shortcut: no autocorrect or word suggestions; add them if the keyboard is used for more than names and searches
        func row(_ keys: String) -> UIStackView {
            let row = UIStackView(arrangedSubviews: keys.map { key in
                // Typed when the finger lands, not when it lifts: at speed fingers overlap and slide, and a key
                // that waited for its finger to lift lost letters ("Dt" for "Det").
                let made = button(String(key)) {}
                made.addAction(UIAction { [weak self] _ in
                    guard let self else { return }
                    typedCapital = shift.isSelected
                    textDocumentProxy.insertText(typedCapital ? key.uppercased() : String(key))
                    if !capsLock { setShift(false) }
                }, for: .touchDown)
                if Self.more[key] != nil {
                    made.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(pickMore)))
                }
                // While the finger is down the key shows enlarged above it, since the finger hides the key itself.
                made.addAction(UIAction { [weak self] _ in self?.showBubble(over: made) }, for: [.touchDown, .touchDragEnter])
                made.addAction(UIAction { [weak self] _ in
                    self?.bubble.isHidden = true
                    // A key held down while shift changed kept its old case (see setShift); it follows once it is let go.
                    DispatchQueue.main.async {
                        guard let self else { return }
                        let title = self.shift.isSelected ? key.uppercased() : String(key)
                        if made.configuration?.title != title { made.configuration?.title = title }
                    }
                }, for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit])
                if key.isLetter { letterKeys.append((made, key)) }
                return made
            })
            row.distribution = .fillEqually
            row.spacing = 6
            return row
        }
        func flanked(_ keys: String, by sides: [UIButton?]) -> UIStackView {
            let row = UIStackView(arrangedSubviews: [sides[0], row(keys), sides[1]].compactMap { $0 })
            row.spacing = 14
            for side in sides { side?.widthAnchor.constraint(equalToConstant: 44).isActive = true }
            return row
        }
        func delete() -> UIButton {
            button("Delete", symbol: "delete.left", acting: true) { [weak self] in self?.textDocumentProxy.deleteBackward() }
        }
        shift = button("Shift", symbol: "shift", acting: true) { [weak self] in self?.tapShift() }
        shift.changesSelectionAsPrimaryAction = false
        let middle = row(letterRows[1])
        // A middle row with fewer keys than the top one is set in by half a key, as on the system keyboard.
        middle.isLayoutMarginsRelativeArrangement = true
        let inset: CGFloat = letterRows[1].count < letterRows[0].count ? 19 : 0
        middle.directionalLayoutMargins = .init(top: 0, leading: inset, bottom: 0, trailing: inset)
        let letters = UIStackView(arrangedSubviews: [row(letterRows[0]), middle, flanked(letterRows[2], by: [shift, delete()])])
        let signs = UIStackView(arrangedSubviews: [row("1234567890"), row("-/:;()&@\"+"), flanked(".,?!'%", by: [nil, delete()])])
        signs.isHidden = true
        for panel in [letters, signs] {
            panel.axis = .vertical
            panel.spacing = 11
            panel.distribution = .fillEqually
        }

        var other = UIButton()
        other = button("123", acting: true) { [weak letters, weak signs] in
            letters?.isHidden.toggle()
            signs?.isHidden.toggle()
            other.configuration?.title = letters?.isHidden == true ? "ABC" : "123"
        }
        let space = button("space") { [weak self] in self?.typeSpace() }
        let enter = button("Return", symbol: "return", acting: true) { [weak self] in self?.textDocumentProxy.insertText("\n") }
        let bottom = UIStackView(arrangedSubviews: [other, space, enter])
        bottom.spacing = 6
        other.widthAnchor.constraint(equalToConstant: 92).isActive = true
        enter.widthAnchor.constraint(equalToConstant: 92).isActive = true

        stack = KeyStack(arrangedSubviews: [top, letters, signs, bottom])
        stack.isLayoutMarginsRelativeArrangement = true
        stack.directionalLayoutMargins = .init(top: 8, leading: 4, bottom: 4, trailing: 4)
        stack.axis = .vertical
        stack.spacing = 11
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stack.topAnchor.constraint(equalTo: view.topAnchor),
            stack.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            letters.heightAnchor.constraint(equalToConstant: 151),
            signs.heightAnchor.constraint(equalTo: letters.heightAnchor),
            top.heightAnchor.constraint(equalToConstant: 38),
            bottom.heightAnchor.constraint(equalToConstant: 43),
        ])

        // Lighter than the keys and with a shadow, so that it stands out from the row it covers.
        bubble.font = .systemFont(ofSize: 38)
        bubble.textAlignment = .center
        bubble.layer.cornerRadius = 10
        bubble.layer.shadowOpacity = 0.6
        bubble.layer.shadowRadius = 7
        bubble.layer.shadowOffset = CGSize(width: 0, height: 3)
        bubble.isHidden = true
        view.addSubview(bubble)

        picker.distribution = .fillEqually
        picker.backgroundColor = Self.raised
        picker.layer.cornerRadius = 10
        picker.layer.shadowOpacity = 0.6
        picker.layer.shadowRadius = 7
        picker.layer.shadowOffset = CGSize(width: 0, height: 3)
        picker.isHidden = true
        view.addSubview(picker)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // No switch key of our own: the system shows one, and asking whether it does (needsInputModeSwitchKey)
        // crashed the keyboard here every second time it came up, leaving it empty.
        let rows = KeyboardLayout.rows(named: SharedStore.layout)
        if rows != built { build(rows); built = rows }
        // Read once per showing: reading the setting from its file at every key press made typing lag.
        haptics = SharedStore.haptics
        if haptics { haptic.prepare() }
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.refresh() }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // The system holds back touches near the screen's edges to tell them from its own gestures,
        // which makes the outer keys slow. A keyboard has no use for that wait.
        view.window?.gestureRecognizers?.forEach { $0.delaysTouchesBegan = false }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        timer?.invalidate()
    }

    /// The letter keys show what they will type, and shift is lit while it is on, as on the system keyboard.
    private func setShift(_ on: Bool) {
        // Called after every letter: redrawing all the keys when nothing changes made typing lag.
        let image = capsLock ? "capslock.fill" : on ? "shift.fill" : "shift"
        guard shift.isSelected != on || shiftImage != image else { return }
        shiftImage = image
        shift.isSelected = on
        shift.configuration?.image = UIImage(systemName: image)
        // Without this the keys fade to their new case one after another, which shows as a mix of cases and as lag.
        UIView.performWithoutAnimation {
            // A key under a finger is left alone: redrawing it there lost the letter when two keys overlapped,
            // as in "Dt" for "Det" typed quickly after a full stop.
            for (key, letter) in letterKeys where !key.isTracking {
                key.configuration?.title = on ? letter.uppercased() : String(letter)
                key.layoutIfNeeded()
            }
        }
    }

    /// A sentence starts with a capital where the text field asks for that, as on the system keyboard.
    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        guard !capsLock, textDocumentProxy.autocapitalizationType == .sentences else { return }
        let before = textDocumentProxy.documentContextBeforeInput ?? ""
        let starts = before.isEmpty || [". ", "! ", "? ", "\n"].contains { before.hasSuffix($0) }
        if starts != shift.isSelected, starts || before.last?.isLetter != true { setShift(starts) }
    }

    /// One tap is for the next letter only; two quick taps lock the capitals until the next tap.
    private func tapShift() {
        let quick = Date().timeIntervalSince(lastShift) < 0.4
        lastShift = Date()
        let wasLocked = capsLock
        capsLock = !wasLocked && quick
        setShift(capsLock || (!wasLocked && !quick && !shift.isSelected))
    }

    /// A long press shows the key's other letters; the finger slides to one and lifts to type it.
    @objc private func pickMore(_ press: UILongPressGestureRecognizer) {
        guard let key = press.view as? UIButton, let letter = key.accessibilityLabel?.first, let more = Self.more[letter] else { return }
        let options = (String(letter) + more).map { typedCapital ? $0.uppercased() : String($0) }
        switch press.state {
        case .began:
            // The key typed its own letter when the finger landed; the choice replaces it.
            textDocumentProxy.deleteBackward()
            bubble.isHidden = true
            picker.arrangedSubviews.forEach { $0.removeFromSuperview() }
            for option in options {
                let label = UILabel()
                label.text = option
                label.textAlignment = .center
                label.font = .systemFont(ofSize: 26)
                label.layer.cornerRadius = 7
                label.layer.masksToBounds = true
                picker.addArrangedSubview(label)
            }
            let frame = key.convert(key.bounds, to: view)
            let width = CGFloat(options.count) * 36
            picker.frame = CGRect(x: min(max(frame.midX - 18, 2), view.bounds.width - width - 2), y: max(frame.minY - 56, 0), width: width, height: 52)
            picker.isHidden = false
            fallthrough
        case .changed:
            picked = min(max(Int(press.location(in: picker).x / 36), 0), options.count - 1)
            for (index, label) in picker.arrangedSubviews.enumerated() { label.backgroundColor = index == picked ? .systemBlue : .clear }
        case .ended:
            textDocumentProxy.insertText(options[picked])
            picker.isHidden = true
        default:
            textDocumentProxy.insertText(options[0])
            picker.isHidden = true
        }
    }

    /// Two quick spaces after a word make a full stop, and the next letter a capital, as on the system keyboard.
    private func typeSpace() {
        let before = textDocumentProxy.documentContextBeforeInput ?? ""
        let quick = Date().timeIntervalSince(lastSpace) < 0.7
        lastSpace = Date()
        guard quick, before.hasSuffix(" "), let last = before.dropLast().last, last.isLetter || last.isNumber || last == "%" else {
            return textDocumentProxy.insertText(" ")
        }
        textDocumentProxy.deleteBackward()
        textDocumentProxy.insertText(". ")
        lastSpace = .distantPast
        setShift(true)
    }

    private func showBubble(over key: UIButton) {
        let frame = key.convert(key.bounds, to: view)
        bubble.text = key.configuration?.title
        // Kept inside the keyboard's own view: a keyboard cannot draw outside it.
        let width = frame.width * 1.6
        bubble.frame = CGRect(x: min(max(frame.midX - width / 2, 2), view.bounds.width - width - 2), y: max(frame.minY - 56, 0), width: width, height: 58)
        bubble.layer.backgroundColor = Self.raised.resolvedColor(with: traitCollection).cgColor
        bubble.isHidden = false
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

    private func button(_ title: String, symbol: String? = nil, acting: Bool = false, action: @escaping () -> Void) -> UIButton {
        var config = UIButton.Configuration.filled()
        if let symbol { config.image = UIImage(systemName: symbol) } else { config.title = title }
        config.contentInsets = .zero
        config.background.cornerRadius = 6
        config.cornerStyle = .fixed
        let size: CGFloat = title.count == 1 ? 24 : 16
        config.titleTextAttributesTransformer = .init { var text = $0; text.font = .systemFont(ofSize: size); return text }
        let button = UIButton(configuration: config, primaryAction: UIAction { _ in action() })
        button.accessibilityLabel = title
        // A pressed key lightens, and a key that is on (shift) turns white.
        button.configurationUpdateHandler = { key in
            var config = key.configuration
            config?.baseBackgroundColor = key.isSelected ? .white : key.isHighlighted ? (acting ? .systemGray2 : Self.raised) : acting ? Self.acting : Self.typing
            config?.baseForegroundColor = key.isSelected ? .black : .label
            key.configuration = config
        }
        // Felt when the finger lands, not when it lifts. Off unless the player turns it on in the app.
        button.addAction(UIAction { [weak self] _ in
            guard let self, haptics else { return }
            haptic.impactOccurred()
            haptic.prepare()
        }, for: .touchDown)
        return button
    }
}

/// The keys' container. A touch between two keys goes to the nearest one, as on the system keyboard:
/// with gaps that typed nothing, fast typing lost letters.
final class KeyStack: UIStackView {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard let hit = super.hitTest(point, with: event), !(hit is UIButton) else { return super.hitTest(point, with: event) }
        func keys(in view: UIView) -> [UIButton] {
            view.subviews.filter { !$0.isHidden }.flatMap { ($0 as? UIButton).map { [$0] } ?? keys(in: $0) }
        }
        func distance(_ key: UIButton) -> CGFloat {
            let frame = key.convert(key.bounds, to: self)
            return hypot(max(frame.minX - point.x, 0, point.x - frame.maxX), max(frame.minY - point.y, 0, point.y - frame.maxY))
        }
        return keys(in: self).min { distance($0) < distance($1) }.flatMap { distance($0) < 16 ? $0 : hit }
    }
}
