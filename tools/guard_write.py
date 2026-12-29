"""tools/guard_write.sh for the Python tools: check(path, ...) ends the run before anything is written."""
import pathlib
import subprocess
import sys


def check(*paths):
    script = pathlib.Path(__file__).resolve().with_name("guard_write.sh")
    if subprocess.run(["sh", str(script), *(str(p) for p in paths if p)]).returncode:
        sys.exit(1)
