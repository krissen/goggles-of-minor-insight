#!/usr/bin/env python3
"""How soon each keyboard in keyboard logs got its keys: tools/keyboard_starts.py LOG... [--late SECONDS]

Takes the app's keyboard-log.txt files. Lines that several of them hold are counted once. One row for each
keyboard that was late to be shown or never was: when it started, seconds to "will appear", how many lines it
logged before that with no keys, and what its process did next. Then the totals.
"""
import argparse
import datetime
import re

parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
parser.add_argument("logs", nargs="+")
parser.add_argument("--late", type=float, default=2, help="seconds from start to shown that count as late")
args = parser.parse_args()

lines = {}
for path in args.logs:
    with open(path, errors="replace") as file:
        for line in file:
            lines.setdefault(line.rstrip("\n"), len(lines))
# By time, and in a second in the order first read.
rows = sorted(lines, key=lambda line: (line[:20], lines[line]))
keyboards = {}
for line in rows:
    match = re.match(r"(\S+Z) (\d+) keyboard (\d+) (.*)", line)
    if not match:
        continue
    at = datetime.datetime.fromisoformat(match[1])
    key, text = (match[2], match[3]), match[4]
    if text.startswith("started"):
        keyboards[key, at] = {"at": at, "key": key, "shown": None, "empty": [], "after": [], "active": None, "left": None}
        continue
    one = next((k for k in reversed(keyboards.values()) if k["key"] == key), None)
    if one is None:
        continue
    if text.startswith("will appear") and one["shown"] is None:
        one["shown"] = (at - one["at"]).total_seconds()
    elif one["shown"] is None:
        since = (at - one["at"]).total_seconds()
        if "DidBecomeActive" in text and "keys 0" in text and one["active"] is None:
            one["active"] = since
        elif one["active"] is not None and one["left"] is None and ("WillResignActive" in text or text == "deinit"):
            one["left"] = since
        if "keys 0" in text:
            one["empty"].append(((at - one["at"]).total_seconds(), text.split(",")[0]))
        one["after"].append(text.split(",")[0])

late = [k for k in keyboards.values() if k["shown"] is None or k["shown"] > args.late]
for k in late:
    shown = "never shown" if k["shown"] is None else f"shown after {k['shown']:.0f} s"
    print(f"{k['at']:%Y-%m-%d %H:%M:%S}Z process {k['key'][0]} keyboard {k['key'][1]}: {shown}; before that: {k['after'] or 'nothing'}")
shown = sorted(k["shown"] for k in keyboards.values() if k["shown"] is not None)
print(f"{len(keyboards)} keyboards, {len(shown)} shown, {len(keyboards) - len(shown)} never; "
      f"{sum(s <= args.late for s in shown)} shown within {args.late:g} s, {len(late)} late or never; "
      f"{sum(bool(k['empty']) for k in keyboards.values())} logged a line with no keys before being shown")
# A condition to judge: the host came back to a keyboard without keys, and N seconds on the host has not left
# and the keyboard is still not shown. What it would have ended, by what became of the keyboard.
for wait in (1.5, 3, 5, 10):
    hit = [k for k in keyboards.values() if k["active"] is not None
           and all(k[end] is None or k[end] - k["active"] > wait for end in ("left", "shown"))]
    later = sum(k["shown"] is not None for k in hit)
    print(f"host back, no keys, {wait:g} s on: {len(hit)} keyboards, {later} of them shown later, {len(hit) - later} never")
