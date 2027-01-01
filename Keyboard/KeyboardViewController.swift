// The keyboard shows the name of the item the app last assessed and inserts it into the active text field.
// It needs no Full Access: it only reads the App Group container. Full Access is asked for so that those
// who want haptics can turn it on; iOS gives a keyboard no haptics without it.

import os
import UIKit

/// Every text on the keyboard goes through this.
private func keyboardText(_ key: String) -> String { KeyboardText.of(key, in: SharedStore.language) }

/// What the keyboard did, one line each, never anything typed or any name: in the shared folder with Full Access,
/// and in the extension's own Documents without it, where the app cannot read them (see docs/developer).
private enum KeyboardLog {
    private static let logger = Logger(subsystem: "io.github.krissen.goggles.keyboard", category: "keyboard")
    /// The copy of the keys inside the app, for calibration, writes nothing.
    private static let on = Bundle.main.bundlePath.hasSuffix(".appex")
    /// Why the last line was not written, for the bar; nil when it was.
    private(set) static var failure: String?
    private static var own: URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?.appending(path: KeyboardLogFile.name)
    }

    static func note(_ line: String) {
        guard on else { return }
        let own = [own].compactMap { $0 }
        guard SharedStore.diagnostics else {
            SharedStore.removeUnwantedLog(own)
            return failure = nil
        }
        logger.notice("\(line, privacy: .public)")
        let text = "\(Date().formatted(.iso8601)) \(ProcessInfo.processInfo.processIdentifier) \(line)\n"
        failure = KeyboardLogFile.append(text, to: [SharedStore.keyboardLogShared].compactMap { $0 } + own)
        if let failure { logger.error("the log is not written: \(failure, privacy: .public)") }
    }
}

final class KeyboardViewController: UIInputViewController {
    /// Tells the controllers of one process apart in the log.
    private static var made = 0
    private var number = 0
    private var probe = HangProbe()
    /// The controllers of the process not yet let go: an empty keyboard has come after one that was never hidden.
    private static let alive = NSHashTable<KeyboardViewController>.weakObjects()
    private var timer: Timer?
    private var insert = UIButton()
    private weak var clear: UIButton?
    /// The field left of the name key that says what became of the item.
    private weak var icon: UIImageView?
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
    /// Set when the keys are shown inside the app for calibration, where there is no text field to type into.
    var typesNowhere = false
    override var textDocumentProxy: UITextDocumentProxy { typesNowhere ? NoDocument.shared : super.textDocumentProxy }
    private var options: [String] = []
    private var showLayer: (Int) -> Void = { _ in }
    private var deleting: Timer?
    private var clearing: DispatchWorkItem?
    private var enter = UIButton()
    private var returnName: String?
    private var sounds = false
    private var movingCursor = false
    private var cursorAt: CGFloat?
    private var startedOnNumbers = false
    /// The kind of field the keys are set for.
    private var field: [Int?] = []
    private let checker = UITextChecker()
    /// The spelling language, or nil when autocorrection is off or the phone has no dictionary for the language.
    private var spelling: String?
    /// The latest autocorrection and what was typed after it; the next delete undoes it.
    private var corrected: (from: String, to: String, after: String)?
    private var typedCapital = false
    private var built: KeyboardLayout?
    private var barShown: String?
    private var builtLanguage: String?
    /// The game's own words, which autocorrection leaves alone.
    private var names: Set<String> = []
    private var lastSpace = Date.distantPast
    private var lastShift = Date.distantPast
    private var capsLock = false
    private var shiftImage = "shift"
    private var haptics = false
    private let picker = UIStackView()
    private var picked = 0
    /// Where the finger lay when the other letters opened, and whether it has slid from there since.
    private var rest: CGFloat?
    private var sliding = false

    /// The letters a long press on a key offers, as on the system keyboard.
    private static let more: [Character: String] = [
        "a": "àáâäæãåā", "e": "èéêëēėę", "i": "îïíīįì", "o": "ôöòóœøōõ", "u": "ûüùúū",
        "c": "çćč", "n": "ñń", "s": "ßśš", "y": "ÿ", "z": "žźż", "l": "ł",
        "0": "°", "-": "–—•", "/": "\\", "&": "§", "\"": "”“„»«", ".": "…", "?": "¿", "!": "¡", "'": "’‘`", "%": "‰",
    ]

