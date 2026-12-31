#!/usr/bin/env python3
"""Say what a capture's reading time went to, from a diagnostics log.

Usage: python3 -I tools/measure_readings.py LOG.TXT [FROM TO]
       python3 -I tools/measure_readings.py --late LOG.TXT...

FROM and TO are times as the log writes them (7:25:54 7:31:00) and take the lines between them, the whole log otherwise. Per capture it prints:
  readings  how many were live and how many kept stops, by what they showed (war, item, other)
  time      the share of the capture spent reading, and on kept stops of pages that are not the war's
  live      seconds from one live reading to the next, with and without kept stops read in between
  stops     how old the kept frames were when read, and how many stops were passed over for want of room
  vision    recognition's median by the app's state, and the processor's part of it

With --late it says, over all the logs, how long after it was due each notice and vibration was sent. One sent in a reading is due
when its frame was on screen (the reading's age and time); one sent between readings, when the wait for it was over, 20 s after the
war was last read for a look at it and at once otherwise. Times in the log are whole seconds, so each figure is good to about one.
A line says "silent" with the longest time without any line at all in between: the app was not running, or had nothing to say.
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


SENT = re.compile(r"^(?:notice sent \[(?P<id>[\w-]+)\]|(?P<felt>stop signal|war read): vibration asked)")
LOGGED = re.compile(r"^(\d+:\d\d:\d\d) reading \d+: (stop|live|screenshot), (\w+), (\d+) ms[^;]*;(?: age (\d+) ms,)?")


def sends(lines):
    """Every notice and vibration of a log: (capture, clock, sort, seconds late, longest silence on the way)."""
    stamped = [(seconds(m[1]), m[1], m[2]) for m in (re.match(r"((?:\d+:)\d\d:\d\d) (.*)", line) for line in lines) if m]
    readings = {}
    for i, (at, clock, said) in enumerate(stamped):
        if reading := LOGGED.match(f"{clock} {said}"):
            _, _, shown, total, age = reading.groups()
            readings[i] = (at, at - (int(age or 0) + int(total)) / 1000, shown)
    capture, war, last, look = "", None, None, False
    for i, (at, clock, said) in enumerate(stamped):
        if said.startswith("capture starting"):
            capture, war, last, look = said, None, None, False
        if i in readings:
            last = readings[i]
            war = last if last[2] == "war" else war
        look = look or said.startswith("war: a look is over")
        if not (sent := SENT.match(said)):
            continue
        sort = sent["id"] or sent["felt"] + " vibration"
        if sort in ("capture-stopped", "icon-test"):
            continue
        # A reading writes its line when it is done, after what it sent.
        of = next((readings[j] for j in range(i + 1, min(i + 8, len(stamped))) if j in readings and stamped[j][0] - at <= 1), None)
        if said.startswith("stop signal") and any(s.startswith("stop: frame kept") and t == at for t, _, s in stamped[max(0, i - 3):i]):
            of = (at, at, "war")
        if of and not look:
            due, since = of[1], of[1]
        else:
            of = war if sort in ("war", "war read vibration", "stop", "stops-read") else last
            if not of:
                continue
            since = of[1]
            due = min(at, of[0] + 20) if look else of[0]
        look = False
        silent = 0
        for j in range(i, 0, -1):
            if stamped[j][0] < since - 1:
                break
            silent = max(silent, stamped[j][0] - max(stamped[j - 1][0], int(since)))
        yield capture, clock, sort, max(0, at - due), silent


def lateness(paths):
    found = {}
    for path in paths:
        for capture, clock, sort, late, silent in sends(pathlib.Path(path).read_text(errors="replace").splitlines()):
            found.setdefault((capture, clock, sort), (late, silent, path))
    print(f"{len(paths)} logs, {len(found)} sends, the same capture counted once")
    for sort in sorted({key[2] for key in found}):
        late = sorted(value[0] for key, value in found.items() if key[2] == sort)
        half, most = (late[min(len(late) - 1, int(part * len(late)))] for part in (.5, .99))
        over = ", ".join(f">{limit} s {sum(v > limit for v in late)}" for limit in (5, 10, 15, 20, 30, 60))
        print(f"  {sort}: {len(late)}, median {half:.0f} s, p99 {most:.1f} s, longest {late[-1]:.0f} s; {over}")
    for (_, clock, sort), (late, silent, path) in sorted(found.items(), key=lambda item: -item[1][0]):
        if late > 10:
            print(f"  {late:6.0f} s late, silent {silent:4.0f} s, {sort}, {clock}, {pathlib.Path(path).parent.name}")


def self_check():
    log = ["7:00:00 capture starting x", "7:00:01 notice sent [latest-scan]: a", "7:00:01 reading 1: live, item, 400 ms; age 600 ms, 0 waiting;",
           "7:00:05 reading 2: stop, war, 1000 ms; 0 waiting;", "7:02:00 war: a look is over", "7:02:00 notice sent [war]: b"]
    scan, war = sends(log)
    assert scan[3] == 1 - 0 and war[3] == 95 and war[4] == 115, (scan, war)
    log = ["7:00:00 capture starting x", "7:00:02 reading 1: live, item, 400 ms; 0 waiting; image 0, vision 300 (cpu 100, x) app background, thermal 1",
           "7:00:03 reading 2: stop, item, 2000 ms; age 5000 ms, 1 waiting; image 0, vision 1900 (cpu 500, x) app background, thermal 1",
           "7:00:06 reading 3: live, item, 400 ms; 0 waiting; image 0, vision 300 (cpu 100, x) app background, thermal 1", "7:00:10 stop passed over: 8 wait"]
    one, = captures(log)
    assert len(one["readings"]) == 3 and one["passed"] == 1 and one["readings"][1][4] == 5000, one


def main():
    usage.check(__doc__, "--late")
    if sys.argv[1:2] == ["--late"] and len(sys.argv) > 2:
        self_check()
        return lateness(sys.argv[2:])
    if len(sys.argv) not in (2, 4):
        sys.exit(__doc__)
    self_check()
    span = [seconds(clock) for clock in sys.argv[2:]]
    for capture in captures(pathlib.Path(sys.argv[1]).read_text(errors="replace").splitlines(), *span):
        report(capture)


if __name__ == "__main__":
    main()
