"""tools/guard_write.sh for the Python tools: check(path, ...) ends the run before anything is written."""
import pathlib
import subprocess
import sys


def check(*paths):
    """The paths to write to, in the order given; None stays None."""
    script = pathlib.Path(__file__).resolve().with_name("guard_write.sh")
    run = subprocess.run(["sh", str(script), *(str(p) for p in paths if p)], stdout=subprocess.PIPE, text=True, check=False)
    if run.returncode:
        sys.exit(1)
    written = iter(run.stdout.splitlines())
    return [pathlib.Path(next(written)) if p else None for p in paths]
