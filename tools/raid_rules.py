#!/usr/bin/env python3
"""Tries rules for counting a raid's start on the rows of tools/measure_raid.swift, at the paces the app reads at.

    tools/raid_rules.py local/raid-measure/0634.tsv ...     each recording's .grey file lies beside its .tsv
    tools/raid_rules.py --self-test                          the rules on made-up reads, the wrong cases among them

The rules count a start of the raid whose cost page was read, when its page with "Started:" or HOLD TO BATTLE is:
  R1  read later, however long after
  R2  read within a limit after the last read of the cost page, with no read of the list of raids between
  R3  read within a limit after the amber of a hold on START RAID was first read (a colour, not text)
The paces: "every" reads each frame; "2 s" and "0.5 s" read a changed screen at once when the pace allows and else
what is on the screen when it does, as the app's reader does; "stops" reads what the stop detector of the branch
feat/capture-stops keeps, looking every 0.1 s. Each pace is tried at many phases of its first read.
"""
import csv
import pathlib
import re
import sys

sys.path.append(str(pathlib.Path(__file__).resolve().parent))  # -I leaves the script's directory out
sys.dont_write_bytecode = True
import usage

LIMIT = {"R1": float("inf"), "R2": 10.0, "R3": 10.0}
PHASES = 40
SIZE = 150 * 227
COST = re.compile(r"(?<!\d)(\d{1,3}(?: ?\d{3})*)\s*orns")


def parse(row):
    """What one read of a frame says: (time, kind, name, amber)."""
    lines = row["text"].split(" | ")
    name = None
    if row["head"] == "H" and "Kingdom Raid" in lines[:-1]:
        # A cost page can say "(BERSERK)" and its started page not, and the other way round.
        name = lines[lines.index("Kingdom Raid") + 1].replace(" (BERSERK)", "")
    text = row["text"]
    amber = row["box"] in ("text", "cost") and row["hue"] != "-" and 25 <= int(row["hue"]) < 80 and bool(
        "START RAID" in text or COST.search(text)) and "Started:" not in text and "HOLD TO BATTLE" not in text
    kind = None
    if "KINGDOM RAIDS" in text:
        kind = "list"
    elif name and ("Started:" in text or "HOLD TO BATTLE" in text):
        kind = "started"
    elif name and "START RAID" in text and COST.search(text):
        kind = "cost"
    return float(row["t"]), kind, name, amber


def apply(rule, reads, limit=None):
    """The starts that a rule counts from reads in order: (time, name, interval)."""
    limit = LIMIT[rule] if limit is None else limit
    pending = seen = clock = None
    was_amber, counted = False, []
    for t, kind, name, amber in reads:
        if amber and not was_amber:
            clock = t
        was_amber = amber
        if kind == "cost":
            pending, seen = name, t
        elif kind == "list" and rule == "R2":
            pending = None
        elif kind == "started" and pending == name:
            since = clock if rule == "R3" else seen
            if since is not None and t - since <= limit:
                counted.append((t, name, t - since))
            # The started page is read again and again, and counts once.
            pending = None
    return counted


def changed(a, b):
    return float(b["differ"]) >= 0.0003 or any(a[k] != b[k] for k in ("r", "g", "b", "y"))


def paced(rows, pace, phase):
    """The rows read at a pace: a changed screen at once when allowed, else the screen as it is when allowed."""
    reads, allowed, waiting = [], float(rows[0]["t"]) + phase, True
    for i, row in enumerate(rows):
        t = float(row["t"])
        waiting = waiting or (i > 0 and changed(rows[i - 1], row))
        if waiting and t >= allowed:
            reads.append(row)
            allowed, waiting = t + pace, False
    return reads


def difference(a, b):
    return sum(abs(x - y) for x, y in zip(a, b)) / len(a) / 255


def stops(rows, greys, phase, cache):
    """The rows the stop detector keeps when it looks every 0.1 s from `phase` seconds into the recording."""
    def differs(i, j):
        if (i, j) not in cache:
            cache[i, j] = 0.0 if i == j else difference(greys[i], greys[j])
        return cache[i, j]
    reads, last, still, told, kept, i = [], None, None, False, None, 0
    now = float(rows[0]["t"]) + phase
    while now <= float(rows[-1]["t"]):
        while i + 1 < len(rows) and float(rows[i + 1]["t"]) <= now:
            i += 1
        if last is not None and differs(last[1], i) < 0.005:
            still = last[0] if still is None else still
            if not told and now - still >= 0.199:
                told = True
                if kept is None or differs(kept, i) >= 0.005:
                    # Read when kept: what is on the screen then, at the time it was seen.
                    reads.append(dict(rows[i], t=f"{now:.3f}"))
                    kept = i
        else:
            still, told = None, False
        last = (now, i)
        now += 0.1
    return reads


TRUTH = pathlib.Path(__file__).resolve().parent.parent / "Tests/GogglesCoreTests/Fixtures/raid-truth.tsv"


def truth():
    """The starts of each recording as annotated, never as a rule under test finds them: (page, raid, hold, gone)."""
    lines = [line for line in TRUTH.read_text().splitlines() if not line.startswith("#")]
    starts = {}
    for row in csv.DictReader(lines, delimiter="\t"):
        of = starts.setdefault(row["recording"], [])
        if row["kind"] == "start":
            hold = None if row["hold"] == "-" else float(row["hold"])
            of.append((float(row["page"]), row["raid"], hold, float(row["gone"])))
    return starts


