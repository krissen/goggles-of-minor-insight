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

It also holds what reaches the log (in App/ and Sources/), since a line must never hold what the player typed or
named: a list's name, a template, an address, a corrected name, a place. The text of the code does not say where a
value comes from, so the rule is one of form. The whole line given to note, noteEdit, log or DiagnosticsLog.append,
given as `logged:` or assigned to `logged`, is one literal or a choice between literals. What a literal takes in is
a number by its form (Int(...), Double(...), a .count), a choice between literals, an error's domain or number, the
build's identity or the date. Anything else is printed as "value in a log line", unless VALUES lists that very line
with what it takes in. Not seen: the line per text reading (diagnose), which is the screen's own text by design, and
a new function that writes to the log by another name.

It reads the source text only. A new way of saving or sending needs its pattern in SITE, a failure that is told
without a catch block is not seen, and one call covers every site in its block, except a ShareLink, which always
needs an entry.
"""

import pathlib
import re
import sys
from collections import Counter

sys.path.append(str(pathlib.Path(__file__).resolve().parent))  # -I leaves the script's directory out
sys.dont_write_bytecode = True
import usage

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
LOG = re.compile(r"(?<!func )\b(log|note|noteWithBattery|notify|diagnose)\(")
CONTROL_FLOW = re.compile(r"\s*(if|else|for|while|repeat|switch|guard|do|defer)\b|.*\belse\s*$")
# How a line ends, or the next one begins, when a statement goes on over both.
ENDS_OPEN = re.compile(r"[,&|(\[=+*/?:-]\s*$")
GOES_ON = re.compile(r"\s*(&&|\|\||[.,?:)+=]|!=|where\b)")

# Gaps let through for now, by file and line of code, with the action's name. A line that is there more than once
# has a list, one name for each.
KNOWN_GAPS = {}

# Sites that are rightly not logged, or are logged elsewhere, with the reason. One entry for one line.
NOT_LOGGED = {
    "App/Kept.swift": {
        'ShareLink("Share the file", item: aside.url)': "logged by the tap gesture on it",
    },
    "App/GogglesApp.swift": {
        "UserDefaults.standard.set(Date(), forKey: key)": "when the build was first started, which each reading's line counts from",
        "@Published var rank = RankStore.update { _ in }": "the store logs the lines it merges",
    },
    "App/TextReading.swift": {
        "do { try handler.perform([request]) } catch { result.error = error as NSError }": "the error is in the reading's line, which is written for every failed reading",
    },
    "App/KeyboardSettings.swift": {
        ".onChange(of: touchLift) { SharedStore.touchLift = touchLift }": "logged by noteEdit when the page is left",
    },
    "App/Rank.swift": {
        '@AppStorage("chartLines") private var chosen = RankView.ranks.joined(separator: "\\n")': "what the chart shows",
        '@AppStorage("chartScale") private var scale = "auto"': "what the chart shows",
        '@AppStorage("chartRange") private var range = "1Y"': "what the chart shows",
        '@AppStorage("chartScales") private var scales = ""': "what the chart shows",
    },
    "App/ShareDebugLog.swift": {
        "do { try FileManager.default.removeItem(at: scratch) } catch {": "only a failure to clear temporary files is worth a line, in the catch",
    },
    "App/Settings.swift": {
        'ShareLink("Export all data", item: Backup.current, preview: SharePreview("Goggles data"))': "logged by Backup's DataRepresentation",
        "SharedStore.removeKeyboardLog()": "removes the keyboard's log with the app's own",
    },
    "App/War.swift": {
        "ShareLink(item: picture.file, preview: SharePreview(Text(verbatim: \"\\(entry.war.ours ?? \"?\") – \\(entry.war.theirs ?? \"?\")\"), image: picture.image)) {": "logged by the tap gesture on it",
        'ShareLink(item: written(content, to: Self.shared(entry, ending))) { Text(label).frame(maxWidth: .infinity) }': "logged by the tap gesture on it",
        'ShareLink(item: text) { Text(label).frame(maxWidth: .infinity) }': "logged by the tap gesture on it",
    },
    "App/Raids.swift": {
        '.rowSwipes(raid.duo ? "Single" : "Duo", action: { RaidStore.mark(raid.id, duo: !raid.duo) }) {': "logged by RaidStore.mark",
    },
    "App/Wishlists.swift": {
        'ShareLink("Share the list", item: list, preview: SharePreview(list.name))': "logged by the list's DataRepresentation",
    },
}


# Lines that are let through although the form does not show what they take in, by file and the line as written, with
# what that is. A line that changes is asked about again.
VALUES = {
    "Sources/GogglesCore/KeptFile.swift": {r'"\(url.lastPathComponent): the file cannot be read and is left as it is"': "the app's own file name", r'"\(url.lastPathComponent): the file cannot be read and is moved to \(aside.lastPathComponent)"': "the app's own file names and the time", r'"\(url.lastPathComponent): removed \(aside.url.lastPathComponent), set aside 90 days ago or more"': "the app's own file names and the time", r'"\(url.lastPathComponent): removed \(aside.url.lastPathComponent), as the player asked"': "the app's own file names and the time"},
    "App/Rank.swift": {
        "$0": "KeptFile's line, with the app's own file name",
        r'''"record: saved line '\(line.read)' merged into '\(line.name)' on \(Int(line.days)) days, \(Int(line.kept)) days keep both"''': "a label at most two letters from a line the game has, and that line",
    },
    "App/GogglesApp.swift": {
        r'"item read under \(cover)"': "one of the app's two names for what lay over the screen",
        r'"notice accepted by the system [\(id)]"': "one of the app's own words for the kind of notice",
        r'"\(Date().formatted(date: .omitted, time: .standard)) \(line)\n"': "note's own writing: line is what its callers give",
        r'"notice \(logged)"': "the words for the log that every caller of notify gives, checked there",
        r'"notice sent [\(id)]: \(content.title) | \(content.body.replacingOccurrences(of: "\n", with: " / "))"': "the notice itself, which the player asked to have logged while diagnostics are saved",
        r'"unlisted name not taken for \(near.base.name) without \(near.word): condition \(failed) failed"': "the catalog's name of an item, the game's word before it and a letter a to d",
        r'"unlisted name taken for \(scan.item.name) without \(word), quality \(Int(scan.result.range.lowerBound)) to \(Int(scan.result.range.upperBound))%"': "the catalog's name of an item and the game's word before it",
        r'"keyboard: texts in \(language)"': "a language code of the app's own localizations",
        r'"of \(scan.item.name), \(quality), level \(Int(scan.screen.level))\(lists.matches(item: scan.item.id).isEmpty ? "" : ", on a wishlist")"': "the catalog's name of the item, and its quality unless celestial",
        r'"stops: \(byStops ? "on" : "off"), signal \(UserDefaults.standard.string(forKey: stopSignalKey).flatMap(StopSignal.init) ?? .standard), \(stopSignalTime == .atOnce ? "at once" : "when read"), in a war already read: \(stopSignalInReadWar ? "signalled" : "not signalled")"': "one of the app's signals",
        r'"readings slow: vision \(record.performMs) ms, of which the processor worked \(record.cpuMs); \(record.state), queue \(record.queue);"': "a reading's times, the phone's state and a queue's class, none from the screen",
        r'"\(what): vibration asked, times: \(Int(times))"': "one of the app's words for what the phone vibrates for",
        r'"\(what): vibration call returned"': "one of the app's words for what the phone vibrates for",
        r'"\(line) battery \(Int(device.batteryLevel * 100))%, \(how)"': "the caller's words, the battery's level and whether it charges",
        r'"readings back to speed after \(Int(seconds)) s, \(Int(slow)) slow readings; \(record.state), queue \(record.queue)"': "counts, the phone's state and a queue's class",
        r'''"no number read for '\(label)'"''': "a label of the player record, the game's own words",
        r'''"record: line read as '\(line.read)' is '\(line.name)'"''': "a label at most two letters from a line the game has, and that line",
        r'''"thousands separator '\(separator)' in '\(tracker.held?.displayName ?? "")'"''': "one punctuation mark and the name of the item on screen",
        r'''"rating \(doubt.rawValue)"''': "one of the app's three words for a doubted rating, no value",
        r'''"keyboard is given the outcome \(barOutcome.rawValue)"''': "one of the app's outcomes of an item, no name",
        r'''"notice not sent, turned off: \(kind.rawValue) [\(id)]"''': "one of the app's kinds of notice and its identifier",
        r'''"notice not sent, \(Int(old)) s old: [\(id)]"''': "a count of seconds and a notice's identifier",
        r'"\(what): vibration not asked, \(Int(old)) s old"': "one of the app's words for what the phone vibrates for, and a count of seconds",
        "record.line": "a reading's times, sizes and the phone's state, made in Sources from no text of the screen",
        "line": "note's evenWhenOff and log hand on what they were given; the text of a reading goes to its own file",
        "TextReading.setup()": "Vision's settings and the kinds of processor",
        "TextReading.modelCache()": "a cache directory's name and count of entries",
        "event.line": "a page of the raid reading: a raid's name as the game writes it and its cost, made in Sources",
        r'"raid: frames come as \(Self.format(of: pixels))"': "the code of the pixels' format and the name of a transfer function, both the system's",
        "RaidLog.passedLine(passed)": "an allowance and a sum of orns, made in Sources",
        "$0": "a line of the war reading, checked where it is written, in Sources",
        "named.contains(file) ? line : head + line": "the line given, and before a run's first one the date and the build",
    },
    "App/War.swift": {
        "$0": "KeptFile's line, with the app's own file name",
        "line": "War.contradiction: VICTORY, DEFEAT or DRAW and counts",
        r'"\(what): share tapped"': "what is shared, in the app's own words",
        r'"\(what): no window to share from"': "what is shared, in the app's own words",
        r'"\(what): share \(shareOutcome(activity: activity?.rawValue, done: done))\(error.map { ", failed with \(FrameSink.code($0))" } ?? "")"': "what is shared, done or cancelled, one of four kinds and an error's code",
    },
    "App/Raids.swift": {
        "$0": "KeptFile's line, with the app's own file name",
        "RaidLog.markedLine(raid)": "Duo or Single and a cost, made in Sources",
        "RaidLog.removedLine(raid)": "a cost, made in Sources",
        "RaidLog.passedLine(passed)": "an allowance and a sum of orns, made in Sources",
        "RaidLog.resetLine": "a fixed line in Sources",
    },
    "App/Notices.swift": {r'"notice in the app: \(notice.failed ? "failure" : "success"): \(notice.text) | \((notice.detail ?? "").replacingOccurrences(of: "\n", with: " / "))"': "the notice itself, as for a notification",
                          r'"notice tapped: \(request.identifier), \(asked ? "reset war" : marks ? "raid marked" : "opened")"': "the kind of notice, one of the app's own words for it",
                          r'"notice \(war ? "shown" : "not shown"), the app is in front: \(notification.request.identifier)"': "one of the app's own words for the kind of notice"},
    "App/KeyboardSettings.swift": {r'"setting keyboard letters: \(keyboardLayout)"': "one of the app's layouts"},
    "App/NotedEdit.swift": {"line": "the literal given to noteEdit, checked there"},
    "App/Wishlists.swift": {"$0": "KeptFile's line, with the app's own file name", r'"wishlist: copies kept, \(rule.rawValue)"': "one of the app's three rules"},
    "App/ShareDebugLog.swift": {
        r'"share debug log: done, \(kind)"': "the identifier of the share sheet's activity",
        r'"share debug log: cancelled, \(kind)"': "the identifier of the share sheet's activity",
    },
    "App/SystemReports.swift": {
        r'"report from the system arrived: \(kind), of the \(process)"': "one of the app's words for the report's kind, and app or keyboard",
    },
    "App/NoticeSettings.swift": {
        r'''"setting notices of \(choice.rawValue): \(on ? "on" : "off")"''': "one of the app's switches",
        r'"setting stop signal: \(stopSignal)"': "one of the app's signals",
    },
    "App/Settings.swift": {
        r'"setting appearance: \(appearance)"': "one of the app's appearances",
        r'''"setting raids view \(pane.rawValue): \(on ? "on" : "off")"''': "one of the five views",
        "RaidLog.totalLine": "a fixed line in Sources",
        "RaidLog.removedAllLine": "a fixed line in Sources",
        r'"setting raid order in a day: \(dayOrder.rawValue)"': "one of the app's four orders",
        r'"setting raid order in period and total: \(spanOrder.rawValue)"': "one of the app's four orders",
        r'"setting quality in a range: \(qualityChoice.rawValue)"': "one of the app's four choices",
    },
}

# The values that need no entry, by their form. Literals inside an expression are written "".
CHOICE = r'(?:(?:\?\.|\?\?|[^?:])+\? "" : )+""'
HARMLESS = re.compile(
    CHOICE
    + r'|FrameSink\.code\(\w+\)|\(error as NSError\)\.(domain|code)'
    r'|BuildInfo\.identity|Date\(\)\.formatted\([^"]*\)'
)
COUNT = re.compile(r'[\w$?.]+\.count( [+-] \d+)?( \?\? \d+)?')
# What writes a line: a call that takes it first, the argument and the variable that hold the words of a notice.
CALL = re.compile(
    r'(?<!func )\b(?:note|noteWithBattery|noteEdit|log|DiagnosticsLog\.append)\('
    r'|\blogged:(?!\s*String)'
    r'|\blogged(?:\s*:\s*String\??)?\s*\+?=(?!=)'
)


def string_end(text, at):
    """The position after the literal that opens at `at`, and the expressions interpolated into it, nested ones too."""
    quote = '"""' if text.startswith('"""', at) else '"'
    at, found = at + len(quote), []
    while at < len(text) and not text.startswith(quote, at):
        if text.startswith("\\(", at):
            end, inner = closing(text, at + 1)
            found += [text[at + 2 : end - 1]] + inner
            at = end
        else:
            at += 2 if text[at] == "\\" else 1
    return at + len(quote), found


def closing(text, at):
    """The position after the parenthesis that closes the one at `at`, and the interpolations on the way there."""
    depth, found = 0, []
    while at < len(text):
        if text[at] == '"':
            at, inner = string_end(text, at)
            found += inner
            continue
        depth += {"(": 1, ")": -1}.get(text[at], 0)
        at += 1
        if not depth:
            break
    return at, found


def bare(expression):
    """The expression on one line, with its literals emptied."""
    out, at = "", 0
    while at < len(expression):
        if expression[at] == '"':
            at, _ = string_end(expression, at)
            out += '""'
        else:
            out += expression[at]
            at += 1
    return " ".join(out.split())


def argument(text, at):
    """The expression that begins at `at`: up to a comma, a closing parenthesis or a line's end outside brackets."""
    while at < len(text) and text[at].isspace():
        at += 1
    start, depth = at, 0
    while at < len(text):
        if text[at] == '"':
            at, _ = string_end(text, at)
            continue
        if not depth and text[at] in ",)}\n;":
            break
        depth += {"(": 1, "[": 1, "{": 1, ")": -1, "]": -1, "}": -1}.get(text[at], 0)
        at += 1
    return text[start:at].strip()


