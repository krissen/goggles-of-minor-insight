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

With --late it says, over all the logs, how old each notice and vibration was by the app's rule (Lateness in GogglesCore) when it was
sent, and which the rule would have left out. One sent in a reading is due when its frame was on screen (the reading's age and
time), the reading caught up by the frame of the last kept stop, and a look at a war when its wait was over, 20 s after the war was
last read. The war's notices and that the reading has caught up come of a queue: they are not old unless the app stood still, more
than the limit without a line in the log, until more than the limit after they were due. Times in the log are whole seconds, so each
figure is good to about one.
"""
import itertools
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


SENT = re.compile(r"^(?:notice sent \[(?P<id>[\w-]+)\]|(?P<felt>stop signal|(?:war|record|item) read): vibration asked)")
LOGGED = re.compile(r"^(\d+:\d\d:\d\d) reading \d+: (stop|live|screenshot), (\w+), (\d+) ms[^;]*;(?: age (\d+) ms,)?")


LIMIT = 30  # Lateness.limit
# The words for a notification in the logs of builds that did not yet log it as it was sent.
ASKED = re.compile(r"^notice (?:that|of(?! the war (?:held|not))|to scroll) ")


def as_sent(stamped):
    """A capture that logs no send has its requests read as sends."""
    starts = [0] + [i for i, (_, _, said) in enumerate(stamped) if said.startswith("capture starting")] + [len(stamped)]
    for a, b in itertools.pairwise(starts):
        if any(said.startswith("notice sent [") for _, _, said in stamped[a:b]):
            continue
        for i in range(a, b):
            at, clock, said = stamped[i]
            if not ASKED.match(said):
                continue
            if re.search(r"stops were missed|reading has caught up", said):
                sort = "stops-read"
            elif re.search(r"\bwar\b|Attack|Defense|duels|pairs|scroll", said):
                sort = "war"
            elif re.search(r"the ranks|record", said):
                sort = "rank"
            else:
                sort = "latest-scan"
            stamped[i] = (at, clock, f"notice sent [{sort}]: {said}")
    return stamped


def sends(lines):
    """Every notice and vibration of a log: (capture, clock, sort, seconds old by the rule, seconds since due, longest silence)."""
    stamped = [(seconds(m[1]), m[1], m[2]) for m in (re.match(r"((?:\d+:)\d\d:\d\d) (.*)", line) for line in lines) if m]
    readings = {}
    for i, (at, clock, said) in enumerate(stamped):
        if reading := LOGGED.match(f"{clock} {said}"):
            _, kind, shown, total, age = reading.groups()
            readings[i] = (at, at - (int(age or 0) + int(total)) / 1000, shown, kind)
    stamped = as_sent(stamped)
    capture, war, last, look, stop = "", None, None, False, None
    for i, (at, clock, said) in enumerate(stamped):
        if said.startswith("capture starting"):
            capture, war, last, look, stop = said, None, None, False, None
        if i in readings:
            last = readings[i]
            war = last if last[2] == "war" else war
            stop = last if last[3] == "stop" else stop
        look = look or said.startswith("war: a look is over")
        if not (sent := SENT.match(said)):
            continue
        sort = sent["id"] or sent["felt"] + " vibration"
        if sort in ("capture-stopped", "icon-test"):
            continue
        # A reading writes its line when it is done, after what it sent.
        of = next((readings[j] for j in range(i + 1, min(i + 8, len(stamped))) if j in readings and stamped[j][0] - at <= 1), None)
        if said.startswith("stop signal") and any(s.startswith("stop: frame kept") and t == at for t, _, s in stamped[max(0, i - 3):i]):
            of = (at, at, "war", "stop")
        if sort == "stops-read" and stop:
            due = since = stop[1]
        elif of and not look:
            due, since = of[1], of[1]
        else:
            of = war if sort in ("war", "war read vibration", "stop", "stops-read") else last
            if not of:
                continue
            since = of[1]
            due = min(at, of[0] + 20) if look else of[0]
        look = False
        silent, stood = 0, None
        for j in range(i, 0, -1):
            if stamped[j][0] < since - 1:
                break
            gap = stamped[j][0] - max(stamped[j - 1][0], int(since))
            silent = max(silent, gap)
            if gap > LIMIT and stood is None:
                stood = stamped[j][0]
        age = max(0, at - due)
        queued = sort in ("war", "war read vibration", "record read vibration", "item read vibration", "stops-read")
        yield capture, clock, sort, 0 if queued and (stood is None or stood - due <= LIMIT) else age, age, silent


def lateness(paths):
    found = {}
    for path in paths:
        for capture, clock, sort, old, since, silent in sends(pathlib.Path(path).read_text(errors="replace").splitlines()):
            found.setdefault((capture, clock, sort), (old, since, silent, path))
    print(f"{len(paths)} logs, {len(found)} sends, the same capture counted once; left out: more than {LIMIT} s old by the rule")
    for sort in sorted({key[2] for key in found}):
        ages = sorted(value[1] for key, value in found.items() if key[2] == sort)
        half, most = (ages[min(len(ages) - 1, int(part * len(ages)))] for part in (.5, .99))
        over = ", ".join(f">{limit} s {sum(v > limit for v in ages)}" for limit in (5, 10, 15, 20, 30, 60))
        out = sum(value[0] > LIMIT for key, value in found.items() if key[2] == sort)
        print(f"  {sort}: {len(ages)}, since due: median {half:.0f} s, p99 {most:.1f} s, longest {ages[-1]:.0f} s; {over}; left out {out}")
    for (_, clock, sort), (old, since, silent, path) in sorted(found.items(), key=lambda item: -item[1][1]):
        if since > 20:
            verdict = "left out" if old > LIMIT else "sent"
            print(f"  {since:6.0f} s after due, silent {silent:4.0f} s, {verdict}: {sort}, {clock}, {pathlib.Path(path).parent.name}")


def self_check():
    log = ["7:00:00 capture starting x", "7:00:01 notice sent [latest-scan]: a", "7:00:01 reading 1: live, item, 400 ms; age 600 ms, 0 waiting;",
           "7:00:05 reading 2: stop, war, 1000 ms; 0 waiting;", "7:02:00 war: a look is over", "7:02:00 notice sent [war]: b"]
    scan, war = sends(log)
    assert scan[3:5] == (1, 1) and war[3:] == (95, 95, 115), (scan, war)
    worked = ["7:00:00 capture starting x", "7:00:02 reading 1: stop, war, 1000 ms; age 1000 ms, 1 waiting;"]
    worked += [f"7:00:{second} stop: frame kept" for second in (20, 40)] + ["7:00:40 notice sent [stops-read]: a"]
    caught, = sends(worked)
    assert caught[3:5] == (0, 40), caught
    old, = sends(worked[:-1] + ["7:00:40 notice that 3 stops were missed"])
    assert old == caught, old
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
