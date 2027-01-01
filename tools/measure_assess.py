#!/usr/bin/env python3
"""Measure what another rule for scaling, quality bands, number separators or the header would change, on stored item screens.

Usage: python3 -I tools/measure_assess.py [--names | --adornments] SOURCE...

A SOURCE is a file or folder. Folders are searched for: diagnostics logs and screen.txt (the lines of a tick, one reading each), the ocr.txt that tools/ocr.swift printed, replay scenarios (*.scn), test files (*.swift, their screens) and images, which are read with tools/ocr.swift once each. The frames of one log, scenario or test function go through the app's Tracker in order.

Test files and scenarios hold invented screens beside recorded ones, and a scenario's screens are read in the order they are defined, not the order they are shown. They are therefore measured apart, under "test fixtures", and counted in none of the figures of the game's readings. Needs the item catalog. Everything is written under local/assess/, which git ignores.

Output (also local/assess/result.txt), from tools/measure_assess.swift:
  scaling     per variant, how many items come out with one quality, and every item whose answer differs from today's. "rating" is the game's own appraisal and the only independent answer. As read, a rated screen takes its answer from the rating, so only the "rating hidden" run tests the stats against it. One row is one item (name, level and stats).
  bands       items with a quality word, and plain ones at level 10 or below: the quality the rating gives, or else the stats, before the app narrows it to the word's band, and whether it lies in our band and in Fight Tracker's. What cannot be compared is listed with the reason.
  separators  what the parser reads for each number form, as built and with the separators taken out by the tool's own pattern, and the forms found in the sources. A parser that reads separators itself gives the same in both columns, and a row that differs is then a fault.
  header      how many frames are read as an item's, wrongly and not at all, when the header "Inventory" is asked for, when a toast over it is allowed, and when any line that looks like a name would do.

--names prints, instead of all that and in seconds rather than the better part of an hour on a month of logs, every name read on an item page with the app's own notices taken into account, and in how many frames, then the names the catalog lacks, with those one letter from a name it has. Run it on two versions of the parser and compare the outputs.

--adornments prints, instead of the above and as quickly as --names, every item whose Slots were read: its slot, what was named of what it wears, the quality lines, the assessed quality and whether the reading of Slots gave a notice by itself or by those lines. Run it on two versions of the app or of the catalog and compare the outputs.
"""
import collections
import pathlib
import re
import subprocess
import sys

sys.path.append(str(pathlib.Path(__file__).resolve().parent))  # -I leaves the script's directory out
sys.dont_write_bytecode = True
import guard_write
import usage

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "local/assess"
GAME, FIXTURES = "the game's readings", "test fixtures (recorded and invented screens, not told apart; in no figure of the game's readings)"
STRING = r'"(?:[^"\\\n]|\\.)*"'
ARRAY = re.compile(rf"\[\s*{STRING}(?:\s*,\s*{STRING})*\s*,?\s*\]")


def unquote(literal):
    return literal[1:-1].replace('\\"', '"')


# The app writes the time as the phone's settings have it: 24-hour, or 12-hour with AM or PM, ":" or "." between.
TIME = r"\d{1,2}[:.]\d\d[:.]\d\d(?:[ \u00a0\u202f]?[AaPp]\.?[Mm]\.?)?"
READING = re.compile(rf"^{TIME} tick \d+ .*?(?:\]|ms): |^all: ")


SENT = re.compile(r"(?m)notice sent \[latest-scan\]: (.+ \| .+)$")


def from_log(text, unread=None):
    """The readings of a log. A line that carries a time of day or a tick and is not one is counted in unread by
    its first words, so that a log this cannot read shows itself."""
    for line in text.splitlines():
        # A reading is a tick's line: a log also quotes the app's own notices, which no screen showed.
        found = READING.search(line)
        if found:
            yield line[found.end():]
        elif unread is not None and re.search(r"^.{0,30}?(?:\d[:.]\d\d[:.]\d\d| tick \d)", line):
            # What follows the time, up to the first word that is a number or a mark.
            after = re.sub(rf"^.{{0,30}}?{TIME} ?", "", line)
            unread[(re.match(r"[A-Za-z]+(?: [A-Za-z]+)?", after) or ["other"])[0]] += 1


def from_ocr(text):
    """The "all:" line of each image, with what is outside the readable band marked "~" as a log marks it."""
    every = None
    for line in text.splitlines():
        if line.startswith("all: "):
            every = line[5:].split(" | ")
        elif line.startswith("band: ") and every is not None:
            band = set(line[6:].split(" | "))
            yield " | ".join(t if t in band else "~" + t for t in every)
            every = None


def from_scenario(text):
    rows = None
    for line in text.splitlines() + ["end"]:
        row = re.match(r"[\d.]+ [\d.]+ [\d.]+ (.*)", line)
        if rows is not None and row:
            rows.append(row[1])
            continue
        if rows:
            yield " | ".join(rows)
        rows = [] if line.startswith("screen ") else None


def from_tests(text):
    """One group for each test function, and one for what a class declares before its first: the arrays of lines and
    the lines("a | b") strings, in order. An array of such strings is a list of frames, each read for itself."""
    for body in re.split(r"(?m)^\s*(?:private )?func |^(?:final )?class ", text)[1:]:
        arrays = [(m.start(), [unquote(s) for s in re.findall(STRING, m[0])]) for m in ARRAY.finditer(body)]
        found = [(at, " | ".join(lines)) for at, lines in arrays if not any(" | " in line for line in lines)]
        found += [(m.start(), unquote(m[1])) for m in re.finditer(rf"({STRING})", body) if " | " in m[1]]
        frames = [frame for _, frame in sorted(found) if "STATS" in frame or "Slots " in frame or "ADORN" in frame]
        if frames:
            yield re.match(r"\w*", body)[0], frames


