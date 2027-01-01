#!/usr/bin/env python3
"""Play a screen recording to the app's FrameSink: tools/replay/record.py [--again FROM-TO] [--fps N] [--ocr MS] [--screens FILE [--gap S]] [--jobs N] [--source DIR] REC.mp4 ...

The frames, what was read from them and the output stay under local/replay/rec/, which git ignores: recordings
show other players' names. A second run recognizes nothing again, and recordings already recognized play at once.
A file REC.NAME.scn beside REC.mp4 has lines to add to its scenario, such as what to expect, and each such file is a run of
its own. --screens writes what the app read of one recording as the screens of a scenario, at most one in --gap seconds and
none like the one before, for a file under tools/replay/scenarios once its expectations are added by hand. Without recordings, those under local/ that have such files are played. See docs/developer/replay.md.
"""
import argparse
import json
import pathlib
import subprocess
import sys

here = pathlib.Path(__file__).resolve().parent
sys.dont_write_bytecode = True
sys.path += [str(here), str(here.parent)]  # -I leaves them out
import guard_write
import jobs

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--fps", type=int, default=10, help="frames a second, the rate the app looks for stops at")
parser.add_argument("--ocr", type=int, default=400, help="milliseconds a reading takes on the phone")
parser.add_argument("--again", action="append", default=[], metavar="FROM-TO",
                    help="then look once more at these seconds of it, after a pause long enough to end the look before; repeatable")
parser.add_argument("--source", help="passed on to run.py")
parser.add_argument("--screens", type=pathlib.Path, help="write the screens the app read of the recording to this scenario file")
parser.add_argument("--gap", type=float, default=1.5, help="seconds between two screens of --screens, at least")
jobs.add_argument(parser, 4)
parser.add_argument("--setting", nargs=2, action="append", default=[], metavar=("KEY", "VALUE"),
                    help="a setting of the app for the run, such as timeEveryReading true, which logs what each reading took")
parser.add_argument("--wars", type=pathlib.Path, help="the wars the player has at the start: a wars.json of the app's")
parser.add_argument("recordings", nargs="*", type=pathlib.Path)
args = parser.parse_args()
local = here.parent.parent / "local"
rec, = guard_write.check(local / "replay/rec")


def beside(recording):
    """The files with lines to add to a recording's scenario."""
    return sorted(recording.parent.glob(f"{recording.stem}.*.scn"))


if args.screens:
    if len(args.recordings) != 1:
        parser.error("--screens takes one recording")
    args.screens, = guard_write.check(args.screens)
recordings = args.recordings or sorted(film for film in local.glob("*/*.m[op][v4]") if beside(film))


def to_sdr(recording):
    """What ffmpeg takes to give an HDR recording's frames the colours the app gets, as the system converts them."""
    probe = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries", "stream=color_transfer", "-of", "csv=p=0", str(recording)],
                           capture_output=True, text=True, check=True)
    if probe.stdout.strip(", \n") not in ("smpte2084", "arib-std-b67"):
        return [], ""
    return (["-hwaccel", "videotoolbox", "-hwaccel_output_format", "videotoolbox_vld"],
            "scale_vt=color_matrix=bt709:color_primaries=bt709:color_transfer=bt709,hwdownload,format=p010le,scale=in_color_matrix=bt709,")


