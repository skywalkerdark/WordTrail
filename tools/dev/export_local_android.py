"""Build the full game against a loopback API as a separate Android application.

Production files are restored byte-for-byte even if Godot export fails.
No signing secrets, APKs or device saves are committed.
"""

import argparse
import json
import os
from pathlib import Path
import re
import shutil
import sys
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.ci.godot_ci import run_godot


def replace_once(source, pattern, replacement):
    result, count = re.subn(pattern, lambda _match: replacement, source, count=1)
    if count != 1:
        raise ValueError("Expected exactly one matching export setting: " + pattern.decode())
    return result


def find_godot():
    configured = os.environ.get("GODOT_EXECUTABLE")
    if configured:
        return configured
    for name in ("godot", "godot4"):
        installed = shutil.which(name)
        if installed:
            return installed
    for directory in sorted(ROOT.parents[1].glob("Godot*")):
        found = sorted(directory.glob("*console.exe"))
        if found:
            return str(found[0])
    raise RuntimeError("Godot not found. Set GODOT_EXECUTABLE to the console executable.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--api", default="http://127.0.0.1:18080")
    args = parser.parse_args()
    origin = args.api.rstrip("/")
    url = urlsplit(origin)
    if (url.scheme != "http" or url.hostname not in ("127.0.0.1", "localhost")
            or url.port is None or url.username or url.password or url.path
            or url.query or url.fragment):
        parser.error("Use a loopback HTTP origin with an explicit port, e.g. http://127.0.0.1:18080")
    os.environ["GODOT_EXECUTABLE"] = find_godot()
    os.chdir(ROOT)
    source = ROOT / "scripts/content/course_content.gd"
    preset = ROOT / "export_presets.cfg"
    original_source, original_preset = source.read_bytes(), preset.read_bytes()
    local_source = replace_once(original_source, rb'(?m)^var base_url := "[^"\r\n]+"',
                                ("var base_url := " + json.dumps(origin)).encode())
    local_preset = replace_once(original_preset, rb'(?m)^package/unique_name="[^"\r\n]+"',
                                b'package/unique_name="com.pussycode.wordtrail.local"')
    local_preset = replace_once(local_preset, rb'(?m)^package/name="[^"\r\n]+"',
                                b'package/name="WordTrail Local"')
    output = ROOT / "builds/android/WordTrail-Local.apk"
    output.parent.mkdir(parents=True, exist_ok=True)
    try:
        source.write_bytes(local_source)
        preset.write_bytes(local_preset)
        # The regular bootstrap scene, gameplay and save logic are kept intact.
        # PlayerAccount inherits the origin from CourseContent during _ready().
        run_godot(["--editor", "--import"], "local-android-import", 300)
        run_godot(["--export-debug", "WordTrail", str(output)], "local-android-export", 300)
    finally:
        source.write_bytes(original_source)
        preset.write_bytes(original_preset)
    print("APK:", output)
    print("Package: com.pussycode.wordtrail.local")
    print("Courses and accounts API:", origin)
    print("USB: adb reverse tcp:" + str(url.port) + " tcp:" + str(url.port))


if __name__ == "__main__":
    main()
