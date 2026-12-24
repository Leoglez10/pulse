import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

SCRIPT = Path(__file__).with_name("compiler.py")


class CompilerPilot(unittest.TestCase):
    def run_cli(self, *args, env=None):
        return subprocess.run([sys.executable, str(SCRIPT), *args],
                              capture_output=True, text=True, env=env, timeout=90)

    def test_measures_and_verifies_changed_output(self):
        result = self.run_cli("--functions", "3", "--blocks", "2")
        self.assertEqual(result.returncode, 0, result.stderr)
        report = json.loads(result.stdout)
        rows = report["samples"]
        self.assertEqual([r["case"] for r in rows],
                         ["fresh", "unchanged", "leaf", "shared",
                          "unchanged", "shared", "leaf"])
        self.assertEqual([r["value"] for r in rows], [3, 3, 4, 7, 7, 10, 11])
        for row in rows:
            self.assertGreater(row["build_ns"], 0)
            self.assertEqual(row["functions"], 3)
            self.assertTrue(row["verified"])
        self.assertIn("blood", report["compiler"].lower())

    def test_missing_compiler_never_reports_success(self):
        with tempfile.TemporaryDirectory() as directory:
            self.assertIsNone(shutil.which("blood", path=directory))
            result = self.run_cli(env={"PATH": directory})
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("error", json.loads(result.stdout))
            self.assertEqual(list(Path(directory).iterdir()), [])

    def test_rejects_empty_size(self):
        result = self.run_cli("--functions", "0")
        self.assertEqual(result.returncode, 2)
        self.assertIn("positive", result.stderr)
