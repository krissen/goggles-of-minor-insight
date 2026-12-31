#!/usr/bin/env python3
"""Say what a capture's reading time went to, from a diagnostics log.

Usage: python3 -I tools/measure_readings.py LOG.TXT [FROM TO]

FROM and TO are times as the log writes them (7:25:54 7:31:00) and take the lines between them, the whole log otherwise. Per capture it prints:
  readings  how many were live and how many kept stops, by what they showed (war, item, other)
  time      the share of the capture spent reading, and on kept stops of pages that are not the war's
  live      seconds from one live reading to the next, with and without kept stops read in between
  stops     how old the kept frames were when read, and how many stops were passed over for want of room
  vision    recognition's median by the app's state, and the processor's part of it
"""
import pathlib
import re
import statistics
import sys

sys.path.append(str(pathlib.Path(__file__).resolve().parent))  # -I leaves the script's directory out
sys.dont_write_bytecode = True
import usage

READING = re.compile(r"^(\d+:\d\d:\d\d) reading \d+: (live|stop), (\w+), (\d+) ms;(?: age (\d+) ms,)?.*?vision (\d+) \(cpu (\d+).*?app (\w+), thermal (\d)")


def seconds(clock):
    hours, minutes, rest = (int(part) for part in clock.split(":"))
    return hours * 3600 + minutes * 60 + rest


def captures(lines, first=0, last=86400):
    """The readings and passed stops of each capture, by the time it began."""
    found = []
    for line in lines:
        stamp = re.match(r"\d+:\d\d:\d\d", line)
        if not stamp or not first <= seconds(stamp[0]) <= last:
            continue
        if " capture starting " in line or not found:
            found.append({"at": stamp[0], "readings": [], "passed": 0, "end": stamp[0]})
        now = found[-1]
        now["end"] = stamp[0]
        now["passed"] += "stop passed over" in line
        reading = READING.match(line)
        if reading:
            clock, kind, shown, total, age, vision, cpu, state, thermal = reading.groups()
            now["readings"].append((seconds(clock), kind, shown, int(total), int(age or 0), int(vision), int(cpu), state, int(thermal)))
    return [capture for capture in found if capture["readings"]]


def report(capture):
    readings = capture["readings"]
    span = max(1, seconds(capture["end"]) - seconds(capture["at"]))
    median = lambda values: f"{statistics.median(values):.1f}" if values else "-"
    kinds = {}
    for _, kind, shown, *_ in readings:
        kinds[f"{kind} {shown}"] = kinds.get(f"{kind} {shown}", 0) + 1
    print(f"capture {capture['at']}, {span} s, thermal {sorted({r[8] for r in readings})}")
    print("  readings: " + ", ".join(f"{name} {count}" for name, count in sorted(kinds.items())))
    busy = sum(r[3] for r in readings) / 1000
    others = sum(r[3] for r in readings if r[1] == "stop" and r[2] != "war") / 1000
    print(f"  time: reading {busy / span:.0%} of it, kept stops of other pages {others / span:.0%} ({others:.0f} s)")
    gaps, previous, between = {True: [], False: []}, None, False
    for reading in readings:
        if reading[1] == "stop":
            between = True
            continue
        if previous is not None and reading[0] - previous < 30:  # a longer one is a still or hidden screen
            gaps[between].append(reading[0] - previous)
        previous, between = reading[0], False
    print(f"  live: median {median(gaps[True])} s apart with stops between ({len(gaps[True])}), {median(gaps[False])} s without ({len(gaps[False])})")
    ages = [r[4] / 1000 for r in readings if r[1] == "stop"]
    print(f"  stops: age median {median(ages)} s, longest {max(ages, default=0):.1f} s, {capture['passed']} passed over")
    for state in sorted({r[7] for r in readings}):
        of = [r for r in readings if r[7] == state]
        print(f"  vision, app {state}: {len(of)} readings, median {statistics.median(r[5] for r in of):.0f} ms, processor {statistics.median(r[6] for r in of):.0f} ms")


def self_check():
    log = ["7:00:00 capture starting x", "7:00:02 reading 1: live, item, 400 ms; 0 waiting; image 0, vision 300 (cpu 100, x) app background, thermal 1",
           "7:00:03 reading 2: stop, item, 2000 ms; age 5000 ms, 1 waiting; image 0, vision 1900 (cpu 500, x) app background, thermal 1",
           "7:00:06 reading 3: live, item, 400 ms; 0 waiting; image 0, vision 300 (cpu 100, x) app background, thermal 1", "7:00:10 stop passed over: 8 wait"]
    one, = captures(log)
    assert len(one["readings"]) == 3 and one["passed"] == 1 and one["readings"][1][4] == 5000, one


def main():
    usage.check(__doc__)
    if len(sys.argv) not in (2, 4):
        sys.exit(__doc__)
    self_check()
    span = [seconds(clock) for clock in sys.argv[2:]]
    for capture in captures(pathlib.Path(sys.argv[1]).read_text(errors="replace").splitlines(), *span):
        report(capture)


if __name__ == "__main__":
    main()
