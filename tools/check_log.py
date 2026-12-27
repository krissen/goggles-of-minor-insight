#!/usr/bin/env python3
"""Lists actions that leave no line in the diagnostics log. Run from anywhere: python3 -I tools/check_log.py
(add --self-test to test the check itself).

A site in App/ where something is saved, removed, sent out, taken in, started, stopped or caught must have a call
to log, note, notify or diagnose in the same function or closure. An if, guard, for, switch, do or defer block
counts as part of the function or closure around it; a closure inside it does not, and a catch block and a
DataRepresentation need a call in their own.

It prints, and exits 1 when there is any of them:
- "no log line": such a site without a call. Add the line, or, for a site that is rightly not logged, add it to
  NOT_LOGGED with the reason.
- "stale": an entry in KNOWN_GAPS that no longer lacks a line. Remove the entry, or one of its names.

It reads the source text only. A new way of saving or sending needs its pattern in SITE, a failure that is told
without a catch block is not seen, and one call covers every site in its block, except a ShareLink, which always
needs an entry.
"""

import pathlib
import re
import sys
from collections import Counter

ROOT = pathlib.Path(__file__).resolve().parent.parent

SITE = re.compile(
    r"\w*Store\.(?!load\b|read\b)\w+\s*(\(|\{|=(?!=))"  # a store saves, removes or fetches
    r"|^\s*\(\w*Store\.[^=]*\)\s*="  # several settings at once
    r"|UserDefaults\.standard\.set\(|\.removeItem\("
    r"|\bShareLink\(|\bDataRepresentation\("  # sent out
    r"|\.loadTransferable\("  # taken in; a file's way in ends at a store
    r"|\.startCapture\(|\.stopCapture\("
    r"|\bcatch\b"
)
# A setting bound straight to a control has no site of its own: it needs an .onChange with a log line.
STORED = re.compile(r"@AppStorage\(.*\bvar (\w+)")
LOG = re.compile(r"(?<!func )\b(log|note|notify|diagnose)\(")
CONTROL_FLOW = re.compile(r"\s*(if|else|for|while|repeat|switch|guard|do|defer)\b|.*\belse\s*$")
# How a line ends, or the next one begins, when a statement goes on over both.
ENDS_OPEN = re.compile(r"[,&|(\[=+*/?:-]\s*$")
GOES_ON = re.compile(r"\s*(&&|\|\||[.,?:)+=]|!=|where\b)")

