#!/usr/bin/env python3
"""Play scenarios to the app's FrameSink on this Mac: tools/replay/run.py [--jobs N] [--source DIR] [SCENARIO ...]

Without scenarios, those in tools/replay/scenarios. --source takes the app and GogglesCore of another checkout,
such as an export of an earlier commit. See docs/developer/replay.md.
"""
import argparse
import os
import pathlib
import resource
import subprocess
import sys
import tempfile
import time

here = pathlib.Path(__file__).resolve().parent
root = here.parent.parent
sys.dont_write_bytecode = True
sys.path += [str(here), str(root / "tools")]  # -I leaves them out
import guard_write
import jobs

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--source", type=pathlib.Path, default=root)
jobs.add_argument(parser, 16)
parser.add_argument("--build-only", action="store_true", help="build the program and play nothing")
parser.add_argument("--no-build", action="store_true", help="play with the program as it was last built")
parser.add_argument("--list", action="store_true", help="say what each scenario guards")
parser.add_argument("scenarios", nargs="*", type=pathlib.Path)
args = parser.parse_args()
source = args.source.resolve()
every = sorted((here / "scenarios").glob("*.scn"))
if args.list:
    for scenario in args.scenarios or every:
        print(f"{scenario.stem:32}{scenario.read_text().splitlines()[0].lstrip('# ')}")
    sys.exit()

catalog = "Sources/GogglesCore/Resources/items.json"
if not (source / catalog).is_file():  # the run would go on, with no item read
    sys.exit(f"replay: missing {source / catalog}; run tools/new_worktree.sh {source.name} --relink, or copy the file there")


def change(text, old, new):
    if text.count(old) != 1:
        sys.exit(f"replay: App/GogglesApp.swift no longer has exactly one {old!r}; fit tools/replay/run.py to it")
    return text.replace(old, new)


app = (source / "App/GogglesApp.swift").read_text()
# FrameSink and what stands after it, as the app has it, with the three places a Mac cannot take it as it stands.
sink = app[app.index("/// How a stop is told to the player"):]
sink = change(sink, "NSObject, SCStreamOutput, @unchecked Sendable", "NSObject, @unchecked Sendable")
sink = change(sink, "func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {\n        guard type == .screen, ",
              "func deliver(_ sampleBuffer: CMSampleBuffer) {\n        guard ")
line = "private static func log(_ line: String, to file: String) {\n"
sink = change(sink, line, line + '        if file == DiagnosticsLog.file { Replay.out("log   " + line.drop { $0 != " " }.dropFirst().trimmingCharacters(in: .newlines)) }\n')
# A build that does not know whether the app is in front cannot be told, and reads on.
front = "inFront(on)" if "func inFront(_ on: Bool)" in sink else 'Replay.out("front: this build has no notion of it")'
sink += f"\nextension FrameSink {{\n    func harnessFront(_ on: Bool) {{ {front} }}\n}}\n"
# What the rows of Start would say, printed each time it changes. An older checkout has no such rows.
rows = """[LastItem.load().map { ("items", $0.lastRead) }, RankStore.load().lastRead(now: Date()).map { ("record", $0) }, WarStore.load().lastRead(now: Date()).map { ("war", $0) }RAIDROW]
            .compactMap { $0 }.map { "ROW   \\($0.0): \\($0.1.isLeft ? "left" : "read") \\($0.1.what)" }""" if (source / "Sources/GogglesCore/LastRead.swift").is_file() else "[]"
rows = rows.replace("RAIDROW", ', RaidStore.load().lastRead.map { ("raids", $0) }' if (source / "App/Raids.swift").is_file() else "")
sink += f"\nextension FrameSink {{\n    func harnessRows() -> [String] {{\n        {rows}\n    }}\n}}\n"
sink = "// Made by tools/replay/run.py from App/GogglesApp.swift.\nimport CoreImage\nimport CoreMedia\nimport Foundation\nimport GogglesCore\nimport os\n\n" + sink

