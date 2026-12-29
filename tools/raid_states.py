#!/usr/bin/env python3
"""Folds the rows of tools/measure_raid.swift into the stretches that one state of the screen lasts.

    tools/raid_states.py local/raid-measure/recording.tsv [--min seconds]

One row per stretch of frames with the same button text, colour of the button's box (green, amber or red by its
hue, "-" for another), and the same answers to: heading "Kingdom Raid", a cost line, a "Started" line, the
screen of a fight. With it: when it began, how long it lasted, the mean brightness, the hue's range, where the
box was, and "still", the longest time within it that the screen stayed still enough for a detector of stops
(differ under 0.005). --min folds stretches shorter than that into a row that only counts them.
"""
import csv
import pathlib
import sys

sys.path.append(str(pathlib.Path(__file__).resolve().parent))  # -I leaves the script's directory out
sys.dont_write_bytecode = True
import usage

STILL = 0.005


def colour(hue):
    if hue == "-":
        return "-"
    h = int(hue)
    return "green" if 80 <= h <= 170 else "amber" if 25 <= h < 80 else "red" if h < 25 or h > 330 else "-"


def state(row):
    text = row["text"]
    # A box held from an earlier frame may lie on another page, so its colour says nothing.
    return (row["button"], "-" if row["box"] == "held" else colour(row["hue"]), row["head"] == "H", "Costs" in text, "Started:" in text, row["battle"] == "B")


def longest_still(rows, end):
    best, since = 0.0, None
    for i, row in enumerate(rows):
        if i and float(row["differ"]) < STILL:
            since = float(rows[i - 1]["t"]) if since is None else since
            best = max(best, float(row["t"]) - since)
        else:
            since = None
    return best


def main(args):
    shortest = float(args[args.index("--min") + 1]) if "--min" in args else 0.0
    with open(args[0], newline="") as f:
        rows = list(csv.DictReader(f, delimiter="\t", quoting=csv.QUOTE_NONE))
    runs = []
    for row in rows:
        if not runs or state(row) != state(runs[-1][0]):
            runs.append([])
        runs[-1].append(row)
    print("start\tlasts\tbutton\tcolour\thead\tcosts\tstarted\tfight\tlight\thue\ty\tstill")
    skipped = 0
    for i, run in enumerate(runs):
        start = float(run[0]["t"])
        end = float(runs[i + 1][0]["t"]) if i + 1 < len(runs) else float(run[-1]["t"])
        if end - start < shortest:
            skipped += 1
            continue
        if skipped:
            print(f"({skipped} shorter)")
            skipped = 0
        button, shade, head, costs, started, fight = state(run[0])
        hues = [int(r["hue"]) for r in run if r["hue"] != "-" and r["box"] != "held"]
        ys = [float(r["y"]) for r in run if r["y"] != "-" and r["box"] != "held"]
        light = sum(float(r["light"]) for r in run) / len(run)
        yn = lambda v: "yes" if v else "-"
        print("\t".join([f"{start:.2f}", f"{end - start:.2f}", button, shade, yn(head), yn(costs), yn(started), yn(fight), f"{light:.3f}",
                         f"{min(hues)}..{max(hues)}" if hues else "-", f"{min(ys):.3f}..{max(ys):.3f}" if ys else "-",
                         f"{longest_still(run, end):.2f}"]))


if __name__ == "__main__":
    usage.check(__doc__, "--min")
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    main(sys.argv[1:])
