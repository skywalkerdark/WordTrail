"""Export isolated diagnostic APK; always restore normal startup and package ID."""
import os
import re
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.ci.godot_ci import run_godot

os.chdir(ROOT)
project = ROOT / "project.godot"
preset = ROOT / "export_presets.cfg"
original_project, original_preset = project.read_bytes(), preset.read_bytes()
label = sys.argv[1] if len(sys.argv) > 1 else "current"
if not label.replace("-", "").isalnum():
    raise ValueError("Use an alphanumeric output label")
kind = sys.argv[2] if len(sys.argv) > 2 else "woodland"
if kind not in ("woodland", "shop", "tropical", "night", "meadow", "loading", "course", "account"):
    raise ValueError("Choose woodland, shop, tropical, night, meadow, loading, course or account benchmark")
scene = ("run/main_scene=\"res://tools/performance/" + kind + "_benchmark.tscn\"").encode()
try:
    project.write_bytes(re.sub(rb'run/main_scene="[^"]+"', scene, original_project))
    preset.write_bytes(original_preset.replace(b'com.pussycode.wordtrail"', b'com.pussycode.wordtrail.benchmark"').replace(b'package/name="WordTrail"', b'package/name="WordTrail Benchmark"').replace(b'tools/*,', b''))
    if kind == "course":
        preset.write_bytes(preset.read_bytes().replace(b"permissions/internet=false", b"permissions/internet=true"))
    run_godot(["--editor", "--import"], "benchmark-import", 180)
    run_godot(["--export-debug", "WordTrail", ".godot/verification/" + kind + "-" + label + ".apk"], "benchmark-export-" + label, 240)
finally:
    project.write_bytes(original_project)
    preset.write_bytes(original_preset)
