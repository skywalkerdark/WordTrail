#!/usr/bin/env python3
"""Godot CI checks and Android export. Uses only Python's standard library."""

import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
MAX_VERSION_CODE = 2_100_000_000


def setting(path, section, key):
    active = None
    found = []
    for line in path.read_text(encoding="utf-8-sig").splitlines():
        line = line.strip()
        if line.startswith("[") and line.endswith("]"):
            active = line[1:-1]
        elif active == section and line.startswith(key + "="):
            found.append(line[len(key) + 1:].strip())
    if len(found) != 1:
        raise ValueError("Expected exactly one {} / {} in {}".format(section, key, path.name))
    return found[0]


def version_code(value):
    if not re.fullmatch(r"[0-9]{1,10}", str(value)):
        raise ValueError("Android versionCode must be an integer")
    number = int(value)
    if not 1 <= number <= MAX_VERSION_CODE:
        raise ValueError("Android versionCode is outside Android's supported range")
    return number


def metadata(root=ROOT):
    app_version = json.loads(setting(root / "project.godot", "application", "config/version"))
    android_version = json.loads(setting(root / "export_presets.cfg", "preset.0.options", "version/name"))
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", app_version):
        raise ValueError("Application version must use MAJOR.MINOR.PATCH")
    if android_version != app_version:
        raise ValueError("Godot and Android version names do not match")
    if setting(root / "export_presets.cfg", "preset.0", "name") != '"WordTrail"':
        raise ValueError("The Android export preset must be named WordTrail")
    code = version_code(setting(root / "export_presets.cfg", "preset.0.options", "version/code"))
    return {"app_version": app_version, "source_build_number": code}


def check_signing(env):
    keys = ("ANDROID_KEYSTORE_BASE64", "ANDROID_KEYSTORE_PASSWORD",
            "ANDROID_KEY_ALIAS", "ANDROID_KEY_PASSWORD")
    missing = [key for key in keys if not env.get(key)]
    if missing:
        raise ValueError("Missing repository secrets: " + ", ".join(missing))
    # Godot's built-in Android exporter uses the same password for store and key.
    if env["ANDROID_KEYSTORE_PASSWORD"] != env["ANDROID_KEY_PASSWORD"]:
        raise ValueError("Godot requires matching keystore and key passwords")


def configure():
    sdk = Path(os.environ["ANDROID_HOME"]).resolve()
    java = Path(os.environ["JAVA_HOME"]).resolve()
    if not sdk.is_dir() or not java.is_dir():
        raise ValueError("Android SDK or Java directory is missing")
    config = Path(os.environ.get("XDG_CONFIG_HOME", str(Path.home() / ".config"))) / "godot"
    config.mkdir(parents=True, exist_ok=True)
    engine = os.environ["GODOT_VERSION"].split(".")
    target = config / ("editor_settings-{}.{}.tres".format(*engine[:2]))
    content = '[gd_resource type="EditorSettings" format=3]\n\n[resource]\n'
    content += "export/android/android_sdk_path = " + json.dumps(sdk.as_posix()) + "\n"
    content += "export/android/java_sdk_path = " + json.dumps(java.as_posix()) + "\n"
    target.write_bytes(content.encode("utf-8"))


def run_godot(arguments, log_name, timeout, root=ROOT):
    os.environ.setdefault("WORDTRAIL_TEST_PYTHON", sys.executable)
    godot = os.environ.get("GODOT_EXECUTABLE", "godot")
    command = [godot, "--headless", "--audio-driver", "Dummy", "--path", str(root)] + arguments
    result = subprocess.run(command, cwd=root, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                            encoding="utf-8", errors="replace", timeout=timeout)
    output = result.stdout
    log = root / ".godot" / "verification" / "ci" / (log_name + ".log")
    log.parent.mkdir(parents=True, exist_ok=True)
    log.write_bytes(output.encode("utf-8"))
    # Headless Godot may still emit ANSI color codes around errors.
    plain_output = re.sub(r"\x1b\[[0-?]*[ -/]*[@-~]", "", output)
    # Godot can report parse/resource errors while still returning exit code zero.
    if result.returncode or re.search(r"^(?:SCRIPT ERROR:|ERROR:)", plain_output, re.MULTILINE):
        print("\n".join(output.splitlines()[-40:]), flush=True)
        raise RuntimeError("{} failed (exit {}); see {}".format(log_name, result.returncode, log))
    summaries = [line for line in output.splitlines() if re.search(r"TESTS?:|checks", line)]
    print("PASS {}{}".format(log_name, ": " + summaries[-1] if summaries else ""), flush=True)


