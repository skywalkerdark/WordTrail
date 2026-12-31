"""Checks for release metadata, failed Godot exports and signing constraints."""
import contextlib
import io
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest import mock

import godot_ci as ci


class ReleaseChecks(unittest.TestCase):
    def test_real_project_versions(self):
        self.assertRegex(ci.metadata()["app_version"], r"^[0-9]+\.[0-9]+\.[0-9]+$")

    def test_release_number_preserves_separate_test_preset(self):
        original = ('[preset.0.options]\nversion/code=117\nversion/name="3.0.0"\n'
                    '[preset.1]\nname="WordTrail Next"\n[preset.1.options]\nversion/code=117\n')
        updated = ci.replace_build_number(original, 118)
        self.assertEqual(updated, original.replace('version/code=117', 'version/code=118', 1))

    def test_version_mismatch_is_rejected(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            (root / "project.godot").write_text('[application]\nconfig/version="2.0.0"\n')
            (root / "export_presets.cfg").write_text(
                '[preset.0]\nname="WordTrail"\n[preset.0.options]\n'
                'version/name="1.9.0"\nversion/code=15\n')
            with self.assertRaisesRegex(ValueError, "do not match"):
                ci.metadata(root)

    def test_android_code_bounds(self):
        for value in (None, "", "-1", "0", "1.1", "2100000001", "999999999999999"):
            with self.subTest(value=value), self.assertRaises(ValueError):
                ci.version_code(value)
        self.assertEqual(ci.version_code("2100000000"), ci.MAX_VERSION_CODE)

    def test_patch_changes_only_version_code(self):
        original = '[preset.0.options]\nversion/code=15\nversion/name="2.0.0"\n'
        updated = ci.replace_build_number(original, 16)
        self.assertEqual(updated, original.replace("version/code=15", "version/code=16"))
        with self.assertRaises(ValueError):
            ci.replace_build_number("version/code=15\nversion/code=16\n", 17)

    def test_patch_preserves_crlf_and_blank_lines(self):
        original = "version/code=15\r\n\r\nversion/name=\"2.0.0\"\r\n"
        self.assertEqual(ci.replace_build_number(original, 16),
                         original.replace("version/code=15", "version/code=16"))

    def test_signing_secrets_and_password_equality(self):
        with self.assertRaisesRegex(ValueError, "Missing"):
            ci.check_signing({})
        env = dict(ANDROID_KEYSTORE_BASE64="not-a-real-key", ANDROID_KEY_ALIAS="test",
                   ANDROID_KEYSTORE_PASSWORD="test-only", ANDROID_KEY_PASSWORD="different")
        with self.assertRaisesRegex(ValueError, "matching"):
            ci.check_signing(env)
        env["ANDROID_KEY_PASSWORD"] = env["ANDROID_KEYSTORE_PASSWORD"]
        ci.check_signing(env)

    def test_zero_exit_code_with_script_error_fails(self):
        for output in ("SCRIPT ERROR: Parse Error\n",
                       "\x1b[31mERROR: Missing resource\x1b[0m\n"):
            with self.subTest(output=output), tempfile.TemporaryDirectory() as temp:
                with mock.patch("godot_ci.subprocess.run", return_value=subprocess.CompletedProcess(
                        [], 0, stdout=output)):
                    with contextlib.redirect_stdout(io.StringIO()), self.assertRaises(RuntimeError):
                        ci.run_godot([], "fake-engine", 1, Path(temp))

    def test_export_failure_restores_original_preset(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            preset = root / "export_presets.cfg"
            original = b'version/code=15\r\nversion/name="2.0.0"\r\n'
            preset.write_bytes(original)
            key = root / "test.jks"
            key.write_bytes(b"not-a-real-key")
            env = {"GODOT_ANDROID_KEYSTORE_RELEASE_PATH": str(key),
                   "GODOT_ANDROID_KEYSTORE_RELEASE_USER": "test",
                   "GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD": "test-only"}
            with mock.patch.object(ci, "ROOT", root), mock.patch.object(
                    ci, "metadata", return_value={"source_build_number": 15}), mock.patch.dict(
                    os.environ, env), mock.patch.object(ci, "run_godot", side_effect=RuntimeError("failure")):
                with self.assertRaises(RuntimeError):
                    ci.export_apk(16)
            self.assertEqual(preset.read_bytes(), original)

    def test_apk_badging(self):
        correct = ("package: name='com.pussycode.wordtrail' versionCode='16' versionName='2.0.0'\n"
                   "native-code: 'arm64-v8a'\n")
        ci.verify_badging(correct, 16, "2.0.0")
        for incorrect in (correct.replace("versionCode='16'", "versionCode='15'"),
                          correct.replace("2.0.0", "1.0.0"),
                          correct.replace("com.pussycode.wordtrail", "wrong.package"),
                          correct.replace("arm64-v8a", "x86_64")):
            with self.subTest(incorrect=incorrect), self.assertRaises(ValueError):
                ci.verify_badging(incorrect, 16, "2.0.0")


if __name__ == "__main__":
    unittest.main()
