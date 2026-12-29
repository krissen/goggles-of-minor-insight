#!/usr/bin/env python3
"""Measure what another rule for scaling, quality bands or number separators would change, on stored item screens.

Usage: python3 -I tools/measure_assess.py SOURCE...

A SOURCE is a file or folder. Folders are searched for: diagnostics logs and screen.txt (lines with a reading), the ocr.txt that tools/ocr.swift printed, replay scenarios (*.scn), test files (*.swift, their recorded screens) and images, which are read with tools/ocr.swift once each. The frames of one log, scenario or test function go through the app's Tracker in order. Needs the item catalog. Everything is written under local/assess/, which git ignores.

Output (also local/assess/result.txt), from tools/measure_assess.swift:
  scaling     per variant, how many items come out with one quality, and every item whose answer differs from today's. "rating" is the game's own appraisal and the only independent answer. As read, a rated screen takes its answer from the rating, so only the "rating hidden" run tests the stats against it. One row is one item (name, level and stats).
  bands       items with a quality word, and plain ones at level 10 or below: the quality the rating gives, or else the stats, before the app narrows it to the word's band, and whether it lies in our band and in Fight Tracker's. What cannot be compared is listed with the reason.
  separators  what the parser reads for each number form, as built and with the separators taken out by the tool's own pattern, and the forms found in the sources. A parser that reads separators itself gives the same in both columns, and a row that differs is then a fault.
"""
import pathlib
import re
import subprocess
import sys

sys.path.append(str(pathlib.Path(__file__).resolve().parent))  # -I leaves the script's directory out
sys.dont_write_bytecode = True
import guard_write  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "local/assess"
STRING = r'"(?:[^"\\\n]|\\.)*"'
ARRAY = re.compile(rf"\[\s*{STRING}(?:\s*,\s*{STRING})*\s*,?\s*\]")


def unquote(literal):
    return literal[1:-1].replace('\\"', '"')


def from_log(text):
    for line in text.splitlines():
        found = re.search(r"\]: |ms: |^all: ", line)
        if found:
            yield line[found.end():]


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
    """One group for each test function: its arrays of lines and its lines("a | b") strings, in order."""
    for body in re.split(r"(?m)^\s*(?:private )?func ", text)[1:]:
        found = [(m.start(), " | ".join(map(unquote, re.findall(STRING, m[0])))) for m in ARRAY.finditer(body)]
        found += [(m.start(), unquote(m[1])) for m in re.finditer(rf"({STRING})", body) if " | " in m[1]]
        frames = [frame for _, frame in sorted(found) if "STATS" in frame or "Slots " in frame or "ADORN" in frame]
        if frames:
            yield body.split("(")[0], frames


def collect(paths, cache):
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
            yield f"{f.parent.name}/{f.name}", list(from_ocr(text) if re.search(r"(?m)^band: ", text) else from_log(text))


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    cache, listed, binary, out = guard_write.check(*(OUT / n for n in ("ocr.txt", "frames.txt", "measure", "result.txt")))
    catalog = ROOT / "Sources/GogglesCore/Resources/items.json"
    if not catalog.is_file():
        sys.exit(f"missing {catalog}; run tools/new_worktree.sh {ROOT.name} --relink")
    OUT.mkdir(parents=True, exist_ok=True)
    frames, counts = [], {}
    for source, lines in collect(sys.argv[1:], cache):
        if not lines:
            continue
        kind = source.split(" ")[0] if source.split(" ")[0] in ("image", "test", "scenario") else "log or recording"
        counts[kind] = counts.get(kind, 0) + len(lines)
        frames += [f"=== {source}", *lines]
    listed.write_text("\n".join(frames) + "\n")
    subprocess.run(["swiftc", "-O", "-parse-as-library", "-o", str(binary), str(ROOT / "tools/measure_assess.swift"),
                    *map(str, sorted((ROOT / "Sources/GogglesCore").glob("*.swift")))], check=True)
    run = subprocess.run([str(binary), str(catalog), str(listed)], capture_output=True, text=True, check=True)
    result = "frames read: " + ", ".join(f"{k} {v}" for k, v in counts.items()) + "\n" + run.stdout
    out.write_text(result)
    print(result)


if __name__ == "__main__":
    main()