def test_game():
    run_godot(["--editor", "--import"], "import", 300)
    tests = sorted((ROOT / "tests").glob("*_test.gd"))
    if not tests:
        raise ValueError("No Godot tests found")
    failures = []
    for test in tests:
        try:
            run_godot(([] if test.stem == "server_courses_test" else ["--fixed-fps", "60"]) + ["--script", "res://tests/" + test.name],
                      test.stem, 120)
        except (RuntimeError, subprocess.TimeoutExpired) as error:
            print(str(error), flush=True)
            failures.append(test.name)
    print("{} / {} Godot test scripts passed.".format(len(tests) - len(failures), len(tests)))
    if failures:
        raise RuntimeError("Failed test scripts: " + ", ".join(failures))


def replace_build_number(text, number):
    number = version_code(number)
    # Release CI changes only the production preset; test apps keep their source code.
    section = re.search(r"(?ms)^\[preset\.0\.options\]\r?\n(.*?)(?=^\[|\Z)", text)
    target = section.group(1) if section else text
    result, count = re.subn(r"(?m)^version/code=[0-9]+[ \t]*(?=\r?$)",
                            "version/code=" + str(number), target)
    if count != 1:
        raise ValueError("Expected exactly one production Android version/code")
    return text[:section.start(1)] + result + text[section.end(1):] if section else result


def export_apk(number):
    info = metadata()
    number = version_code(number)
    if number <= info["source_build_number"]:
        raise ValueError("CI build number must exceed the source versionCode")
    for key in ("PATH", "USER", "PASSWORD"):
        if not os.environ.get("GODOT_ANDROID_KEYSTORE_RELEASE_" + key):
            raise ValueError("Release signing configuration is incomplete")
    key_path = Path(os.environ["GODOT_ANDROID_KEYSTORE_RELEASE_PATH"])
    if not key_path.is_file() or key_path.stat().st_size == 0:
        raise ValueError("Release keystore is missing or empty")
    preset = ROOT / "export_presets.cfg"
    original = preset.read_bytes()
    apk = ROOT / "builds" / "android" / "WordTrail-Beta.apk"
    apk.parent.mkdir(parents=True, exist_ok=True)
    # Do not allow an old file to masquerade as a successful export.
    if apk.exists():
        apk.unlink()
    try:
        preset.write_bytes(replace_build_number(original.decode("utf-8"), number).encode("utf-8"))
        run_godot(["--export-release", "WordTrail", str(apk)], "export", 600)
        if not apk.is_file() or apk.stat().st_size == 0:
            raise RuntimeError("Godot did not produce an APK")
    finally:
        preset.write_bytes(original)


def verify_badging(text, number, app_version):
    package = re.search(r"^package: name='([^']+)' versionCode='([^']+)' versionName='([^']+)'",
                        text, re.MULTILINE)
    expected = ("com.pussycode.wordtrail", str(version_code(number)), app_version)
    if not package or package.groups() != expected:
        raise ValueError("Exported APK package/version does not match the requested build")
    native = re.search(r"^native-code:(.*)$", text, re.MULTILINE)
    if not native or native.group(1).strip() != "'arm64-v8a'":
        raise ValueError("Exported APK must contain the ARM64 architecture")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=("metadata", "check-signing", "configure", "test",
                                            "export", "verify-apk"))
    parser.add_argument("--build-number")
    parser.add_argument("--badging", type=Path)
    args = parser.parse_args()
    if args.command == "metadata":
        info = metadata()
        for key, value in info.items():
            print("{}={}".format(key, value))
        if os.environ.get("GITHUB_OUTPUT"):
            with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as output:
                for key, value in info.items():
                    output.write("{}={}\n".format(key, value))
    elif args.command == "check-signing":
        check_signing(os.environ)
    elif args.command == "configure":
        configure()
    elif args.command == "test":
        test_game()
    elif args.command == "export":
        export_apk(args.build_number)
    elif args.command == "verify-apk":
        if not args.badging:
            parser.error("--badging is required")
        verify_badging(args.badging.read_text(encoding="utf-8-sig"),
                       args.build_number, metadata()["app_version"])


if __name__ == "__main__":
    try:
        main()
    except (ValueError, RuntimeError, OSError, subprocess.TimeoutExpired) as error:
        print("CI failed: " + str(error), file=sys.stderr)
        sys.exit(1)