# Gaps that were there when the check was written, by file and line of code, with the action's name. A line that
# is there more than once has a list, one name for each.
KNOWN_GAPS = {
    "App/Calibration.swift": {
        "(SharedStore.calibration, SharedStore.calibrationTouches, SharedStore.calibrationRounds) = ([:], [], 0)": "remove the calibration",
        "SharedStore.calibration = fitted.mapValues { CGPoint(x: $0.dx, y: $0.dy) }": "save a calibration: offsets",
        "SharedStore.calibrationLayout = SharedStore.layout": "save a calibration: layout",
        "SharedStore.calibrationTouches = earlier + touches.compactMap { touch in keys[touch.aimed].map { TouchModel.Touch(aimed: touch.aimed, x: touch.x - $0.x, y: touch.y - $0.y) } }": "save a calibration: touches",
        "SharedStore.calibrationRounds = (same ? saved.rounds : 0) + 1": "save a calibration: rounds",
    },
    "App/GogglesApp.swift": {
        "if words != SharedStore.names { SharedStore.names = words }": "give the keyboard the item names",
        '.onChange(of: clearsBeforeInsert) { SharedStore.clearsBeforeInsert = clearsBeforeInsert }': "setting: empty the field before the name",
        "if let data = try? await item.loadTransferable(type: Data.self), let image = CIImage(data: data) { images.append(image) }": "read screenshots",
        "} catch {": ["a failed request for notifications", "a failed start of the capture"],
        "try? await stream?.stopCapture()": ["stop the capture", "replace a running capture"],
        "try await new.startCapture()": "start the capture",
        "SharedStore.write(name: \"\", status: status)": "the capture ended",
        "let log = WarStore.update { log in": "save the pairs of a war",
    },
    "App/KeyboardSettings.swift": {
        ".onChange(of: keyboardLayout) { SharedStore.layout = keyboardLayout }": "setting: keyboard letters",
        ".onChange(of: typesOnTouch) { SharedStore.typesOnTouch = typesOnTouch }": "setting: keys type at the touch",
        ".onChange(of: touchLift) { SharedStore.touchLift = touchLift }": "setting: aim above the touch",
        ".onChange(of: autocorrect) { SharedStore.autocorrect = autocorrect }": "setting: correct misspelt words",
        ".onChange(of: sounds) { SharedStore.sounds = sounds }": "setting: key clicks",
        ".onChange(of: keyboardHaptics) { SharedStore.haptics = keyboardHaptics }": "setting: keyboard haptics",
    },
    "App/Rank.swift": {
        "DataRepresentation(exportedContentType: .json) { try JSONEncoder().encode($0) }": "export all data",
        "if let rank { RankStore.update { $0.merge(rank) } }": "restore: the record",
        "if let wars { WarStore.update { $0.merge(wars) } }": "restore: the wars",
        "if let template { UserDefaults.standard.set(template, forKey: FrameSink.templateKey) }": "restore: name template",
        "if let savePlace { UserDefaults.standard.set(savePlace, forKey: Place.key) }": "restore: save place",
        "if let appearance { UserDefaults.standard.set(appearance, forKey: Appearance.key) }": "restore: appearance",
        "if let layout { SharedStore.layout = layout }": "restore: keyboard letters",
        "if let haptics { SharedStore.haptics = haptics }": "restore: haptics",
        "if let typesOnTouch { SharedStore.typesOnTouch = typesOnTouch }": "restore: keys type at the touch",
        "if let autocorrect { SharedStore.autocorrect = autocorrect }": "restore: autocorrect",
        "if let sounds { SharedStore.sounds = sounds }": "restore: key clicks",
        "if let clearsBeforeInsert { SharedStore.clearsBeforeInsert = clearsBeforeInsert }": "restore: empty the field before the name",
        "if let touchLift { SharedStore.touchLift = touchLift }": "restore: aim above the touch",
        "SharedStore.calibration = new.mapValues { CGPoint(x: $0[0], y: $0[1]) }": "restore: calibration offsets",
        "SharedStore.calibrationLayout = new.isEmpty ? nil : calibrationLayout": "restore: calibration layout",
        "SharedStore.calibrationRounds = calibrationRounds ?? 0": "restore: calibration rounds",
        "SharedStore.calibrationTouches = calibrationTouches ?? []": "restore: calibration touches",
        "if let calibrationLayout { SharedStore.calibrationLayout = calibrationLayout }": "restore: layout of the same calibration",
        "if let calibrationRounds { SharedStore.calibrationRounds = calibrationRounds }": "restore: rounds of the same calibration",
        "if let calibrationTouches { SharedStore.calibrationTouches = calibrationTouches }": "restore: touches of the same calibration",
        "if let backup { backup.restore() } else { RankStore.update { $0.merge(ranks, wholeDays: false) } }": "import a list of ranks",
        "capture.rank = RankStore.update { $0.remove(stat.key, day: latest.day) }": "remove a value from the record",
    },
    "App/Settings.swift": {
        "@AppStorage(Place.key) private var savePlace = false": "setting: save place",
        "@AppStorage(Appearance.key) private var appearance = Appearance.game": "setting: appearance",
        "capture.rank = RankStore.update { $0.placeUnplaced() }": "set the region of measurements without one",
        'ShareLink("Export all data", item: Backup.current, preview: SharePreview("Orna Goggles data"))': "tap Export all data",
        "@AppStorage(FrameSink.diagnosticsKey) private var saveDiagnostics = false": "setting: save diagnostics",
    },
    "App/TemplatePage.swift": {
        "@AppStorage(FrameSink.templateKey) private var template = NameTemplate.standard": "change the name template",
    },
    "App/War.swift": {
        "ShareLink(item: picture.file, preview: SharePreview(Text(verbatim: \"\\(entry.war.ours ?? \"?\") – \\(entry.war.theirs ?? \"?\")\"), image: picture.image)) {": "share a war as a picture",
        'ShareLink(item: entry.csv) { Text("Share as a table").frame(maxWidth: .infinity) }': "share a war as a table",
        "if let log = try await WarStore.learn(from: tracker) {": "fetch names and save them",
        "} catch {": "a failed fetch of names",
        "capture.wars = WarStore.update { $0.remove(entry.id) }": "remove a war",
        'Button("Save") { capture.wars = WarStore.update { $0.correct(read, to: spelling) } }': "correct a name",
        '@AppStorage(WarStore.trackerKey) private var tracker = ""': "setting: address of the war tracker",
    },
}

# Sites that are rightly not logged, or are logged elsewhere, with the reason. One entry for one line.
NOT_LOGGED = {
    "App/GogglesApp.swift": {
        "try? FileManager.default.removeItem(at: documents.appendingPathComponent(\"log.txt\"))": "a new capture begins the log",
    },
    "App/Rank.swift": {
        '@AppStorage("chartLines") private var chosen = RankView.ranks.joined(separator: "\\n")': "what the chart shows",
        '@AppStorage("chartScale") private var scale = "auto"': "what the chart shows",
        '@AppStorage("chartRange") private var range = "1Y"': "what the chart shows",
    },
    "App/Wishlists.swift": {
        'ShareLink("Share the list", item: list, preview: SharePreview(list.name))': "logged by the list's DataRepresentation",
    },
}


