#!/usr/bin/env python3
"""What a stricter raid rule costs in real starts, measured on the recordings' texts.

Each variant patches a copy of the package and reads the test matrix at several paces, twenty phases each.
`real` is the recorded starts found out of those annotated, `other` the phases in which another player's raid
is counted, `coin` the phases in which the made-up misread coin gives a wrong cost.
Takes a minute per variant and builds Swift, so run it through the heavy lock.
"""

import argparse
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
READER = "Sources/GogglesCore/RaidReader.swift"
TESTS = "Tests/GogglesCoreTests/RaidReaderTests.swift"
LIMIT = "public static let limit: TimeInterval = 10"
COUNT = "if time.timeIntervalSince(cost.seen) <= Self.limit {"
TWICE = "if time.timeIntervalSince(cost.seen) <= Self.limit, cost.costs[Self.most(cost.costs)]! >= 2 {"
VARIANTS = {
    "as built (10 s)": [],
    "limit 8 s": [(LIMIT, LIMIT[:-2] + "8")],
    "limit 6 s": [(LIMIT, LIMIT[:-2] + "6")],
    "limit 4 s": [(LIMIT, LIMIT[:-2] + "4")],
    "cost read twice": [(COUNT, TWICE)],
}
MEASURE = """
extension RaidReaderTests {
    func testMeasure() throws {
        let matrix = try matrix()
        for pace in [0.5, 2.5, 4, 8] {
            var found = 0, of = 0, other = 0, coin = 0
            for (kind, rows, expected) in matrix {
                let recorded = kind.allSatisfy(\\.isNumber)
                for phase in 0..<20 {
                    let starts = Self.starts(Self.events(Self.paced(rows, pace, phase: pace * Double(phase) / 20)))
                    if recorded {
                        var hit: Set<Int> = []
                        for start in starts {
                            if let at = expected.lastIndex(where: { $0.raid == start.raid && $0.cost == start.cost
                                && $0.t <= start.time.timeIntervalSince1970 + 0.05 }) { hit.insert(at) }
                        }
                        found += hit.count
                        of += expected.count
                    } else if kind == "another member's raid from the list" {
                        other += starts.isEmpty ? 0 : 1
                    } else if kind == "the coin read as a digit" {
                        coin += starts.contains { $0.cost != 650 } ? 1 : 0
                    }
                }
            }
            print("MEASURE \\(pace) \\(found)/\\(of) \\(other)/20 \\(coin)/20")
        }
    }
}
"""


def main() -> int:
    argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter).parse_args()
    print(f"{'variant':<18}{'pace':>6}{'real':>10}{'other':>8}{'coin':>8}")
    with tempfile.TemporaryDirectory() as tmp:
        copy = Path(tmp)
        for name in ("Sources", "Tests"):
            shutil.copytree(ROOT / name, copy / name, symlinks=False)
        shutil.copy(ROOT / "Package.swift", copy)
        reader, tests = (copy / READER).read_text(), (copy / TESTS).read_text()
        (copy / TESTS).write_text(tests + MEASURE)
        for name, patches in VARIANTS.items():
            text = reader
            for old, new in patches:
                if text.count(old) != 1:
                    sys.exit(f"{READER} no longer has: {old}")
                text = text.replace(old, new)
            (copy / READER).write_text(text)
            run = subprocess.run(["swift", "test", "--filter", "RaidReaderTests.testMeasure"], cwd=copy,
                                 capture_output=True, text=True, timeout=500, check=False)
            rows = re.findall(r"^MEASURE (\S+) (\S+) (\S+) (\S+)$", run.stdout, re.MULTILINE)
            if run.returncode or not rows:
                sys.exit(run.stdout[-3000:] + run.stderr[-3000:])
            for pace, real, other, coin in rows:
                print(f"{name:<18}{pace:>6}{real:>10}{other:>8}{coin:>8}", flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