def collect(paths, cache, unread):
    files = []
    for path in map(pathlib.Path, paths):
        files += sorted(p for p in path.rglob("*") if p.is_file()) if path.is_dir() else [path]
    images = [str(f.resolve()) for f in files if f.suffix.lower() in (".jpg", ".jpeg", ".png")]
    done = cache.read_text() if cache.exists() else ""
    new = [i for i in images if f"== {i}\n" not in done]
    for image in new:  # one at a time, so that each block has its file's name
        read = subprocess.run(["swift", str(ROOT / "tools/ocr.swift"), image], capture_output=True, text=True, check=True)
        done += f"== {image}\n{read.stdout}"
    cache.write_text(done)
    for block in done.split("== ")[1:]:
        name, _, rest = block.partition("\n")
        if name in images:
            yield f"image {pathlib.Path(name).name}", list(from_ocr(rest))
    for f in files:
        if f.suffix == ".swift":
            for name, frames in from_tests(f.read_text()):
                yield f"test {name}", frames
        elif f.suffix == ".scn":
            yield f"scenario {f.stem}", list(from_scenario(f.read_text()))
        elif f.suffix == ".txt":
            text = f.read_text(errors="replace")
            frames = list(from_ocr(text) if re.search(r"(?m)^band: ", text) else from_log(text, unread))
            # The notices of items the app sent meanwhile, which may lie over a screen.
            log = f.parent / "log.txt"
            sent = SENT.findall(log.read_text(errors="replace")) if f.name == "screen.txt" and log.is_file() else []
            yield f"{f.parent.name}/{f.name}", frames + [f"+++ {notice}" for notice in dict.fromkeys(sent)]


def self_check():
    """Run every time: no frame may be made that was not in the source, and a fixture is never a reading of the game."""
    swift = 'final class T {\n func testA() {\n  for f in ["STATS | Att: 1", "ADORNMENTS | x"] {}\n  g(["STATS", "Att: 2"])\n }\n}\n'
    frames = [f for _, group in from_tests(swift) for f in group]
    assert frames == ["STATS | Att: 1", "ADORNMENTS | x", "STATS | Att: 2"], f"self-check, test file: {frames}"
    log = '1:02:03 notice sent [latest-scan]: X | y\n1:02:04 tick 1 frame 1 ocr 9 ms: STATS | Att: 1'
    assert list(from_log(log)) == ["STATS | Att: 1"], f"self-check, log: {list(from_log(log))}"
    for time in ("12:00:00 AM", "9:14:02\u202fPM", "9:14:02\u00a0pm", "21.14.02"):
        frames = list(from_log(f"{time} tick 1 frame 1 ocr 9 ms: STATS"))
        assert frames == ["STATS"], f"self-check, time {time!r}: {frames}"
    unread = collections.Counter()
    assert not list(from_log("12:00:00 PM notice sent [a]: X | y\n\u5348\u5f8c 12:00:00 tick 1 ms: STATS\nplain text", unread))
    assert unread == {"notice sent": 1, "tick": 1}, f"self-check, unread: {unread}"
    assert [column(s) for s in ("test a", "scenario b", "image c", "diag/log.txt")] == [FIXTURES, FIXTURES, GAME, GAME]


def column(source):
    return FIXTURES if source.startswith(("test ", "scenario ")) else GAME


def main():
    usage.check(__doc__, "--names", "--adornments")
    mode = sys.argv[1:2] if sys.argv[1:2] in (["--names"], ["--adornments"]) else []
    sources = sys.argv[1 + len(mode):]
    if not sources:
        sys.exit(__doc__)
    self_check()
    cache, listed, apart, binary, out, bundled = guard_write.check(*(OUT / n for n in ("ocr.txt", "frames.txt", "fixtures.txt", "measure", "result.txt", "items.json")))
    catalog = ROOT / "Sources/GogglesCore/Resources/items.json"
    if not catalog.is_file():
        sys.exit(f"missing {catalog}; run tools/new_worktree.sh {ROOT.name} --relink")
    OUT.mkdir(parents=True, exist_ok=True)
    # Beside the binary, where the package's own catalog is looked for: the reader asks it which names are listed.
    bundled.write_bytes(catalog.read_bytes())
    columns = {GAME: (listed, [], {}), FIXTURES: (apart, [], {})}
    unread = collections.Counter()
    for source, lines in collect(sources, cache, unread):
        if not lines:
            continue
        kind = source.split(" ")[0] if source.split(" ")[0] in ("image", "test", "scenario") else "log or recording"
        _, frames, counts = columns[column(source)]
        counts[kind] = counts.get(kind, 0) + len(lines)
        frames += [f"=== {source}", *lines]
    subprocess.run(["swiftc", "-O", "-parse-as-library", "-o", str(binary), str(ROOT / "tools/measure_assess.swift"),
                    *map(str, sorted((ROOT / "Sources/GogglesCore").glob("*.swift")))], check=True)
    result = "log lines with a time or a tick that are not readings: " + (", ".join(f"{k} {n}" for k, n in unread.most_common()) or "none") + "\n\n"
    for name, (path, frames, counts) in columns.items():
        if not frames:
            continue
        path.write_text("\n".join(frames) + "\n")
        run = subprocess.run([str(binary), str(catalog), str(path), *mode], capture_output=True, text=True, check=True)
        result += f"# {name}\nframes read: " + ", ".join(f"{k} {v}" for k, v in counts.items()) + "\n" + run.stdout + "\n"
    out.write_text(result)
    print(result)


if __name__ == "__main__":
    main()