def interpolated(expression):
    """What the literals of the expression take in."""
    found, at = [], 0
    while at < len(expression):
        if expression[at] == '"':
            at, inner = string_end(expression, at)
            found += inner
        else:
            at += 1
    return found


def harmless(value):
    if HARMLESS.fullmatch(value):
        return True
    # A number made here: a name given to Int or Double comes out as no name.
    if re.match(r"(Int|Double)\(", value) and closing(value, value.index("("))[0] == len(value):
        return True
    outside, before = value, None
    while outside != before:
        outside, before = re.sub(r"\s*(\([^()]*\)|\{[^{}]*\})", "", outside), outside
    return bool(COUNT.fullmatch(outside))


def values(source):
    """The lines that reach the log with something in them that their form does not show to be harmless."""
    text = re.sub(
        r'("(?:\\.|[^"\\\n])*")|//[^\n]*', lambda m: m[1] or "", without_block_comments(source)
    )
    found = []
    for call in CALL.finditer(text):
        line = argument(text, call.end())
        form = bare(line)
        whole = form in ('""', "nil") or re.fullmatch(CHOICE, form) or call[0] == "logged:" and form == "logged"
        if not whole or not all(harmless(bare(value)) for value in interpolated(line)):
            found.append(" ".join(line.split()))
    return found