    /// Builds the keys for the letter rows of the language chosen in the app.
    private func build(_ layout: KeyboardLayout) {
        let letterRows = layout.rows
        stack.removeFromSuperview()
        letterKeys = []
        // The top row stands where the system keyboard has its suggestions: the name itself is the key that inserts it.
        insert = button("", acting: true) { [weak self] in
            // No name means no assessed item on screen; inserting anything else would misname the item.
            guard let self, let name = SharedStore.read()?.name, !name.isEmpty else { return }
            let type = { [weak self] in
                guard let self else { return }
                textDocumentProxy.insertText(name)
                if !capsLock { setShift(false) }
            }
            if SharedStore.clearsBeforeInsert { clearField(then: type) } else { type() }
        }
        insert.configuration?.titleLineBreakMode = .byTruncatingMiddle
        // A keyboard cannot select text in the app it types into, so the field is emptied instead.
        let clear = button(keyboardText("Clear"), acting: true) { [weak self] in self?.clearField() }
        clear.widthAnchor.constraint(equalToConstant: 70).isActive = true
        // VoiceOver says the outcome with the name (see `refresh`), so the picture itself is not read.
        let icon = UIImageView()
        icon.contentMode = .center
        icon.tintColor = .label
        icon.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 17)
        icon.widthAnchor.constraint(equalToConstant: 30).isActive = true
        // In the order of `KeyboardBar.Part`.
        let top = UIStackView(arrangedSubviews: [clear, icon, insert])
        self.clear = clear
        self.icon = icon
        stack.inert = icon
        top.spacing = 6
        // Set in from the rows of keys, since the keyboard's background curves in at this height.
        top.isLayoutMarginsRelativeArrangement = true
        top.directionalLayoutMargins = .init(top: 0, leading: 8, bottom: 0, trailing: 8)