def code(line):
    """The line without comments and the insides of strings, so that only its own braces are counted."""
    return re.sub(r'"(?:\\.|[^"\\])*"|//.*', lambda m: '""' if m[0][0] == '"' else "", line)


def open_parentheses(text):
    return text.count("(") - text.count(")")


def statement(text):
    """The last statement in the text before a brace, on one line: a condition can take several."""
    lines = text.rstrip().split("\n")
    start = len(lines) - 1
    while start and (
        ENDS_OPEN.search(lines[start - 1])
        or GOES_ON.match(lines[start])
        or open_parentheses("\n".join(lines[start:])) < 0
    ):
        start -= 1
    return " ".join(lines[start:])


def blocks(text):
    """(opening, closing) position of every function and closure."""
    opened, found, since, before = [], [], 0, ""
    for brace in re.finditer(r"[{}]", text):
        before += text[since : brace.start()]
        since = brace.end()
        if brace[0] == "{":
            opened.append((brace.start(), before, not CONTROL_FLOW.match(statement(before))))
            before = ""
        elif opened:
            start, header, own = opened.pop()
            if own:
                found.append((start, brace.start()))
            # A closure given inside parentheses is part of the statement around it, which goes on after it.
            before = header + "{}" if open_parentheses(statement(header)) > 0 else ""
    return found


def unlogged(source):
    """The lines of code, stripped, that hold a site with no log call where it needs one."""
    lines = source.splitlines()
    text = "\n".join(map(code, lines))
    spans = blocks(text)

    def body(first, last):
        """The block without the functions and closures inside it, which may never run."""
        part, since = "", first
        for start, end in sorted(spans):
            if since < start and end < last:
                part, since = part + text[since : start + 1], end
        return part + text[since:last]

    def logged_at(at):
        around = [span for span in spans if span[0] < at <= span[1]]
        return bool(around) and bool(LOG.search(body(*max(around))))

    found, offset = [], 0
    for line in lines:
        plain = code(line)
        stored = STORED.search(line)
        if stored:
            name = stored[1]
            written = re.search(rf"\${name}\b|(?<![\w.])(?<!let )(?<!var ){name} = ", source)
            # Its handlers: the call may go on over lines and take initial:, with no other brace before its closure.
            handler = re.compile(rf"\.onChange\(\s*of:\s*{name}\s*[,)][^{{}}]*$")
            changes = [span for span in spans if handler.search(text, 0, span[0])]
            if written and not any(LOG.search(body(*span)) for span in changes):
                found.append(line.strip())
        for site in SITE.finditer(plain):
            # A catch and a DataRepresentation are judged by their own block, which opens after the word: that
            # block is what runs when the failure comes or the data is handed over.
            own = site[0] in ("catch", "DataRepresentation(")
            at = text.find("{", offset + site.end()) + 1 if own else offset + site.start()
            # A ShareLink runs no code of the app's, so a call beside it says nothing about it.
            if site[0].startswith("ShareLink") or not logged_at(at):
                found.append(line.strip())
                break
        offset += len(plain) + 1
    return found


def names(what):
    return [what] if isinstance(what, str) else what


def check(root):
    new, stale = [], []
    for path in sorted(root.glob("App/*.swift")):
        name = path.relative_to(root).as_posix()
        found = unlogged(path.read_text(encoding="utf-8"))
        known = KNOWN_GAPS.get(name, {})
        listed = Counter({line: len(names(what)) for line, what in known.items()})
        excused = listed + Counter(NOT_LOGGED.get(name, {}).keys())
        new += [f"{name}: no log line: {line}" for line in (Counter(found) - excused).elements()]
        stale += [f"{name}: stale in KNOWN_GAPS: {known[line]}: {line}" for line in listed - Counter(found)]
    gaps = sum(len(names(what)) for known in KNOWN_GAPS.values() for what in known.values())
    print("\n".join(new + stale) or "No action is without a log line, apart from the known gaps.")
    print(f"{len(new)} new without a log line, {len(stale)} stale, {gaps} known gaps")
    return 1 if new or stale else 0