def code(line):
    """The line without comments and the insides of strings, so that only its own braces are counted."""
    return re.sub(r'"(?:\\.|[^"\\])*"|//.*', lambda m: '""' if m[0][0] == '"' else "", line)


def without_block_comments(source):
    """The source with /* */ comments blanked, which Swift lets nest. Line breaks stay."""
    depth, since, kept = 0, 0, []
    for found in re.finditer(r'"""[\s\S]*?"""|"(?:\\.|[^"\\\n])*"|//[^\n]*|/\*|\*/', source):
        # Inside a comment a quote or // is only text, and must not swallow the */ that ends it.
        token, start = found[0], found.start()
        if depth and token not in ("/*", "*/"):
            token = "*/" if "*/" in token else "/*" if "/*" in token else ""
            start = found.start() + found[0].find(token)
        if token == "/*":
            if not depth:
                kept.append(source[since:start])
                since = start
            depth += 1
        elif token == "*/" and depth:
            depth -= 1
            if not depth:
                kept.append(re.sub(r"[^\n]", " ", source[since : start + 2]))
                since = start + 2
    rest = source[since:]
    return "".join(kept) + (re.sub(r"[^\n]", " ", rest) if depth else rest)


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
    source = without_block_comments(source)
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


# A notice's words are logged where it is handed over: who sends it, and what that function's line must take in.
SENT = [
    (re.compile(r"\bUNNotificationRequest\("), (r"\(content.title)", r"\(content.body")),
    (re.compile(r"\bqueue\.show\("), (r"\(notice.text)", r"\((notice.detail")),
]


