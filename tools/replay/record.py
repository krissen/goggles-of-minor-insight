#!/usr/bin/env python3
"""Play a screen recording to the app's FrameSink: tools/replay/record.py [--again FROM-TO] [--fps N] [--ocr MS] [--source DIR] REC.mp4 ...

The frames, what was read from them and the output stay under local/replay/rec/, which git ignores: recordings
show other players' names. A second run recognizes nothing again. See docs/developer/replay.md.
"""
import argparse
import pathlib
import subprocess
import sys

here = pathlib.Path(__file__).resolve().parent
sys.dont_write_bytecode = True
sys.path.append(str(here.parent))  # -I leaves it out
import guard_write

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--fps", type=int, default=10, help="frames a second, the rate the app looks for stops at")
parser.add_argument("--ocr", type=int, default=400, help="milliseconds a reading takes on the phone")
parser.add_argument("--again", action="append", default=[], metavar="FROM-TO",
                    help="then look once more at these seconds of it, after a pause long enough to end the look before; repeatable")
parser.add_argument("--source", help="passed on to run.py")
parser.add_argument("--setting", nargs=2, action="append", default=[], metavar=("KEY", "VALUE"),
                    help="a setting of the app for the run, such as timeEveryReading true, which logs what each reading took")
parser.add_argument("--wars", type=pathlib.Path, help="the wars the player has at the start: a wars.json of the app's")
parser.add_argument("recordings", nargs="+", type=pathlib.Path)
args = parser.parse_args()
rec, = guard_write.check(here.parent.parent / "local/replay/rec")
failed = False
for recording in args.recordings:
    name = f"{recording.stem}-{args.fps}fps"
    frames = rec / name
    if not (frames / "done").exists():
        frames.mkdir(parents=True, exist_ok=True)
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(recording), "-vf", f"fps={args.fps}", "-q:v", "2", str(frames / "%05d.jpg")], check=True)
        (frames / "done").touch()
    seconds = len(list(frames.glob("*.jpg"))) / args.fps
    scenario = rec / f"{name}.scn"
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
    scenario.write_text("\n".join(lines + [f"end {at:.0f}", ""]))
    command = [sys.executable, str(here / "run.py")] + (["--source", args.source] if args.source else []) + [str(scenario)]
    run = subprocess.run(command, capture_output=True, text=True, check=False)
    out = rec / f"{name}-{args.ocr}ms.out"
    out.write_text(run.stdout + run.stderr)
    failed |= run.returncode != 0
    print(f"== {recording.name}: {seconds:.1f} s, all output in {out}")
    print("\n".join(l for l in run.stdout.splitlines() if l[7:].startswith(("TOLD", "SAVED", "KEPT", "RANK", "RAID", "ROW"))
                    or l[7:].startswith("log   ") and any(w in l for w in ("war", "stop", "notice", "caught", "raid"))))
    if run.returncode:
        print(run.stderr or run.stdout[-2000:])
sys.exit(failed)