def prepare(recording, added=None):
    name = f"{recording.stem}-{args.fps}fps"
    frames = rec / name
    if not (frames / "done").exists():
        frames.mkdir(parents=True, exist_ok=True)
        source, colours = to_sdr(recording)
        subprocess.run(["ffmpeg", "-v", "error", "-y", *source, "-i", str(recording), "-vf", f"{colours}fps={args.fps}", "-q:v", "2", str(frames / "%05d.jpg")], check=True)
        (frames / "done").touch()
    seconds = len(list(frames.glob("*.jpg"))) / args.fps
    run = f"{name}-{added.name.split('.')[-2]}" if added else name
    scenario = rec / f"{run}.scn"
    # The page stands still after each look, so that what is left to read is read and the look is over.
    lines, at = [f"setting {key} {value}" for key, value in args.setting] + ([f"wars {args.wars.resolve()}"] if args.wars else []) + [f"frames 0 {name} {args.fps} ocr={args.ocr}"], seconds + 30
    for span in args.again:
        start, stop = (float(x) for x in span.split("-"))
        part = rec / f"{name}-{span}"
        part.mkdir(exist_ok=True)
        for jpg in sorted(frames.glob("*.jpg"))[int(start * args.fps):int(stop * args.fps)]:
            if not (part / jpg.name).exists():
                (part / jpg.name).symlink_to(jpg)
        lines.append(f"frames {at:.0f} {part.name} {args.fps} ocr={args.ocr}")
        at += stop - start + 30
    # Last, so that an "end" among the lines added is the one that counts.
    scenario.write_text("\n".join(lines + [f"end {at:.0f}", added.read_text() if added else "", ""]))
    return recording, name, scenario, seconds


def recognized(name):
    """Whether every frame has its reading, so that a run of it does no recognizing and can go beside others."""
    return all(jpg.with_name(jpg.name + ".vision").exists() for jpg in (rec / name).glob("*.jpg"))


run_py = [sys.executable, str(here / "run.py")] + (["--source", args.source] if args.source else [])
# Built once, so that runs at once do not wait for one another to build.
subprocess.run(run_py + ["--build-only"], check=True)


def play(prepared):
    return subprocess.run(run_py + ["--no-build", str(prepared[2])], capture_output=True, text=True, check=False)


prepared = [prepare(recording, added) for recording in recordings for added in beside(recording) or [None]]
alike = [args.jobs == 1 or recognized(name) for _, name, _, _ in prepared]
# The first recognition of a recording is heavy: those are played one at a time, before the others start.
cold = {number: play(one) for number, one in enumerate(prepared) if not alike[number]}
warm = jobs.in_order(play, [one for number, one in enumerate(prepared) if alike[number]], args.jobs)
failed = False
for number, (recording, name, scenario, seconds) in enumerate(prepared):
    run = cold[number] if number in cold else next(warm)
    out = scenario.with_name(f"{scenario.stem}-{args.ocr}ms.out")
    out.write_text(run.stdout + run.stderr)
    failed |= run.returncode != 0
    print(f"== {scenario.stem}: {seconds:.1f} s, all output in {out}")
    print("\n".join(l for l in run.stdout.splitlines() if l[7:].startswith(("TOLD", "SAVED", "KEPT", "RANK", "RAID", "ROW")) or l.startswith("FAIL") or " checks, " in l
                    or l[7:].startswith("log   ") and any(w in l for w in ("war", "stop", "notice", "caught", "raid", "vibration"))))
    if run.returncode:
        print(run.stderr or run.stdout[-2000:])


def screens(out):
    """A scenario's screens and their times from the readings of a run. The first line of a reading holds the clock."""
    written, times, before, last = [], [], None, -args.gap
    for line in out.splitlines():
        words = line.split()
        if len(words) < 3 or words[1] != "read" or float(words[0]) - last < args.gap:
            continue
        rows = json.loads((rec / (words[2] + ".vision")).read_text())
        texts = [row["string"] for row in rows if row["box"][1] < 0.94]
        if texts == before:
            continue
        before, last, name = texts, float(words[0]), f"s{len(times) + 1}"
        written += [f"screen {name} ocr={args.ocr}", "plain"] + [
            f"{x + w / 2:.3f} {1 - y - h / 2:.3f} 0.90 {row['string']}" for row in rows if row["box"][1] < 0.94 for x, y, w, h in [row["box"]]]
        times.append(f"at {max(last - args.ocr / 1000, 0.1):.1f} {name}")
    return "\n".join(written + times + [f"end {last + 5:.0f}"]) + "\n"


if args.screens:
    args.screens.write_text(screens(run.stdout))
sys.exit(failed)