def unsent(source):
    """The places that send a notice whose function or closure does not log the words sent."""
    source = without_block_comments(source)
    lines = source.splitlines()
    text = "\n".join(map(code, lines))
    spans = blocks(text)
    starts = [0]
    for line in text.split("\n"):
        starts.append(starts[-1] + len(line) + 1)
    found = []
    for number, line in enumerate(lines):
        for site, words in SENT:
            at = site.search(code(line))
            if not at:
                continue
            at = starts[number] + at.start()
            around = [span for span in spans if span[0] < at <= span[1]]
            first = text.count("\n", 0, max(around)[0]) if around else number
            last = text.count("\n", 0, max(around)[1]) if around else number
            logs = [other for other in lines[first : last + 1] if re.match(r"\s*(FrameSink\.)?note\(", other)]
            if not any(all(word in other for word in words) for other in logs):
                found.append(line.strip())
    return found


def names(what):
    return [what] if isinstance(what, str) else what


def check(root):
    new, stale, taken = [], [], []
    for path in sorted(root.glob("App/*.swift")):
        name = path.relative_to(root).as_posix()
        found = unlogged(path.read_text(encoding="utf-8"))
        known = KNOWN_GAPS.get(name, {})
        listed = Counter({line: len(names(what)) for line, what in known.items()})
        excused = listed + Counter(NOT_LOGGED.get(name, {}).keys())
        new += [f"{name}: no log line: {line}" for line in (Counter(found) - excused).elements()]
        stale += [f"{name}: stale in KNOWN_GAPS: {known[line]}: {line}" for line in listed - Counter(found)]
    for path in sorted(root.glob("App/*.swift")):
        name = path.relative_to(root).as_posix()
        new += [f"{name}: notice sent without its text logged: {line}" for line in unsent(path.read_text(encoding="utf-8"))]
    for path in sorted([*root.glob("App/*.swift"), *root.glob("Sources/**/*.swift")]):
        name = path.relative_to(root).as_posix()
        found = set(values(path.read_text(encoding="utf-8")))
        allowed = VALUES.get(name, {})
        taken += [f"{name}: value in a log line: {value}" for value in sorted(found - set(allowed))]
        stale += [f"{name}: stale in VALUES: {value}" for value in sorted(set(allowed) - found)]
    gaps = sum(len(names(what)) for known in KNOWN_GAPS.values() for what in known.values())
    print("\n".join(new + taken + stale) or "No action is without a log line, apart from the known gaps.")
    print(f"{len(new)} new without a log line, {len(taken)} unnamed values, {len(stale)} stale, {gaps} known gaps")
    return 1 if new or taken or stale else 0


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
        # A block comment is no code: not a save, not a log line, also when nested or holding a quote or //.
        'func f() {\n    /* WarStore.update { $0 = [] } */\n}': 0,
        'func f() {\n    WarStore.update { $0 = [] }\n    /*\n    note("x")\n    */\n}': 1,
        'func f() {\n    /* a /* b */ WarStore.update { $0 = [] } */\n}': 0,
        'func f() {\n    /* see // there */\n    WarStore.update { $0 = [] }\n}': 1,
        'func f() {\n    /* the 6" one */ WarStore.update { $0 = [] } // "\n}': 1,
        # And the marks inside a string or a line comment open none.
        'func f() {\n    let a = "/*"\n    // /*\n    WarStore.update { $0 = [] }\n}': 1,
    }
    for source, expected in cases.items():
        assert len(unlogged(source)) == expected, (source, unlogged(source))
    # What must fail, and what must pass.
    refused = [
        'note("list " + list.name)', 'Self.log("\\(list.name)\\n")', 'logged = list.name', 'logged += " \\(list.name)"',
        'notify("a", detail: "b", logged: list.name)', '.noteEdit(list.name, of: x, editing: y)',
        'DiagnosticsLog.append(list.name, to: url)',
        'note("\\(list.name)")', 'note(line)', 'note(list.name, evenWhenOff: true)', 'note(\n    "x \\(list.name)")',
        'note("x \\(on ? "at \\(place)" : "off")")', 'var logged: String = "of \\(scan.screen.displayName)"',
        'note("\\(Int(a) + name)")', 'note("\\(name + "\\(lists.count)")")', 'note("\\(on ? "a" : name)")', 'note("\\(count)")',
    ]
    accepted = [
        'note("\\(Int(seconds * 1000)) ms")', 'note("\\(lists.count + 1)")', 'note("\\(lists.filter { $0.on }.count)")',
        'note("\\(a?.b == true ? "c" : "d")")', 'note("\\(a ? "x" : b ? "y" : "z")")',
        'note("\\(rank?.values.count ?? 0) values, \\(Double(lift)) pt")', 'note(on ? "on" : "off")',
        'note("failed \\(FrameSink.code(error)) \\((error as NSError).code) \\(BuildInfo.identity)")',
        'note("started \\(Date().formatted(.iso8601.year()))")',
        'notify(title, detail: "Saved near \\(place)", logged: "saved")', 'notify(a, detail: b, logged: logged)',
        'func notify(_ a: String, logged: String) {}', 'let logged: String\nlogged = nil\nif logged == nil {}',
        '// note("\\(a)")\n/* note(b) */\nfunc note(_ line: String) {}',
    ]
    for source in refused:
        assert len(values(source)) == 1, (source, values(source))
    for source in accepted:
        assert not values(source), (source, values(source))
    sent = 'func send() {\n    note("sent \\(content.title) | \\(content.body)")\n    add(UNNotificationRequest(content))\n}'
    bare = 'func f() {\n    note("notice of a scan")\n    add(UNNotificationRequest(content))\n}'
    half = 'func f() {\n    note("sent \\(content.title)")\n    add(UNNotificationRequest(content))\n}'
    shown = 'func show() {\n    queue.show(notice, covered: c)\n    note("in the app")\n}'
    assert [len(unsent(source)) for source in (sent, bare, half, shown)] == [0, 1, 1, 1]
    print(f"{len(cases) + len(refused) + len(accepted) + 4} cases pass")
    return 0


if __name__ == "__main__":
    usage.check(__doc__, "--self-test")
    args = [a for a in sys.argv[1:] if a != "--self-test"]
    # A path as argument checks another tree, such as a merge not yet made.
    sys.exit(self_test() if "--self-test" in sys.argv else check(pathlib.Path(args[0]) if args else ROOT))