def score(counted, starts):
    """(the starts found, each with its interval; false counts) of what a rule counted in one recording."""
    found, false = {}, 0
    for t, raid, interval in counted:
        # The latest start of that raid before the count, and each start once.
        at = max((i for i, (page, other, *_) in enumerate(starts) if other == raid and page <= t + 0.05), default=None)
        if at is None or at in found:
            false += 1
        else:
            found[at] = interval
    return found, false


def load(path):
    with open(path, newline="") as f:
        rows = list(csv.DictReader(f, delimiter="\t", quoting=csv.QUOTE_NONE))
    with open(path.removesuffix(".tsv") + ".grey", "rb") as f:
        data = f.read()
    assert len(data) == SIZE * len(rows), f"{path}: the grey looks do not match the rows"
    return rows, [data[i:i + SIZE] for i in range(0, len(data), SIZE)]


def self_test():
    cost, started, lst = (lambda t: (t, "cost", "A", False)), (lambda t: (t, "started", "A", False)), (lambda t: (t, "list", None, False))
    amber = lambda t: (t, "cost", "A", True)
    cases = {
        "own start": [cost(0), amber(1), cost(3), started(5)],
        "another starts it, seen by way of the list": [cost(0), lst(2), started(4)],
        "the same, the list not read": [cost(0), started(4)],
        "another starts it after an aborted hold, list read": [cost(0), amber(1), cost(3), lst(4), started(5)],
        "the same, the list not read ": [cost(0), amber(1), cost(3), started(5)],
        "another starts it a minute later, list not read": [cost(0), amber(1), cost(3), started(60)],
        "an aborted hold alone": [cost(0), amber(1), cost(3)],
    }
    expected = {"R1": [1, 1, 1, 1, 1, 1, 0], "R2": [1, 0, 1, 0, 1, 0, 0], "R3": [1, 0, 0, 1, 1, 0, 0]}
    for rule, want in expected.items():
        got = [len(apply(rule, reads)) for reads in cases.values()]
        assert got == want, (rule, got)
    print("case\t" + "\t".join(LIMIT))
    for name, reads in cases.items():
        print(name.strip() + "\t" + "\t".join("counts" if apply(rule, reads) else "-" for rule in LIMIT))
    # A start that R3 cannot see, its button never amber, is a start all the same.
    starts = [(5, "A", None, 9)]
    assert score(apply("R3", [cost(0), started(5)]), starts) == ({}, 0)
    assert score(apply("R2", [cost(0), started(5)]), starts) == ({0: 5}, 0)
    assert score([(5, "A", 1), (6, "A", 2), (7, "B", 1)], starts) == ({0: 1}, 2)
    assert sum(map(len, truth().values())) == 11


def main(paths):
    recordings = {p.rsplit("/", 1)[-1].removesuffix(".tsv"): load(p) for p in paths}
    known = truth()
    spans = {name: known[name] for name in recordings}
    total = sum(map(len, spans.values()))
    print("intervals at every frame, seconds (- where the rule does not count the start)")
    print("recording\tR2 last cost to started\tR3 first amber to started\tstarted page in view")
    for name, (rows, _) in recordings.items():
        reads = [parse(r) for r in rows]
        columns = []
        for rule in ("R2", "R3"):
            found, _ = score(apply(rule, reads, float("inf")), spans[name])
            columns.append(", ".join(f"{found[i]:.2f}" if i in found else "-" for i in range(len(spans[name]))))
        columns.append(", ".join(f"{gone - page:.2f}" for page, _, _, gone in spans[name]))
        print("\t".join([name, *columns]))
    paces = {"every": None, "2 s": 2.0, "stops": "stops", "0.5 s": 0.5, "2 s, reading takes 2.5 s": 2.5}
    print(f"\n{total} starts in {len(recordings)} recordings, {PHASES} phases: worst / median; false counts in all phases together")
    print("pace\trule\tcounted\tfalse\tlongest interval\tstarts whose amber was read (worst / median)")
    caches = {name: {} for name in recordings}
    for label, pace in paces.items():
        sampled = {}
        for name, (rows, greys) in recordings.items():
            if pace is None:
                sampled[name] = [[parse(r) for r in rows]]
                continue
            span = 0.1 if pace == "stops" else pace
            sampled[name] = [[parse(r) for r in (stops(rows, greys, span * k / PHASES, caches[name]) if pace == "stops"
                                                 else paced(rows, pace, span * k / PHASES))] for k in range(PHASES)]
        phases = range(len(next(iter(sampled.values()))))
        ambers = sorted(sum(hold is not None and any(a and hold - 0.05 <= t <= page for t, _, _, a in sampled[n][k])
                            for n in recordings for page, _, hold, _ in spans[n]) for k in phases)
        for rule in LIMIT:
            totals, false, longest = [], 0, 0.0
            for k in phases:
                right = 0
                for name in recordings:
                    found, wrong = score(apply(rule, sampled[name][k]), spans[name])
                    right, false = right + len(found), false + wrong
                    longest = max([longest, *found.values()])
                totals.append(right)
            totals.sort()
            seen = f"{ambers[0]} / {ambers[len(ambers) // 2]}" if rule == "R3" else "-"
            print(f"{label}\t{rule}\t{totals[0]} / {totals[len(totals) // 2]}\t{false}\t{longest:.2f}\t{seen}")


if __name__ == "__main__":
    usage.check(__doc__, "--self-test")
    if sys.argv[1:] == ["--self-test"]:
        self_test()
    elif len(sys.argv) > 1:
        main(sys.argv[1:])
    else:
        sys.exit(__doc__)