shim = (here / "Shim.swift").read_text()
if not (source / "App/Raids.swift").is_file():
    shim = shim[:shim.index("// Raids. ")]
# The stores' files, which the app asks whether the last read failed; the replay's never do.
if (source / "Sources/GogglesCore/KeptFile.swift").is_file():
    stores = ["WarStore", "RankStore", "WishlistStore"] + (["RaidStore"] if (source / "App/Raids.swift").is_file() else [])
    shim += "enum KeptKind { case raids, wars, record, wishlists; var locked: String { \"\" } }\n"
    for store in stores:
        shim += f'extension {store} {{ static let file = KeptFile(URL(fileURLWithPath: "/dev/null/{store}"), empty: 0) {{ _ in }} }}\n'
package, = guard_write.check(root / "local/replay" / ("pkg" if source == root else f"pkg-{source.name}"))
if not args.no_build:
    (package / "Sources").mkdir(parents=True, exist_ok=True)
    files = {
        "Package.swift": f"""// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "Replay", platforms: [.macOS(.v14)],
    dependencies: [.package(name: "GogglesCore", path: "{source}")],
    targets: [.executableTarget(name: "Replay", dependencies: [.product(name: "GogglesCore", package: "GogglesCore")], path: "Sources")])
""",
        "Sources/FrameSink.swift": sink,
        "Sources/Shim.swift": shim,
        "Sources/Main.swift": (here / "Main.swift").read_text(),
    }
    for name, text in files.items():
        path = package / name
        if not path.exists() or path.read_text() != text:  # unchanged files are not built again
            path.write_text(text)

    build = subprocess.run(["swift", "build", "--package-path", str(package)], capture_output=True, text=True, check=False)
    if build.returncode:
        sys.exit("\n".join(l for l in (build.stdout + build.stderr).splitlines() if "error" in l) or build.stdout)
if args.build_only:
    sys.exit()
binary = package / ".build/debug/Replay"


def play(numbered):
    number, scenario = numbered
    # shortcut: a run.py that is killed leaves ~/Library/Preferences/replay-*.plist behind; delete them by hand if they pile up.
    # The app's settings are kept by the program's name, not under CFFIXED_USER_HOME, so each run at once needs its own.
    name = f"replay-{os.getpid()}-{number}"
    with tempfile.TemporaryDirectory() as home:
        link = pathlib.Path(home, name)
        link.symlink_to(binary)
        started = time.monotonic()
        try:
            # With one job the output comes as it is printed.
            run = subprocess.run([str(link), str(scenario.resolve())], env={**os.environ, "CFFIXED_USER_HOME": home}, timeout=600, check=False,
                                 stdout=None if args.jobs == 1 else subprocess.PIPE, stderr=None if args.jobs == 1 else subprocess.STDOUT)
        finally:
            subprocess.run(["defaults", "delete", name], capture_output=True, check=False)
            (pathlib.Path.home() / f"Library/Preferences/{name}.plist").unlink(missing_ok=True)
        return run, time.monotonic() - started


def cpu():
    used = resource.getrusage(resource.RUSAGE_CHILDREN)
    return used.ru_utime + used.ru_stime


scenarios = args.scenarios or every
failed, in_turn, started, cpu_before = [], 0.0, time.monotonic(), cpu()
results = jobs.in_order(play, enumerate(scenarios), args.jobs)
for scenario in scenarios:
    print(f"== {scenario.name}", flush=True)
    run, seconds = next(results)
    if run.stdout:
        sys.stdout.buffer.write(run.stdout)
        sys.stdout.flush()
    in_turn += seconds
    if run.returncode:
        failed.append(scenario.name)
print(f"replay: {'failed: ' + ', '.join(failed) if failed else 'all passed'} "
      f"({time.monotonic() - started:.1f} s, {in_turn:.1f} s in turn, {cpu() - cpu_before:.1f} s CPU)")
sys.exit(bool(failed))