        // Laid out as the system keyboard, so that it need not be switched for searching and small edits.
        // shortcut: no word suggestions or swipe typing; add them if the keyboard is used for more than names and searches
        func row(_ keys: [String]) -> UIStackView {
            let row = UIStackView(arrangedSubviews: keys.map { text in
                let made = button(text) { [weak self] in
                    guard let self else { return }
                    typedCapital = shift.isSelected
                    lastShift = .distantPast
                    // A word ends at these signs, as it does at a space.
                    if ".,?!:;".contains(text) { autocorrect(before: text) } else { corrected = nil }
                    textDocumentProxy.insertText(typedCapital && text.count == 1 ? text.uppercased() : text)
                    if !capsLock { setShift(false) }
                    // A sign is mostly a single one between letters, so the letters come back after it; digits come in runs.
                    // Not in a field that asked for numbers: there a point or a colon sits between digits.
                    if !text.allSatisfy(\.isNumber), !startedOnNumbers { showLayer(0) }
                }
                // Only these keys pass a sliding finger on to their neighbour (see KeyStack).
                made.tag = KeyStack.typing
                // While the finger is down the key shows enlarged above it, since the finger hides the key itself.
                made.addAction(UIAction { [weak self, weak made] _ in made.map { self?.showBubble(over: $0) } }, for: [.touchDown, .touchDragEnter])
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
            let made = button("Delete", label: keyboardText("Delete"), symbol: "delete.left", acting: true) {}
            made.addAction(UIAction { [weak self] _ in self?.deleteOnce() }, for: .touchDown)
            made.addAction(UIAction { [weak self] _ in self?.deleting?.invalidate() }, for: [.touchUpInside, .touchCancel])
            return made
        }
        shift = button("Shift", label: keyboardText("Shift"), symbol: "shift", acting: true) { [weak self] in self?.tapShift() }
        shift.changesSelectionAsPrimaryAction = false
        let middle = row(each(letterRows[1]))
        // A middle row with fewer keys than the top one is set in by half a key, as on the system keyboard.
        middle.isLayoutMarginsRelativeArrangement = true
        let inset: CGFloat = letterRows[1].count < letterRows[0].count ? 19 : 0
        middle.directionalLayoutMargins = .init(top: 0, leading: inset, bottom: 0, trailing: inset)
        // Three layers, as on the system keyboard: letters, numbers behind 123, and symbols behind #+= on the number layer.
        // The keys reach the layers through the controller, which they hold weakly: holding the panels
        // themselves would keep every key alive after the keyboard is rebuilt.
        let toSymbols = button("#+=", acting: true) { [weak self] in self?.showLayer(2) }
        let toNumbers = button("123", acting: true) { [weak self] in self?.showLayer(1) }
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
        // Switches when the finger lands, so that it can slide on to a sign and lift there: that types the sign
        // and brings the letters back, as on the system keyboard.
        other = button("123", acting: true) {}
        other.tag = KeyStack.layer
        other.addAction(UIAction { [weak self, weak letters] _ in self?.showLayer(letters?.isHidden == true ? 0 : 1) }, for: .touchDown)
        showLayer = { [weak self, weak other] shown in
            self?.bubble.isHidden = true
            for (index, panel) in panels.enumerated() { panel.isHidden = index != shown }
            other?.configuration?.title = shown == 0 ? "123" : "ABC"
            other?.accessibilityLabel = shown == 0 ? keyboardText("Numbers") : keyboardText("Letters")
            // The keys of the layer now showing must be in place before the next touch looks for its key.
            self?.stack.layoutIfNeeded()
        }
        showLayer(0)
        // The space bar has no word on it, as on the system keyboard.
        let space = button("space", label: keyboardText("space"), symbol: "", acting: false) { [weak self] in self?.typeSpace() }
        enter = button("Return", label: keyboardText("Return"), symbol: "return", acting: true) { [weak self] in self?.textDocumentProxy.insertText("\n") }
        returnName = nil
        let bottom = UIStackView(arrangedSubviews: [other, space, enter])
        bottom.spacing = 6
        other.widthAnchor.constraint(equalToConstant: 92).isActive = true
        enter.widthAnchor.constraint(equalToConstant: 92).isActive = true

        stack = KeyStack(arrangedSubviews: [top] + panels + [bottom])
        stack.isMultipleTouchEnabled = true
        stack.landed = { [weak self] point in
            // Any new touch ends a clearing still under way, which would otherwise delete what is typed next.
            self?.clearing?.cancel()
            guard let self, let landed else { return }
            landed(point, stack.frames())
        }
        // In a keyboard extension iOS does not deliver touches on fully transparent points, so the gaps between
        // the keys took no touches at all until they were given this faint tint.
        stack.backgroundColor = UIColor(white: 0.5, alpha: 0.02)
        stack.held = { [weak self] key in
            guard let self else { return false }
            if key.accessibilityIdentifier == "space" {
                // Held, the space bar moves the cursor as the finger slides, and types nothing.
                (movingCursor, cursorAt) = (true, nil)
                return true
            }
            guard key.accessibilityIdentifier == "Delete" else { return showMore(for: key) }
            deleting?.invalidate()
            deleting = Timer.scheduledTimer(withTimeInterval: 0.09, repeats: true) { [weak self] _ in
                self?.textDocumentProxy.deleteBackward()
                if self?.haptics == true { self?.haptic.impactOccurred() }
            }
            return false
        }
        stack.slid = { [weak self] point in
            guard let self else { return }
            guard movingCursor else { return pick(at: point) }
            let steps = Int((point.x - (cursorAt ?? point.x)) / 9)
            cursorAt = (cursorAt ?? point.x) + CGFloat(steps) * 9
            if steps != 0 { textDocumentProxy.adjustTextPosition(byCharacterOffset: steps) }
        }
        stack.lifted = { [weak self] typing in
            guard let self else { return }
            if movingCursor { movingCursor = false } else { endMore(typing: typing) }
        }
        stack.slidBack = { [weak self] in self?.showLayer(0) }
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

    override func viewDidLoad() {
        super.viewDidLoad()
        Self.made += 1
        number = Self.made
        let others = Self.alive.allObjects.map(\.number).sorted()
        Self.alive.add(self)
        KeyboardLog.note("keyboard \(number) started, full access \(hasFullAccess), live \(others.count + 1), ends a stuck process \(SharedStore.exitsOnHang)")
        if !others.isEmpty { KeyboardLog.note("keyboard \(number) starts while \(others) live") }
        for name: Notification.Name in [.NSExtensionHostWillResignActive, .NSExtensionHostDidBecomeActive,
                                        .NSExtensionHostDidEnterBackground, .NSExtensionHostWillEnterForeground] {
            NotificationCenter.default.addObserver(self, selector: #selector(hostChanged), name: name, object: nil)
        }
    }

    deinit { KeyboardLog.note("keyboard \(number) deinit") }

    @objc private func hostChanged(_ notification: Notification) {
        KeyboardLog.note("keyboard \(number) \(notification.name.rawValue), \(state), \(drawing)")
        switch notification.name {
        case .NSExtensionHostWillResignActive: probe.host(active: false)
        case .NSExtensionHostDidBecomeActive: probe.host(active: true)
        default: break
        }
    }

    /// What can keep keys that are all there from being seen: the views up to the window, the layer and the place on screen.
    private var drawing: String {
        var chain: [String] = []
        var next: UIView? = view
        while let one = next {
            chain.append("\(type(of: one)) \(one.alpha)" + (one.isHidden ? " hidden" : ""))
            next = one.superview
        }
        let frame = view.convert(view.bounds, to: nil)
        let picture = stack.snapshotView(afterScreenUpdates: false)?.bounds.size
        return "window \(view.window.map { "\(type(of: $0))" } ?? "none"), chain \(chain.joined(separator: " < ")), "
            + "layer \(Int(view.layer.bounds.width))x\(Int(view.layer.bounds.height)), presentation layer \(view.layer.presentation() != nil), "
            + "in the window at \(Int(frame.minX)),\(Int(frame.minY)) \(Int(frame.width))x\(Int(frame.height)), "
            + "picture of the keys \(picture.map { "\(Int($0.width))x\(Int($0.height))" } ?? "none")"
    }

    /// Where the keys are, for the log: a keyboard that came up empty shows here which part is missing.
    private var state: String {
        "view \(Int(view.bounds.width))x\(Int(view.bounds.height)), in a window \(view.window != nil), hidden \(view.isHidden), "
            + "keys in the view \(stack.superview === view), stack \(Int(stack.frame.width))x\(Int(stack.frame.height)), keys \(stack.frames().count)"
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        KeyboardLog.note("keyboard \(number) memory warning, \(state)")
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // No switch key of our own: the system shows one, and asking whether it does (needsInputModeSwitchKey)
        // crashed the keyboard here every second time it came up, leaving it empty.
        let layout = KeyboardLayout.named(SharedStore.layout)
        let language = SharedStore.language
        // Keys that are not in the view any more, should the system have given it a new one, are built again.
        if layout != built || language != builtLanguage || stack.superview !== view {
            build(layout)
            (built, builtLanguage) = (layout, language)
            KeyboardLog.note("keyboard \(number) built \(layout.name)")
        }
        KeyboardLog.note("keyboard \(number) will appear, \(state)")
        barShown = nil
        stack.typesOnTouch = SharedStore.typesOnTouch
        stack.lift = CGFloat(SharedStore.touchLift)
        // A calibration belongs to the layout it was typed on: the keys of another are elsewhere.
        stack.offsets = KeyboardLayout.named(SharedStore.calibrationLayout ?? layout.name) == layout ? SharedStore.calibration : [:]
        startOver()
        field = []
        // Read once per showing: reading the setting from its file at every key press made typing lag.
        setNeedsUpdateOfScreenEdgesDeferringSystemGestures()
        haptics = SharedStore.haptics
        sounds = SharedStore.sounds
        spelling = SharedStore.autocorrect ? UITextChecker.availableLanguages.first { $0.hasPrefix(layout.language) } : nil
        names = spelling == nil ? [] : SharedStore.names
        updateReturn()
        if haptics { haptic.prepare() }
        refresh()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.refresh() }
    }

    /// Nothing carries over from the last text field.
    private func startOver() {
        (capsLock, startedOnNumbers) = (false, false)
        setShift(false)
        showLayer(0)
    }

    // The outer keys must not wait for the system to rule out one of its own edge gestures.
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { [.left, .right] }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        probe.appeared()
        // The system holds back touches near the screen's edges to tell them from its own gestures,
        // which makes the outer keys slow. A keyboard has no use for that wait.
        view.window?.gestureRecognizers?.forEach { $0.delaysTouchesBegan = false }
        KeyboardLog.note("keyboard \(number) appeared, \(state)")
        // Once more when the showing is over: the view can get its size late.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self else { return }
            KeyboardLog.note("keyboard \(number) a second on, \(state), \(drawing)")
            // The screen may show an earlier one's keys, or nothing of them: each says where it stands.
            for other in Self.alive.allObjects where other !== self {
                KeyboardLog.note("keyboard \(other.number) live beside \(number), \(other.state), \(other.drawing)")
            }
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        KeyboardLog.note("keyboard \(number) will hide, \(state), \(drawing)")
        guard let hide = probe.willHide(inWindow: view.window != nil) else { return }
        // Held on to: the system lets go of a hanging one before the moment is over.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [self] in
            guard probe.hung(hide) else { return }
            guard SharedStore.exitsOnHang else { return KeyboardLog.note("keyboard \(number) has not hidden, the switch is off") }
            KeyboardLog.note("keyboard \(number) has not hidden, ends its process")
            exit(0)
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        probe.hidden()
        KeyboardLog.note("keyboard \(number) hidden")
        timer?.invalidate()
        deleting?.invalidate()
        clearing?.cancel()
        // A touch that was down when the keyboard went away never ends; it must not type when the keyboard is back.
        stack.forget()
        (movingCursor, picker.isHidden, bubble.isHidden) = (false, true, true)
    }

    /// The letter keys show what they will type, and shift is lit while it is on, as on the system keyboard.
    private func setShift(_ on: Bool) {
        // Called after every letter: redrawing all the keys when nothing changes made typing lag.
        let image = capsLock ? "capslock.fill" : on ? "shift.fill" : "shift"
        guard shift.isSelected != on || shiftImage != image else { return }
        shiftImage = image
        shift.isSelected = on
        shift.configuration?.image = UIImage(systemName: image)
        shift.accessibilityLabel = capsLock ? keyboardText("Caps lock") : keyboardText("Shift")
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
        updateReturn()
        // The keyboard can stay up while the cursor moves to another field.
        let kind = [textDocumentProxy.keyboardType?.rawValue, textDocumentProxy.autocapitalizationType?.rawValue]
        if kind != field { field = kind; startOver() }
        // A field for numbers starts on the number layer.
        if !startedOnNumbers, let type = textDocumentProxy.keyboardType, [.numberPad, .decimalPad, .phonePad, .numbersAndPunctuation].contains(type) {
            startedOnNumbers = true
            showLayer(1)
        }
        guard !capsLock else { return }
        let before = textDocumentProxy.documentContextBeforeInput ?? ""
        let starts: Bool
        switch textDocumentProxy.autocapitalizationType {
        case .sentences: starts = before.isEmpty || Typing.sentenceEnds.contains { before.hasSuffix($0) }
        case .words: starts = before.last?.isWhitespace ?? true
        case .allCharacters: starts = true
        default: return
        }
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
        guard key.tag == KeyStack.typing, let letter = key.accessibilityIdentifier?.first, let more = Self.more[letter] else { return false }
        // When keys type at the touch, the letter is already typed and shift already let go.
        let capital = stack.typesOnTouch ? typedCapital : shift.isSelected
        let frame = key.convert(key.bounds, to: view)
        let row = Typing.row(overKeyAt: frame.midX, places: more.count + 1, placeWidth: 36, within: view.bounds.width)
        var letters = Array(more)
        letters.insert(letter, at: row.own)
        // The capital of ß is one letter, not the two that uppercased() gives.
        options = letters.map { capital ? ($0 == "ß" ? "ẞ" : $0.uppercased()) : String($0) }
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
        picker.frame = CGRect(x: row.minX, y: max(frame.minY - 56, 0), width: CGFloat(options.count) * 36, height: 52)
        picker.isHidden = false
        (rest, sliding) = (nil, false)
        mark(row.own)
        return true
    }

    private func pick(at point: CGPoint) {
        // A resting finger is never quite still, and need not be over the place of the letter it pressed.
        if !sliding {
            let from = rest ?? point.x
            rest = from
            guard Typing.hasSlid(from: from, to: point.x) else { return }
            sliding = true
        }
        mark(min(max(Int((point.x - picker.frame.minX) / 36), 0), options.count - 1))
    }

    private func mark(_ place: Int) {
        picked = place
        for (index, label) in picker.arrangedSubviews.enumerated() { label.backgroundColor = index == picked ? .systemBlue : .clear }
    }

    private func endMore(typing: Bool) {
        picker.isHidden = true
        guard typing else { return }
        if stack.typesOnTouch { textDocumentProxy.deleteBackward() }
        textDocumentProxy.insertText(options[picked])
        if !capsLock { setShift(false) }
    }

    /// The return key says what it does where the field tells, and is blue then, as on the system keyboard.
    private func updateReturn() {
        let search = keyboardText("search")
        let names: [UIReturnKeyType: String] = [
            .go: keyboardText("go"), .search: search, .google: search, .yahoo: search, .send: keyboardText("send"),
            .done: keyboardText("done"), .next: keyboardText("next"), .join: keyboardText("join"),
            .route: keyboardText("route"), .continue: keyboardText("continue"),
        ]
        let name = textDocumentProxy.returnKeyType.flatMap { names[$0] }
        guard name != returnName || (name == nil && enter.configuration?.image == nil) else { return }
        returnName = name
        enter.tag = name == nil ? 0 : KeyStack.prominent
        enter.configuration?.image = name == nil ? UIImage(systemName: "return") : nil
        enter.configuration?.title = name
        enter.accessibilityLabel = name ?? keyboardText("Return")
        enter.setNeedsUpdateConfiguration()
    }

    /// Replaces the word before the cursor when it is misspelt, as the word ends. Which words are left alone
    /// is in Typing.wordToCorrect.
    private func autocorrect(before next: String) {
        corrected = nil
        // With text selected the first delete would take the selection, not the word.
        guard let spelling, textDocumentProxy.autocorrectionType != .no, (textDocumentProxy.selectedText ?? "").isEmpty,
              let before = textDocumentProxy.documentContextBeforeInput,
              let word = Typing.wordToCorrect(before: before, known: names), let first = word.first else { return }
        let range = NSRange(location: 0, length: (word as NSString).length)
        guard checker.rangeOfMisspelledWord(in: word, range: range, startingAt: 0, wrap: false, language: spelling).location != NSNotFound,
              let guess = checker.guesses(forWordRange: range, in: word, language: spelling)?.first else { return }
        let fixed = first.isUppercase ? guess.prefix(1).uppercased() + guess.dropFirst() : guess
        for _ in word { textDocumentProxy.deleteBackward() }
        textDocumentProxy.insertText(fixed)
        corrected = (word, fixed, next)
    }

    /// Deletes one character, or right after an autocorrection puts back the word as it was typed and
    /// leaves that word alone for as long as this keyboard lives. Nothing is saved.
    private func deleteOnce() {
        defer { corrected = nil }
        guard let corrected, textDocumentProxy.documentContextBeforeInput?.hasSuffix(corrected.to + corrected.after) == true else {
            return textDocumentProxy.deleteBackward()
        }
        for _ in corrected.to + corrected.after { textDocumentProxy.deleteBackward() }
        textDocumentProxy.insertText(corrected.from)
        checker.ignoreWord(corrected.from)
    }

    /// Two quick spaces after a word make a full stop, and the next letter a capital, as on the system keyboard.
    private func typeSpace() {
        if !startedOnNumbers { showLayer(0) }
        let before = textDocumentProxy.documentContextBeforeInput ?? ""
        let quick = Date().timeIntervalSince(lastSpace) < 0.7
        lastSpace = Date()
        guard quick, before.hasSuffix(" "), let last = before.dropLast().last, last.isLetter || last.isNumber || last == "%" else {
            autocorrect(before: " ")
            return textDocumentProxy.insertText(" ")
        }
        corrected = nil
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

    /// Empties the field in rounds, since the app tells of the text further away only after a moment.
    /// `then` runs when the field is empty, and not when the player has moved to another field meanwhile.
    private func clearField(rounds: Int = 200, field: UUID? = nil, then: (() -> Void)? = nil) {
        let proxy = textDocumentProxy
        // Only the field that Clear was pressed in is emptied, not one the player has moved to since.
        guard field == nil || field == proxy.documentIdentifier else { return }
        guard rounds > 0, proxy.hasText else { then?(); return }
        let step = Typing.clearStep(before: proxy.documentContextBeforeInput, after: proxy.documentContextAfterInput)
        if step.move != 0 { proxy.adjustTextPosition(byCharacterOffset: step.move) }
        for _ in 0..<step.delete { proxy.deleteBackward() }
        let next = DispatchWorkItem { [weak self] in self?.clearField(rounds: rounds - 1, field: proxy.documentIdentifier, then: then) }
        clearing = next
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: next)
    }

    private func refresh() {
        let latest = SharedStore.read()
        // No file yet means the app has not seen an item, which is no fault.
        let bar = KeyboardBar(name: latest?.name, status: latest?.status)
        var (name, kind, outcome): (String, String, ItemOutcome?) = switch bar {
        case let .item(name, outcome): (name, outcome?.rawValue ?? "a name", outcome)
        case .unread: (keyboardText("Item not read"), ItemOutcome.unread.rawValue, .unread)
        case .nothing: (keyboardText("No item seen yet"), "nothing seen", nil)
        }
        if barShown != kind {
            barShown = kind
            KeyboardLog.note("keyboard \(number) bar shows \(kind), icon \(bar.outcome?.symbol ?? "none")")
        }
        // Only where no name stands to be tapped, and only with diagnostics on: the phone then shows it without a cable.
        var small = false
        if case .item = bar {} else if let failure = KeyboardLog.failure {
            (name, small, outcome) = (keyboardText("Log not written:") + " " + failure, true, nil)
        }
        // The name key empties the field itself when the player has asked for that, so Clear gives its room to the name.
        let parts = KeyboardBar.parts(clearsBeforeInsert: SharedStore.clearsBeforeInsert, outcome: outcome)
        clear?.isHidden = !parts.contains(.clear)
        icon?.isHidden = !parts.contains(.icon)
        let spoken = outcome.map { bar == .unread ? name : keyboardText($0.spoken) + ", " + name } ?? name
        guard insert.configuration?.title != name || insert.accessibilityLabel != spoken else { return }
        // The sentence is longer than a name usually is, and the bar is one line.
        insert.configuration?.titleTextAttributesTransformer = .init { var text = $0; text.font = .systemFont(ofSize: small ? 13 : 16); return text }
        insert.configuration?.title = name
        icon?.image = outcome.flatMap { UIImage(systemName: $0.symbol) }
        insert.accessibilityLabel = spoken
    }

    private func button(_ title: String, label: String? = nil, symbol: String? = nil, acting: Bool = false, action: @escaping () -> Void) -> UIButton {
        var config = UIButton.Configuration.filled()
        if let symbol { config.image = UIImage(systemName: symbol) } else { config.title = title }
        config.contentInsets = .zero
        config.background.cornerRadius = 6
        config.cornerStyle = .fixed
        let size: CGFloat = title.count == 1 ? 24 : 16
        config.titleTextAttributesTransformer = .init { var text = $0; text.font = .systemFont(ofSize: size); return text }
        let button = UIButton(configuration: config, primaryAction: UIAction { _ in action() })
        // The identifier is what the code knows a key by; the label is what VoiceOver says, in the phone's language.
        button.accessibilityIdentifier = title
        button.accessibilityLabel = label ?? title
        // A pressed key lightens, and a key that is on (shift) turns white.
        button.configurationUpdateHandler = { key in
            var config = key.configuration
            let prominent = key.tag == KeyStack.prominent
            config?.baseBackgroundColor = key.isSelected ? .white : key.isHighlighted ? (acting ? .systemGray3 : Self.pressed) : prominent ? .systemBlue : acting ? Self.acting : Self.typing
            config?.baseForegroundColor = key.isSelected ? .black : prominent && !key.isHighlighted ? .white : .label
            key.configuration = config
        }
        // Felt when the finger lands, not when it lifts. Off unless the player turns it on in the app.
        button.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            if sounds { UIDevice.current.playInputClick() }
            guard haptics else { return }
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
    /// Tag of a key shown in blue (the return key when it searches, sends and so on), and of the key that
    /// switches layer, from which a finger may slide on to a typing key.
    static let prominent = 2, layer = 3
    /// Called when a finger that came from the layer key has typed by lifting on a typing key.
    var slidBack: () -> Void = {}
    private var fromLayer: Set<UITouch> = []
    /// Asked when a key has been held for a while; true if the keyboard now shows the key's other letters.
    var held: (UIButton) -> Bool = { _ in false }
    /// While those letters show: where the finger is, and then whether it lifted (true) or was cancelled.
    var slid: (CGPoint) -> Void = { _ in }
    var lifted: (Bool) -> Void = { _ in }
    /// Whether a typing key types when the finger lands, not when it lifts. The player's choice.
    var typesOnTouch = false
    /// How far above the reported touch the finger is taken to aim. The player's choice.
    var lift: CGFloat = 0
    /// Where the player's touches land on each key, by the key's identifier, from the calibration; it replaces `lift`.
    var offsets: [String: CGPoint] = [:]
    var landed: (CGPoint) -> Void = { _ in }
    /// A part that is no key and takes no touch: the nearest key would else act, and Clear empties the field.
    weak var inert: UIView?

    /// The keys now showing, by identifier.
    func frames() -> [String: CGRect] {
        Dictionary(keys(in: self).compactMap { key in key.accessibilityIdentifier.map { ($0, frame(of: key)) } }, uniquingKeysWith: { first, _ in first })
    }
    private func keys(in view: UIView) -> [UIButton] {
        view.subviews.filter { !$0.isHidden }.flatMap { ($0 as? UIButton).map { [$0] } ?? keys(in: $0) }
    }
    private var typed: Set<UITouch> = []

    /// Lets go of every touch without typing anything.
    func forget() {
        holds.values.forEach { $0.cancel() }
        owner.values.forEach { $0.isHighlighted = false }
        (owner, holds, typed, fromLayer, picking) = ([:], [:], [], [], nil)
    }

    private var owner: [UITouch: UIButton] = [:]
    private var holds: [UITouch: DispatchWorkItem] = [:]
    private var picking: UITouch?

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { bounds.contains(point) ? self : nil }

    private func frame(of key: UIButton) -> CGRect { key.convert(key.bounds, to: self) }

    private func key(at point: CGPoint) -> UIButton? {
        // Each key is moved to where touches aimed at it land.
        func distance(_ key: UIButton) -> (Double, Double) {
            let offset = key.accessibilityIdentifier.flatMap { offsets[$0] } ?? offsets[TouchModel.every] ?? CGPoint(x: 0, y: lift)
            let frame = frame(of: key)
            return TouchModel.distance(x: point.x, y: point.y, to: .init(x: frame.midX, y: frame.midY, width: frame.width, height: frame.height),
                                       moved: .init(dx: offset.x, dy: offset.y))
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
            guard let self, picking == nil, owner[touch] === key, held(key) else { return }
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
        // While a finger chooses among a key's other letters, or moves the cursor, no other finger types.
        guard picking == nil else { return }
        for touch in touches {
            var back = false
            // A second finger landing types the first finger's key at once, so letters keep their order
            // when the first finger lifts last.
            for other in Array(owner.keys) {
                if fromLayer.remove(other) != nil, owner[other]?.tag == Self.typing { back = true }
                release(other, sending: .touchUpInside)
            }
            if let inert, !inert.isHidden, inert.bounds.contains(touch.location(in: inert)) { continue }
            landed(touch.location(in: self))
            if let key = key(at: touch.location(in: self)) {
                if key.tag == Self.layer { fromLayer.insert(touch) }
                press(key, for: touch, sending: .touchDown)
            }
            // Only now, so that the new finger gets the key it saw.
            if back { slidBack() }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            if touch == picking { slid(touch.location(in: self)); continue }
            // A finger sliding from one typing key to the next types the one it lifts from.
            // The other keys (Clear, the name, delete) are not slid onto: they do too much for a slip.
            guard !typed.contains(touch), let old = owner[touch], old.tag == Self.typing || old.tag == Self.layer, let new = key(at: touch.location(in: self)),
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
                let back = fromLayer.remove(touch) != nil && key.tag == Self.typing
                release(touch, sending: near ? .touchUpInside : .touchCancel)
                if back { slidBack() }
            }
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            fromLayer.remove(touch)
            if touch == picking { picking = nil; lifted(false) }
            release(touch, sending: .touchCancel)
        }
    }
}

/// Lets the keys click: the system plays its click only for an input view that says it may.
extension UIInputView: @retroactive UIInputViewAudioFeedback {
    public var enableInputClicksWhenVisible: Bool { true }
}

/// Stands in for the text field while the keys are shown for calibration: it takes everything and keeps nothing.
private final class NoDocument: NSObject, UITextDocumentProxy {
    static let shared = NoDocument()
    var documentContextBeforeInput: String? { nil }
    var documentContextAfterInput: String? { nil }
    var selectedText: String? { nil }
    var documentInputMode: UITextInputMode? { nil }
    var documentIdentifier = UUID()
    var hasText: Bool { false }
    func adjustTextPosition(byCharacterOffset offset: Int) {}
    func setMarkedText(_ markedText: String, selectedRange: NSRange) {}
    func unmarkText() {}
    func insertText(_ text: String) {}
    func deleteBackward() {}
}
