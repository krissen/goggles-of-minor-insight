#!/usr/bin/env python3
"""Write the readings of a span of the app's screen.txt as the screens of a scenario, at the times they were seen:

    tools/replay/from_log.py SCREEN.TXT 17:09:11 17:10:18

screen.txt has no positions, so each line is given a row of its own, inside the band that adornment rows are read
from or above it ("~" in the log). That does for item screens, not for War pages. Read the output before committing
it: replace every player and kingdom name, then add `end` and what is expected."""
import argparse
import re

READING = re.compile(r"(\d+):(\d+):(\d+) tick (\d+) .*? ocr (\d+) ms \[.*?\]: (.*)")


def seconds(clock):
    hours, minutes, rest = (int(part) for part in clock.split(":"))
    return hours * 3600 + minutes * 60 + rest


def scenario(log, first, last):
    screens, at, start, free = [], [], None, 0.5
    for line in log:
        found = READING.match(line.rstrip("\n"))
        if not found:
            continue
        clock = seconds(":".join(found.group(1, 2, 3)))
        if not seconds(first) <= clock <= seconds(last):
            continue
        tick, ocr, texts = found[4], int(found[5]), found[6].split(" | ")
        start = clock if start is None else start
        # The lines keep their order: those left out above the band, the band's own, and those below it.
        above = next((n for n, text in enumerate(texts) if not text.startswith("~")), len(texts))
        below = next((n for n in range(above, len(texts)) if texts[n].startswith("~")), len(texts))
        screens.append(f"screen t{tick} ocr={ocr}")
        for top, height, rows in ((0.01, 0.07, texts[:above]), (0.10, 0.74, texts[above:below]), (0.86, 0.13, texts[below:])):
            screens += [f"0.50 {top + height * n / len(rows):.4f} 0.95 {text.removeprefix('~')}" for n, text in enumerate(rows)]
        # The log has whole seconds, and two readings may share one. A frame that comes while the app reads is
        # dropped, and a still frame is read twice (live, and as a stop), so each waits for both.
        time = max(clock - start + 0.5, free)
        free = time + 2 * ocr / 1000 + 0.2
        at.append(f"at {time:g} t{tick}")
    return screens + at


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("screen_txt")
    parser.add_argument("first", help="HH:MM:SS")
    parser.add_argument("last", help="HH:MM:SS")
    args = parser.parse_args()
    with open(args.screen_txt, encoding="utf-8") as file:
        print("\n".join(scenario(file, args.first, args.last)))
