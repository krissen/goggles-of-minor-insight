#!/usr/bin/env python3
"""Puts the notice about an item together in Swedish, in the forms NoticeSentenceTests has in English, and checks
that each is made of whole sentences and fits a banner: python3 -I tools/check_notices_sv.py

`swift test` has no string catalog. Here a small program gets the app's Swedish beside its binary, under local/.
"""
import pathlib
import subprocess
import sys

root = pathlib.Path(__file__).resolve().parent.parent
sys.dont_write_bytecode = True
sys.path.append(str(root / "tools"))  # -I leaves it out
import usage

usage.check(__doc__)
import guard_write

package, = guard_write.check(root / "local/notices-sv")
(package / "Sources").mkdir(parents=True, exist_ok=True)
(package / "Package.swift").write_text(f"""// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "Notices", platforms: [.macOS(.v14)],
    dependencies: [.package(name: "GogglesCore", path: "{root}")],
    targets: [.executableTarget(name: "Notices", dependencies: [.product(name: "GogglesCore", package: "GogglesCore")], path: "Sources")])
""")
(package / "Sources/main.swift").write_text((root / "tools/notices_sv.swift").read_text())
subprocess.run(["swift", "build", "--package-path", str(package)], check=True, capture_output=True)
subprocess.run(["xcrun", "xcstringstool", "compile", str(root / "App/Localizable.xcstrings"), "--output-directory", str(package / ".build/debug")], check=True)
sys.exit(subprocess.run([str(package / ".build/debug/Notices"), "-AppleLanguages", "(sv)"], timeout=60, check=False).returncode)
