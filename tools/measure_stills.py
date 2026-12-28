#!/usr/bin/env python3
"""Measures how well the page's standing still can be told in a recording, for the limits in tools/stitch_war.swift.

    swift tools/stitch_war.swift --fps 10 --frames local/war/paused.mp4 local/stitch/paused > local/stitch/paused.txt
    tools/measure_stills.py local/war/paused.mp4 local/stitch/paused.txt

The second file says where on the page each tenth of a second is, and so when the page truly stood still: at least
three frames in a row in one place, give or take a pixel. Against those stops it prints:
  stops    their list, place in pixels and length in seconds (to about a tenth)
  freeze   for each noise limit of ffmpeg's freezedetect: the periods found, the stops that hold the middle of one,
           and the periods whose middle is in movement
  live     for a capture that compares each look with the last: how often it looks, the limit in per cent of full
           scale and how long it has to hold, and the same two counts, over all the moments it can begin at
Several recordings can be given, each followed by its log. Needs ffmpeg and numpy.
"""
import re
import subprocess
import sys

import numpy as np

STILL = 0.25


def track(log):
    with open(log) as lines:
        rows = [re.match(r" *(\d+\.\d+)  (attack|defence)  (-?\d+)  ", line) for line in lines]
    return [(float(m[1]), m[2], int(m[3])) for m in rows if m]


def stops(track):
    found, i = [], 0
    while i < len(track):
        j = i
        while j + 1 < len(track) and track[j + 1][1] == track[i][1] and abs(track[j + 1][2] - track[i][2]) <= 1 and track[j + 1][0] - track[j][0] < 0.15:
            j += 1
        if j - i >= 2:
            found.append((track[i][0], track[j][0], track[i][1], track[i][2]))
        i = j + 1
    return found


def moving(track, at):
    """Whether the page moves more than ten pixels, or changes list, around a moment. None when it is not on the page."""
    near = [row for row in track if abs(row[0] - at) <= 0.11]
    if not near:
        return None
    places = [row[2] for row in near]
    return len({row[1] for row in near}) > 1 or max(places) - min(places) > 10


def freezes(recording, noise):
    log = subprocess.run(["ffmpeg", "-hide_banner", "-nostdin", "-i", recording, "-an", "-vf", f"freezedetect=n={noise}:d={STILL}", "-f", "null", "-"],
                         capture_output=True, text=True, check=True).stderr
    starts, ends = ([float(x) for x in re.findall(rf"freeze_{name}: ([\d.]+)", log)] for name in ("start", "end"))
    return starts, ends


def pictures(recording):
    """The list's part of the screen in grey, 60 times a second and 150 pixels wide."""
    raw = subprocess.run(["ffmpeg", "-v", "error", "-nostdin", "-i", recording, "-an", "-vf", "fps=60,scale=150:326:flags=area,format=gray", "-f", "rawvideo", "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.uint8).reshape(-1, 326, 150)[:, 29:285].astype(np.int16)


def main():
    if len(sys.argv) < 3 or len(sys.argv) % 2 == 0:
        sys.exit(__doc__)
    live = {}
    for recording, log in zip(sys.argv[1::2], sys.argv[2::2]):
        rows = track(log)
        still = stops(rows)
        if not still:
            sys.exit(f"{log}: no stops; was it made with --fps 10 --frames?")
        print(f"== {recording}\nstops    " + ", ".join(f"{s[2]} {s[3]}: {s[1] - s[0] + 0.1:.1f}" for s in still))
        for noise in (0.001, 0.002, 0.003, 0.005, 0.01, 0.02):
            starts, ends = freezes(recording, noise)
            middles = [(a + b) / 2 for a, b in zip(starts, ends + [rows[-1][0] + 0.1])]
            hit = {i for i, s in enumerate(still) for m in middles if s[0] - 0.06 <= m <= s[1] + 0.06}
            print(f"freeze   {noise}: {len(middles)} periods, {len(hit)} of {len(still)} stops, {sum(moving(rows, m) is True for m in middles)} moving")
        film = pictures(recording)
        for look in (0.1, 0.25, 0.5, 1):
            step, need = round(look * 60), max(1, int(np.ceil(STILL / look)))
            for limit in (0.3, 0.5, 1):
                count = live.setdefault((look, limit), [0, 0, 0, 0])
                for phase in range(0, step, max(1, step // 6)):
                    hit, run = set(), 0
                    for at in range(phase + step, len(film), step):
                        run = run + 1 if np.abs(film[at] - film[at - step]).mean() / 2.55 < limit else 0
                        if run != need or moving(rows, at / 60) is None:
                            continue
                        inside = [i for i, s in enumerate(still) if s[0] - 0.08 <= at / 60 <= s[1] + 0.12]
                        hit.update(inside)
                        count[2] += 1
                        count[3] += not inside and moving(rows, at / 60)
                    count[0] += len(hit)
                    count[1] += len(still)
    for (look, limit), (hit, total, picks, wrong) in live.items():
        print(f"live     a look each {look} s, limit {limit}: {100 * hit / total:.0f}% of the stops, {wrong} of {picks} frames moving")


main()