def self_test():
    cases = {
        # A save without a line, and with one.
        'func f() {\n    WarStore.update { $0.remove(id) }\n}': 1,
        'func f() {\n    WarStore.update { $0.remove(id) }\n    FrameSink.note("removed")\n}': 0,
        # A line in another closure of the same view does not count.
        'var body: some View {\n    Button("a") {\n        WishlistStore.update { $0 = [] }\n    }\n    Button("b") {\n        note("b")\n    }\n}': 1,
        # A condition is part of its function; a catch is not.
        'func f() {\n    if let a { SharedStore.layout = a }\n    log("restored")\n}': 0,
        'func f() {\n    do {\n        try g()\n        log("ok")\n    } catch {\n        status = "failed"\n    }\n}': 1,
        # Braces and calls inside strings and comments are text.
        'func f() {\n    SharedStore.haptics = true // note("x")\n    let a = "} log(b)"\n}': 1,
        # A stored setting that a control writes needs a line when it changes; one that is only read does not.
        'struct A {\n    @AppStorage("k") private var on = false\n    var body: some View {\n        Toggle("t", isOn: $on)\n    }\n}': 1,
        'struct A {\n    @AppStorage("k") private var on = false\n    var body: some View {\n        Toggle("t", isOn: $on)\n            .onChange(of: on) { note("on \\(on)") }\n    }\n}': 0,
        'struct A {\n    @AppStorage("k") private var on = false\n    var body: some View { Text(on) }\n}': 0,
        # A call in a closure beside the site does not count: it may never run.
        'func f() {\n    WarStore.update { $0.remove(id) }\n    let later = { note("unrelated") }\n}': 1,
        # A call in a condition's block of the same function does.
        'func f() {\n    WarStore.update { $0.remove(id) }\n    if done {\n        note("removed")\n    }\n}': 0,
        # A condition on several lines is still a condition: if, guard, for, and one that holds a closure.
        'func f() {\n    if let x = optional, // why\n        x.isValid {\n        WarStore.update { $0.remove(id) }\n    }\n    note("removed")\n}': 0,
        'func f() {\n    guard let x = optional\n        .first else {\n        SharedStore.sounds = false\n        return\n    }\n    note("x")\n}': 0,
        'func f() {\n    for x in all(of: a,\n                 and: b) {\n        WarStore.update { $0.remove(x) }\n    }\n    note("removed")\n}': 0,
        'func f() {\n    if ids.contains(where: { $0 == id }) {\n        SharedStore.sounds = true\n    }\n    note("x")\n}': 0,
        # A trailing closure after arguments on several lines is its own scope.
        'func f() {\n    Button("a",\n           role: .destructive) {\n        WarStore.update { $0 = [] }\n    }\n    note("x")\n}': 1,
        # The closure of a DataRepresentation is the hand-over: a call there counts, and one beside it does not.
        'var t: T {\n    DataRepresentation(exportedContentType: .json) { list in\n        note("share")\n        return data\n    }\n}': 0,
        'var t: T {\n    note("x")\n    DataRepresentation(exportedContentType: .json) { list in\n        data\n    }\n}': 1,
        # A ShareLink is not covered by a call beside it.
        'var body: some View {\n    ShareLink(item: file)\n    Button("b") {\n        note("b")\n    }\n    log("x")\n}': 1,
        # A local of the same name is not a write of the setting.
        'struct A {\n    @AppStorage("k") private var on = false\n    func f() {\n        let on = true\n    }\n}': 0,
        # Every form of onChange a setting has: initial:, parameters, a call over several lines.
        'struct A {\n    @AppStorage("k") private var on = false\n    var body: some View {\n        Toggle("t", isOn: $on)\n            .onChange(of: on, initial: true) { note("on") }\n    }\n}': 0,
        'struct A {\n    @AppStorage("k") private var on = false\n    var body: some View {\n        Toggle("t", isOn: $on)\n            .onChange(of: on) { old, new in\n                note("on")\n            }\n    }\n}': 0,
        'struct A {\n    @AppStorage("k") private var on = false\n    var body: some View {\n        Toggle("t", isOn: $on)\n            .onChange(\n                of: on,\n                initial: true\n            ) {\n                note("on")\n            }\n    }\n}': 0,
        # The handler of another value, or of a part of this one, is not the setting's.
        'struct A {\n    @AppStorage("k") private var on = false\n    var body: some View {\n        Toggle("t", isOn: $on)\n            .onChange(of: on) { other = on }\n            .onChange(of: other) { note("other") }\n    }\n}': 1,
        'struct A {\n    @AppStorage("k") private var on = ""\n    var body: some View {\n        TextField("t", text: $on)\n            .onChange(of: on.count) { note("length") }\n    }\n}': 1,
        # Reading a store is no action.
        "func f() {\n    let log = RankStore.load()\n}": 0,
    }
    for source, expected in cases.items():
        assert len(unlogged(source)) == expected, (source, unlogged(source))
    print(f"{len(cases)} cases pass")
    return 0


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if a != "--self-test"]
    # A path as argument checks another tree, such as a merge not yet made.
    sys.exit(self_test() if "--self-test" in sys.argv else check(pathlib.Path(args[0]) if args else ROOT))
