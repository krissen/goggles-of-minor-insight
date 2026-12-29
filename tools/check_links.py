#!/usr/bin/env python3
"""Lists relative links in the Markdown files that do not resolve. Run from anywhere: python3 -I tools/check_links.py
(add --self-test to test the check itself).

Reads every .md file that git tracks. A link to a file that is not there, or to a heading that the file does not have,
is printed, and the exit status is then 1. Links with a scheme (https:, mailto:) are not followed.
Only inline links and reference definitions are read, not HTML tags.
"""

import pathlib
import re
import subprocess
import sys

sys.path.append(str(pathlib.Path(__file__).resolve().parent))  # -I leaves the script's directory out
sys.dont_write_bytecode = True
import usage

ROOT = pathlib.Path(__file__).resolve().parent.parent
LINK = re.compile(r"\]\(\s*<?([^)\s>]+)|^\[[^\]]+\]:\s*(\S+)", re.MULTILINE)


def prose(text):
    """The text without fenced code, inline code and comments, where a link is not a link."""
    return re.sub(r"<!--.*?-->|^ *```.*?^ *```|`[^`\n]*`", "", text, flags=re.MULTILINE | re.DOTALL)


def anchors(text):
    """The anchors GitHub makes of the headings."""
    headings = re.findall(r"^#+ +(.*?) *$", re.sub(r"^ *```.*?^ *```", "", text, flags=re.MULTILINE | re.DOTALL), re.MULTILINE)
    return {re.sub(r"[^\w\- ]", "", h.lower()).replace(" ", "-") for h in headings}


def broken(file, text):
    for match in LINK.finditer(prose(text)):
        link = match[1] or match[2]
        if re.match(r"[a-z]+:", link):
            continue
        path, _, anchor = link.partition("#")
        target = file.parent / path if path else file
        if not target.exists() or anchor and target.suffix == ".md" and anchor not in anchors(target.read_text()):
            yield link


if __name__ == "__main__":
    usage.check(__doc__, "--self-test")
    if "--self-test" in sys.argv:
        here = ROOT / "README.md"
        assert list(broken(here, "[a](nowhere.md) [b](#no-such-heading)\n[c]: gone/x")) == ["nowhere.md", "#no-such-heading", "gone/x"]
        assert not list(broken(here, "[a](LICENSE) [b](https://x.se) `[c](d)` <!-- [e](f) --> [g](#orna-goggles)"))
        print("Self-test passed.")
        sys.exit()
    files = subprocess.run(["git", "-C", str(ROOT), "ls-files", "*.md"], capture_output=True, text=True, check=True).stdout.split("\n")
    found = [f"{name}: {link}" for name in files if name for link in broken(ROOT / name, (ROOT / name).read_text())]
    print("\n".join(found) if found else "All relative links resolve.")
    sys.exit(1 if found else 0)
