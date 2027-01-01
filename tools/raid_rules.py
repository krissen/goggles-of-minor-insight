#!/usr/bin/env python3
"""Tries rules for counting a raid's start on the rows of tools/measure_raid.swift, at the paces the app reads at.

    tools/raid_rules.py local/raid-measure/0634.tsv ...     each recording's .grey file lies beside its .tsv;
                                                             without one for each, "stops" is left out
    tools/raid_rules.py --self-test                          the rules on made-up reads, the wrong cases among them

The rules count a start of the raid whose cost page was read, when its page with "Started:" or HOLD TO BATTLE is:
  R1  read later, however long after
  R2  read within a limit after the last read of the cost page, with no read of the list of raids between
  R3  read within a limit after the amber of a hold on START RAID was first read (a colour, not text)
  R4  as R2, and START RAID was orange in a look within a limit before it. The looks are their own, every 0.1 s, and
      measure the column "fill"; the last table says what other paces of looking give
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

LIMIT = {"R1": float("inf"), "R2": 10.0, "R3": 10.0, "R4": 10.0}
ORANGE, LOOK = 0.2, 0.1  # RaidHold.orange, and how often the app looks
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


def apply(rule, reads, limit=None, holds=()):
    """The starts that a rule counts from reads in order: (time, name, interval). `holds` are the times of orange looks."""
    limit = LIMIT[rule] if limit is None else limit
    pending = seen = clock = None
    left = float("-inf")
    was_amber, counted = False, []
    for t, kind, name, amber in reads:
        if amber and not was_amber:
            clock = t
        was_amber = amber
        if kind == "cost":
            pending, seen = name, t
        elif kind == "list" and rule in ("R2", "R4"):
            pending, left = None, t
        elif kind == "started" and pending == name:
            since = clock if rule == "R3" else seen
            if since is not None and t - since <= limit and (rule != "R4" or any(max(left, t - limit) < hold < t for hold in holds)):
                counted.append((t, name, t - since))
            # The started page is read again and again, and counts once.
            pending, left = None, t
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


def looks(rows, pace, phase):
    """The times of the looks at `pace` in which the button is orange."""
    found, now, i = [], float(rows[0]["t"]) + phase, 0
    while now <= float(rows[-1]["t"]):
        while i + 1 < len(rows) and float(rows[i + 1]["t"]) <= now:
            i += 1
        if rows[i].get("fill", "-") != "-" and float(rows[i]["fill"]) >= ORANGE:
            found.append(now)
        now += pace
    return found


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
    grey = pathlib.Path(path.removesuffix(".tsv") + ".grey")
    if not grey.exists():
        return rows, None
    data = grey.read_bytes()
    assert len(data) == SIZE * len(rows), f"{path}: the grey looks do not match the rows"
    return rows, [data[i:i + SIZE] for i in range(0, len(data), SIZE)]


def self_test():
    cost, started, lst = (lambda t: (t, "cost", "A", False)), (lambda t: (t, "started", "A", False)), (lambda t: (t, "list", None, False))
    amber = lambda t: (t, "cost", "A", True)
    holds = lambda reads: [t for t, _, _, held in reads if held]
    cases = {
        "own start": [cost(0), amber(1), cost(3), started(5)],
        "another starts it, seen by way of the list": [cost(0), lst(2), started(4)],
        "the same, the list not read": [cost(0), started(4)],
        "another starts it after an aborted hold, list read": [cost(0), amber(1), cost(3), lst(4), started(5)],
        "the same, the list not read ": [cost(0), amber(1), cost(3), started(5)],
        "another starts it a minute later, list not read": [cost(0), amber(1), cost(3), started(60)],
        "an aborted hold alone": [cost(0), amber(1), cost(3)],
    }
    expected = {"R1": [1, 1, 1, 1, 1, 1, 0], "R2": [1, 0, 1, 0, 1, 0, 0], "R3": [1, 0, 0, 1, 1, 0, 0], "R4": [1, 0, 0, 0, 1, 0, 0]}
    for rule, want in expected.items():
        got = [len(apply(rule, reads, holds=holds(reads))) for reads in cases.values()]
        assert got == want, (rule, got)
    print("case\t" + "\t".join(LIMIT))
    for name, reads in cases.items():
        print(name.strip() + "\t" + "\t".join("counts" if apply(rule, reads, holds=holds(reads)) else "-" for rule in LIMIT))
    # A start that R3 cannot see, its button never amber, is a start all the same.
    starts = [(5, "A", None, 9)]
    assert score(apply("R3", [cost(0), started(5)]), starts) == ({}, 0)
    assert score(apply("R2", [cost(0), started(5)]), starts) == ({0: 5}, 0)
    assert score([(5, "A", 1), (6, "A", 2), (7, "B", 1)], starts) == ({0: 1}, 2)
    assert sum(map(len, truth().values())) == 16


def main(paths):
    recordings = {p.rsplit("/", 1)[-1].removesuffix(".tsv"): load(p) for p in paths}
    known = truth()
    spans = {name: known.get(name, []) for name in recordings}  # a new recording has no starts until they are annotated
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
    if any(greys is None for _, greys in recordings.values()):
        del paces["stops"]
    print(f"\n{total} starts in {len(recordings)} recordings, {PHASES} phases: worst / median; false counts in all phases together")
    print("pace\trule\tcounted\tfalse\tlongest interval\tstarts whose amber was read (worst / median)")
    caches = {name: {} for name in recordings}
    held = {name: [looks(rows, LOOK, LOOK * k / PHASES) for k in range(PHASES)] for name, (rows, _) in recordings.items()}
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
                    found, wrong = score(apply(rule, sampled[name][k], holds=held[name][k]), spans[name])
                    right, false = right + len(found), false + wrong
                    longest = max([longest, *found.values()])
                totals.append(right)
            totals.sort()
            seen = f"{ambers[0]} / {ambers[len(ambers) // 2]}" if rule == "R3" else "-"
            print(f"{label}\t{rule}\t{totals[0]} / {totals[len(totals) // 2]}\t{false}\t{longest:.2f}\t{seen}")
    print("\norange looks in the 10 s before each start, all starts and phases\nlook every\tstarts with any (worst)\tlooks a start (least / median)")
    for pace in (0.1, 0.2, 0.5, 1.0, 1.5, 2.0):
        counts = [[sum(page - 10 <= t < page for t in looks(recordings[name][0], pace, pace * k / PHASES))
                   for name in recordings for page, *_ in spans[name]] for k in range(PHASES)]
        every = sorted(count for row in counts for count in row)
        if every:
            print(f"{pace} s\t{min(sum(c > 0 for c in row) for row in counts)} of {total}\t{every[0]} / {every[len(every) // 2]}")
    print("\norange in every frame: recording, from, to, filled to, the page read\n(a hold is over when the next orange is 0.3 s away)")
    for name, (rows, _) in recordings.items():
        runs = []
        for row in rows:
            if row.get("fill", "-") == "-" or float(row["fill"]) < ORANGE:
                continue
            t, text = float(row["t"]), row["text"]
            page = "started" if "Started:" in text else "cost" if "START RAID" in text or COST.search(text) else "other"
            if runs and t - runs[-1][1] < 0.3:
                runs[-1][1:3] = [t, max(runs[-1][2], float(row["fill"]))]
                runs[-1][3].add(page)
            else:
                runs.append([t, t, float(row["fill"]), {page}])
        for first, last, most, pages in runs:
            print(f"{name}\t{first:.2f}\t{last:.2f}\t{most:.2f}\t{' '.join(sorted(pages))}")


if __name__ == "__main__":
    usage.check(__doc__, "--self-test")
    if sys.argv[1:] == ["--self-test"]:
        self_test()
    elif len(sys.argv) > 1:
        main(sys.argv[1:])
    else:
        sys.exit(__doc__)
