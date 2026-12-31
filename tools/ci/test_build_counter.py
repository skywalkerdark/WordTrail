"""Exercise the actual reservation script against disposable local Git remotes."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parents[2] / ".github/scripts/reserve-android-build-number.sh"
BASH = (str(Path(os.environ.get("ProgramFiles", "C:/Program Files")) / "Git/bin/bash.exe")
        if os.name == "nt" else shutil.which("bash"))


@unittest.skipUnless(BASH and Path(BASH).is_file() and shutil.which("git"), "Git and Bash required")
class BuildCounter(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="wordtrail counter ")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.origin = self.root / "origin.git"
        self.seed = self.root / "seed"
        self.runner = self.root / "runner"
        self.git(self.root, "init", "--bare", "--initial-branch=main", str(self.origin))
        self.git(self.root, "init", "--initial-branch=main", str(self.seed))
        self.git(self.seed, "config", "user.name", "CI test")
        self.git(self.seed, "config", "user.email", "ci-test@example.invalid")
        (self.seed / "release-build-number.txt").write_text("15\n")
        (self.seed / "export_presets.cfg").write_text("version/code=15\n")
        self.git(self.seed, "add", ".")
        self.git(self.seed, "commit", "-m", "Test source")
        self.source = self.git(self.seed, "rev-parse", "HEAD").stdout.strip()
        self.git(self.seed, "remote", "add", "origin", str(self.origin))
        self.git(self.seed, "push", "origin", "main")
        self.git(self.root, "clone", str(self.origin), str(self.runner))

    def git(self, cwd, *args):
        return subprocess.run(["git", "-c", "safe.directory=*", *args], cwd=cwd,
                              capture_output=True, text=True, check=True)

    def reserve(self, success=True):
        output = self.root / "github-output"
        output.write_text("")
        env = dict(os.environ, GITHUB_SHA=self.source, GITHUB_OUTPUT=str(output),
                   GITHUB_RUN_ID="123", GITHUB_RUN_ATTEMPT="1",
                   GIT_CONFIG_COUNT="1", GIT_CONFIG_KEY_0="safe.directory", GIT_CONFIG_VALUE_0="*")
        result = subprocess.run([BASH, str(SCRIPT)], cwd=self.runner, env=env,
                                capture_output=True, text=True, timeout=30)
        if success:
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertEqual(self.git(self.runner, "rev-parse", "HEAD").stdout.strip(), self.source)
        else:
            self.assertNotEqual(result.returncode, 0)
            self.assertEqual(output.read_text(), "")
        return output.read_text()

    def remote_counter(self):
        return self.git(self.origin, "show", "main:release-build-number.txt").stdout.strip()

    def update_main(self, counter, source_code):
        (self.seed / "release-build-number.txt").write_text(str(counter) + "\n")
        (self.seed / "export_presets.cfg").write_text("version/code={}\n".format(source_code))
        self.git(self.seed, "add", ".")
        self.git(self.seed, "commit", "-m", "Advance main")
        self.git(self.seed, "push", "origin", "main")

    def test_repeated_builds_are_unique_and_restore_source(self):
        self.assertEqual(self.reserve(), "build_number=16\n")
        self.assertEqual(self.remote_counter(), "16")
        self.assertEqual(self.reserve(), "build_number=17\n")
        self.assertEqual(self.remote_counter(), "17")
        changed = self.git(self.origin, "diff-tree", "--no-commit-id", "--name-only", "-r", "main")
        self.assertEqual(changed.stdout.strip(), "release-build-number.txt")
        self.assertIn("[skip ci]", self.git(self.origin, "log", "-1", "--format=%s").stdout)

    def test_main_version_code_is_a_floor(self):
        self.update_main(15, 30)
        self.assertEqual(self.reserve(), "build_number=31\n")
        # The reservation preserves new source changes, while building the requested old SHA.
        self.assertEqual(self.git(self.origin, "show", "main:export_presets.cfg").stdout,
                         "version/code=30\n")

    def test_multiple_presets_use_the_highest_code(self):
        (self.seed / "export_presets.cfg").write_text(
            '[preset.0.options]\nversion/code=30\n[preset.1.options]\nversion/code=44\n')
        self.git(self.seed, "add", ".")
        self.git(self.seed, "commit", "-m", "Add separate test preset")
        self.git(self.seed, "push", "origin", "main")
        self.git(self.runner, "fetch", "origin", "main")
        self.source = self.git(self.seed, "rev-parse", "HEAD").stdout.strip()
        self.assertEqual(self.reserve(), "build_number=45\n")
        self.assertEqual(self.remote_counter(), "45")

    def test_invalid_counter_does_not_publish_or_return_a_number(self):
        self.update_main("broken", 15)
        before = self.git(self.origin, "rev-parse", "main").stdout
        self.reserve(success=False)
        self.assertEqual(self.git(self.origin, "rev-parse", "main").stdout, before)

    def test_overflow_does_not_publish_or_return_a_number(self):
        self.update_main(2100000000, 15)
        self.reserve(success=False)
        self.assertEqual(self.remote_counter(), "2100000000")


if __name__ == "__main__":
    unittest.main()
