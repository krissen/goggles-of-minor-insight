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
    // In light mode all the system's keys are white.
    private static let typing = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.42, alpha: 1) : .white }
    private static let raised = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.62, alpha: 1) : .white }
    private static let pressed = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.62, alpha: 1) : UIColor(white: 0.78, alpha: 1) }
    private static let acting = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.27, alpha: 1) : .white }

    private var stack = KeyStack()
    /// Told of every touch that lands, with the frames of the keys then showing. The app's calibration listens here.
    var landed: ((CGPoint, [String: CGRect]) -> Void)?
    private var options: [String] = []
    private var showLayer: (Int) -> Void = { _ in }
    private var deleting: Timer?
    private var typedCapital = false
    private var built: KeyboardLayout?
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
    private func build(_ layout: KeyboardLayout) {
        let letterRows = layout.rows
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
        func row(_ keys: [String]) -> UIStackView {
            let row = UIStackView(arrangedSubviews: keys.map { text in
                let made = button(text) { [weak self] in
                    guard let self else { return }
                    typedCapital = shift.isSelected
                    textDocumentProxy.insertText(typedCapital && text.count == 1 ? text.uppercased() : text)
                    if !capsLock { setShift(false) }
                    // A sign is mostly a single one between letters, so the letters come back after it; digits come in runs.
                    if !text.allSatisfy(\.isNumber) { showLayer(0) }
                }
                // Only these keys pass a sliding finger on to their neighbour (see KeyStack).
                made.tag = KeyStack.typing
                // While the finger is down the key shows enlarged above it, since the finger hides the key itself.
                made.addAction(UIAction { [weak self] _ in self?.showBubble(over: made) }, for: [.touchDown, .touchDragEnter])
                made.addAction(UIAction { [weak self] _ in self?.bubble.isHidden = true },
                               for: [.touchUpInside, .touchCancel, .touchDragExit])
                if text.count == 1, let key = text.first, key.isLetter { letterKeys.append((made, key)) }
                return made
            })
            row.distribution = .fillEqually
            row.spacing = 6
            return row
        }
        func each(_ keys: String) -> [String] { keys.map { String($0) } }
        func flanked(_ keys: [String], by sides: [UIButton?]) -> UIStackView {
            let row = UIStackView(arrangedSubviews: [sides[0], row(keys), sides[1]].compactMap { $0 })
            row.spacing = 14
            for side in sides { side?.widthAnchor.constraint(equalToConstant: 44).isActive = true }
            return row
        }
        func delete() -> UIButton {
            // Deletes when the finger lands and, held, keeps deleting (see the stack's held below).
            let made = button("Delete", symbol: "delete.left", acting: true) {}
            made.addAction(UIAction { [weak self] _ in self?.textDocumentProxy.deleteBackward() }, for: .touchDown)
            made.addAction(UIAction { [weak self] _ in self?.deleting?.invalidate() }, for: [.touchUpInside, .touchCancel])
            return made
        }
        shift = button("Shift", symbol: "shift", acting: true) { [weak self] in self?.tapShift() }
        shift.changesSelectionAsPrimaryAction = false
        let middle = row(each(letterRows[1]))
        // A middle row with fewer keys than the top one is set in by half a key, as on the system keyboard.
        middle.isLayoutMarginsRelativeArrangement = true
        let inset: CGFloat = letterRows[1].count < letterRows[0].count ? 19 : 0
        middle.directionalLayoutMargins = .init(top: 0, leading: inset, bottom: 0, trailing: inset)
        // Three layers, as on the system keyboard: letters, numbers behind 123, and symbols behind #+= on the number layer.
        var show: (Int) -> Void = { _ in }
        let toSymbols = button("#+=", acting: true) { show(2) }
        let toNumbers = button("123", acting: true) { show(1) }
        let letters = UIStackView(arrangedSubviews: [row(each(letterRows[0])), middle, flanked(each(letterRows[2]), by: [shift, delete()])])
        let numbers = UIStackView(arrangedSubviews: [
            row(each("1234567890")), row(each("-/:;()") + [layout.currency] + each("&@\"")), flanked(each(".,?!'"), by: [toSymbols, delete()]),
        ])
        let symbols = UIStackView(arrangedSubviews: [
            row(each("[]{}#%^*+=")), row(each("_\\|~<>") + layout.currencies + ["•"]), flanked(each(".,?!'"), by: [toNumbers, delete()]),
        ])
        let panels = [letters, numbers, symbols]
        for panel in panels {
            panel.axis = .vertical
            panel.spacing = 11
            panel.distribution = .fillEqually
        }

        var other = UIButton()
        other = button("123", acting: true) { show(letters.isHidden ? 0 : 1) }
        show = { [weak self] shown in
            self?.bubble.isHidden = true
            for (index, panel) in panels.enumerated() { panel.isHidden = index != shown }
            other.configuration?.title = shown == 0 ? "123" : "ABC"
        }
        show(0)
        showLayer = show
        // The space bar has no word on it, as on the system keyboard.
        let space = button("space", symbol: "", acting: false) { [weak self] in self?.typeSpace() }
        let enter = button("Return", symbol: "return", acting: true) { [weak self] in self?.textDocumentProxy.insertText("\n") }
        let bottom = UIStackView(arrangedSubviews: [other, space, enter])
        bottom.spacing = 6
        other.widthAnchor.constraint(equalToConstant: 92).isActive = true
        enter.widthAnchor.constraint(equalToConstant: 92).isActive = true

        stack = KeyStack(arrangedSubviews: [top] + panels + [bottom])
        stack.isMultipleTouchEnabled = true
        stack.landed = { [weak self] point in
            guard let self, let landed else { return }
            landed(point, stack.frames())
        }
        // In a keyboard extension iOS does not deliver touches on fully transparent points, so the gaps between
        // the keys took no touches at all until they were given this faint tint.
        stack.backgroundColor = UIColor(white: 0.5, alpha: 0.02)
        stack.held = { [weak self] key in
            guard let self else { return false }
            guard key.accessibilityLabel == "Delete" else { return showMore(for: key) }
            deleting?.invalidate()
            deleting = Timer.scheduledTimer(withTimeInterval: 0.09, repeats: true) { [weak self] _ in
                self?.textDocumentProxy.deleteBackward()
                if self?.haptics == true { self?.haptic.impactOccurred() }
            }
            return false
        }
        stack.slid = { [weak self] in self?.pick(at: $0) }
        stack.lifted = { [weak self] in self?.endMore(typing: $0) }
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
            numbers.heightAnchor.constraint(equalTo: letters.heightAnchor),
            symbols.heightAnchor.constraint(equalTo: letters.heightAnchor),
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
        let layout = KeyboardLayout.named(SharedStore.layout)
        if layout != built { build(layout); built = layout }
        stack.typesOnTouch = SharedStore.typesOnTouch
        stack.lift = CGFloat(SharedStore.touchLift)
        stack.offsets = SharedStore.calibration
        // Read once per showing: reading the setting from its file at every key press made typing lag.
        setNeedsUpdateOfScreenEdgesDeferringSystemGestures()
        haptics = SharedStore.haptics
        if haptics { haptic.prepare() }
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.refresh() }
    }

    // The outer keys must not wait for the system to rule out one of its own edge gestures.
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { [.left, .right] }

    #if DEBUG
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        // Needs Full Access, as every write to the shared container does; without it nothing is kept.
        let file = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SharedStore.appGroup)?.appendingPathComponent("landings.txt")
        if let file, let handle = FileHandle(forWritingAtPath: file.path) ?? (FileManager.default.createFile(atPath: file.path, contents: nil) ? FileHandle(forWritingAtPath: file.path) : nil) {
            handle.seekToEndOfFile()
            handle.write(Data(KeyStack.landings.utf8))
            handle.closeFile()
            KeyStack.landings = ""
        }
    }
    #endif

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // The system holds back touches near the screen's edges to tell them from its own gestures,
        // which makes the outer keys slow. A keyboard has no use for that wait.
        view.window?.gestureRecognizers?.forEach { $0.delaysTouchesBegan = false }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        timer?.invalidate()
        deleting?.invalidate()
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
            for (key, letter) in letterKeys {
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
    private func showMore(for key: UIButton) -> Bool {
        guard let letter = key.accessibilityLabel?.first, let more = Self.more[letter] else { return false }
        // When keys type at the touch, the letter is already typed and shift already let go.
        let capital = stack.typesOnTouch ? typedCapital : shift.isSelected
        options = (String(letter) + more).map { capital ? $0.uppercased() : String($0) }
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
        pick(at: CGPoint(x: frame.midX, y: frame.midY))
        return true
    }

    private func pick(at point: CGPoint) {
        picked = min(max(Int((point.x - picker.frame.minX) / 36), 0), options.count - 1)
        for (index, label) in picker.arrangedSubviews.enumerated() { label.backgroundColor = index == picked ? .systemBlue : .clear }
    }

    private func endMore(typing: Bool) {
        picker.isHidden = true
        guard typing else { return }
        if stack.typesOnTouch { textDocumentProxy.deleteBackward() }
        textDocumentProxy.insertText(options[picked])
        if !capsLock { setShift(false) }
    }

    /// Two quick spaces after a word make a full stop, and the next letter a capital, as on the system keyboard.
    private func typeSpace() {
        showLayer(0)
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
            config?.baseBackgroundColor = key.isSelected ? .white : key.isHighlighted ? (acting ? .systemGray3 : Self.pressed) : acting ? Self.acting : Self.typing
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

/// The keys' container, which takes every touch itself and hands it to the nearest key. The keys never track
/// touches on their own: with a control per key, fast typing lost letters when fingers overlapped, slid off a key
/// or landed in a gap. The arrangement is the one tasty-imitation-keyboard calls a forwarding view.
final class KeyStack: UIStackView {
    /// Tag of the keys that type a character.
    static let typing = 1
    /// Asked when a key has been held for a while; true if the keyboard now shows the key's other letters.
    var held: (UIButton) -> Bool = { _ in false }
    /// While those letters show: where the finger is, and then whether it lifted (true) or was cancelled.
    var slid: (CGPoint) -> Void = { _ in }
    var lifted: (Bool) -> Void = { _ in }
    /// Whether a typing key types when the finger lands, not when it lifts. The player's choice.
    var typesOnTouch = false
    /// How far above the reported touch the finger is taken to aim. The player's choice.
    var lift: CGFloat = 0
    /// Where the player's touches land on each key, by the key's label, from the calibration; it replaces `lift`.
    var offsets: [String: CGPoint] = [:]
    var landed: (CGPoint) -> Void = { _ in }

    /// The keys now showing, by label.
    func frames() -> [String: CGRect] {
        Dictionary(keys(in: self).compactMap { key in key.accessibilityLabel.map { ($0, frame(of: key)) } }, uniquingKeysWith: { first, _ in first })
    }
    private func keys(in view: UIView) -> [UIButton] {
        view.subviews.filter { !$0.isHidden }.flatMap { ($0 as? UIButton).map { [$0] } ?? keys(in: $0) }
    }
    private var typed: Set<UITouch> = []

    #if DEBUG
    /// Debug builds only: kind of key, third of the keyboard, offset from the key's centre and the key's size, per touch.
    static var landings = ""
    #endif
    private var owner: [UITouch: UIButton] = [:]
    private var holds: [UITouch: DispatchWorkItem] = [:]
    private var picking: UITouch?

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { bounds.contains(point) ? self : nil }

    private func frame(of key: UIButton) -> CGRect { key.convert(key.bounds, to: self) }

    private func key(at point: CGPoint) -> UIButton? {
        // Each key is moved to where touches aimed at it land (the same rule as TouchModel.key in GogglesCore).
        func distance(_ key: UIButton) -> CGFloat {
            let offset = key.accessibilityLabel.flatMap { offsets[$0] } ?? offsets["*"] ?? CGPoint(x: 0, y: lift)
            let frame = frame(of: key).offsetBy(dx: offset.x, dy: offset.y)
            return hypot(max(frame.minX - point.x, 0, point.x - frame.maxX), max(frame.minY - point.y, 0, point.y - frame.maxY))
        }
        return keys(in: self).min { distance($0) < distance($1) }
    }

    private func press(_ key: UIButton, for touch: UITouch, sending event: UIControl.Event) {
        owner[touch] = key
        key.isHighlighted = true
        key.sendActions(for: event)
        if typesOnTouch, key.tag == Self.typing, event == .touchDown {
            key.sendActions(for: .primaryActionTriggered)
            typed.insert(touch)
        }
        let hold = DispatchWorkItem { [weak self] in
            guard let self, owner[touch] === key, held(key) else { return }
            picking = touch
        }
        holds[touch] = hold
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: hold)
    }

    private func release(_ touch: UITouch, sending event: UIControl.Event) {
        holds.removeValue(forKey: touch)?.cancel()
        guard let key = owner.removeValue(forKey: touch) else { return }
        key.isHighlighted = false
        // A key that typed when the finger landed has nothing left to do when it lifts.
        let event: UIControl.Event = typed.remove(touch) != nil && event == .touchUpInside ? .touchCancel : event
        // For a button, touchUpInside also triggers its primary action; sending that too typed every key twice.
        key.sendActions(for: event)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            // A second finger landing types the first finger's key at once, so letters keep their order
            // when the first finger lifts last.
            for other in Array(owner.keys) where other != picking { release(other, sending: .touchUpInside) }
            landed(touch.location(in: self))
            if let key = key(at: touch.location(in: self)) {
                #if DEBUG
                // Where on the key the finger landed, to see whether touches lean one way. Never which key it was.
                let frame = frame(of: key), at = touch.location(in: self)
                let kind = key.accessibilityLabel == "Delete" ? "delete" : key.tag == Self.typing ? "key" : "other"
                let side = at.x < bounds.width / 3 ? "left" : at.x < bounds.width * 2 / 3 ? "middle" : "right"
                Self.landings += "\(kind) \(side) \(Int(at.x - frame.midX)) \(Int(at.y - frame.midY)) \(Int(frame.width)) \(Int(frame.height))\n"
                #endif
                press(key, for: touch, sending: .touchDown)
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            if touch == picking { slid(touch.location(in: self)); continue }
            // A finger sliding from one typing key to the next types the one it lifts from.
            // The other keys (Clear, the name, delete) are not slid onto: they do too much for a slip.
            guard !typed.contains(touch), let old = owner[touch], old.tag == Self.typing, let new = key(at: touch.location(in: self)),
                  new !== old, new.tag == Self.typing else { continue }
            release(touch, sending: .touchDragExit)
            press(new, for: touch, sending: .touchDragEnter)
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            if touch == picking {
                picking = nil
                release(touch, sending: .touchCancel)
                lifted(true)
            } else if let key = owner[touch] {
                // A key that does something is let go of by sliding well away from it.
                let near = key.tag == Self.typing || frame(of: key).insetBy(dx: -30, dy: -30).contains(touch.location(in: self))
                release(touch, sending: near ? .touchUpInside : .touchCancel)
            }
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            if touch == picking { picking = nil; lifted(false) }
            release(touch, sending: .touchCancel)
        }
    }
}
