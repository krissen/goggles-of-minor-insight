#!/usr/bin/env python3
"""Measure when a stop can be told as it is taken: tools/measure_stop_signals.py LOG...

LOG is the app's log, in a diagnostics folder or the output of tools/replay/record.py. For each limit it counts the stops
of the War page that would be told at once, since the page was last proved less than that many seconds before, and the
stops of other screens that would be told with them, falsely. The page is proved by a kept frame (`stops`), or by any
reading (`any`), and the newest reading that shows another screen takes the proof back. A stop dropped unread, or taken
after the war was told as read, is silent in the app and is not counted. The same capture in several logs counts once.
"""

import argparse
import re
from collections import Counter
from pathlib import Path

LINE = re.compile(r"^\s*(?:(\d+):(\d\d):(\d\d)|(\d+(?:\.\d+)?) +log +) *(.*)")
LIMITS = [2, 5, 10, 20, 30, 45, 60, 120, 10**6]


def captures(path: Path) -> list[tuple[str, list[tuple[float, str]]]]:
    """The captures of a log, each with a name that is the same in every log that holds it."""
    found, name = [], ""
    for line in path.read_text(errors="replace").splitlines():
        match = LINE.match(line)
        if not match:
            continue
        hours, minutes, seconds, replayed, said = match.groups()
        at = float(replayed) if replayed else int(hours) * 3600 + int(minutes) * 60 + int(seconds)
        if said.startswith("capture starting") or not found:
            name = f"{path.parent.name if replayed else ''}{path.stem if replayed else ''} {at} {said}"
            found.append((name, []))
        found[-1][1].append((at, said))
    return found


def stops(events: list[tuple[float, str]]) -> list[dict]:
    """Every kept frame: whether it was of the War page, how long it took to know, and the age of the last proof."""
    taken, waiting = [], []
    proved = {"stops": None, "any": None}
    done = False
    for at, said in events:
        if said.startswith("stop: frame kept"):
            age = {way: None if seen is None else at - seen for way, seen in proved.items()}
            waiting.append({"at": at, "age": age, "done": done})
        elif said.startswith("stop dropped") and waiting:
            waiting.pop(0)
        elif said.startswith("notice that the war is read") or "nothing in it can change" in said:
            done = True
        elif said.startswith("notice that the reading of the war has begun"):
            done = False
        elif match := re.match(r"reading \d+: (stop|live), (\w+), (?:(\d+) ms)?(?:.*?; age (\d+) ms)?", said):
            way, kind = match[1], match[2]
            war = kind == "war"
            if way == "stop":
                proved["stops"] = at if war else None
                if waiting:
                    stop = waiting.pop(0)
                    taken.append(stop | {"war": war, "wait": at - stop["at"]})
            proved["any"] = at if war else None
    return taken


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("logs", nargs="+", type=Path)
    parser.add_argument("--gated", action="store_true", help="only captures that look for stops on the War page alone, as the app does now")
    args = parser.parse_args()
    held: dict[str, list[tuple[float, str]]] = {}
    for path in args.logs:
        for name, events in captures(path):
            if len(events) > len(held.get(name, [])):
                held[name] = events
    if args.gated:
        held = {name: events for name, events in held.items() if any(said.startswith("stops: ") and "the war page is" in said for _, said in events)}
    every = [stop for events in held.values() for stop in stops(events)]
    told = [stop for stop in every if not stop["done"]]
    war, other = [s for s in told if s["war"]], [s for s in told if not s["war"]]
    waits = sorted(s["wait"] for s in war)
    print(f"{len(held)} captures, {len(every)} stops read, {len(every) - len(told)} after the war was read; {len(war)} of the War page, {len(other)} of other screens")
    if not war:
        return
    print(f"from the picture to its reading, seconds: median {waits[len(waits) // 2]:.0f}, p90 {waits[len(waits) * 9 // 10]:.0f}, longest {waits[-1]:.0f}")
    for way in ("stops", "any"):
        print(f"proved by {way}:")
        for limit in LIMITS:
            counts = Counter(s["war"] for s in told if s["age"][way] is not None and s["age"][way] < limit)
            name = "no limit" if limit == LIMITS[-1] else f"{limit} s"
            print(f"  {name:>8}: {counts[True]:4} of {len(war)} at once ({counts[True] / len(war):.0%}), {counts[False]:3} false of {len(other)}")
        unproved = sum(s["age"][way] is None for s in war)
        print(f"  no proof at all: {unproved} stops of the War page")


if __name__ == "__main__":
    main()
