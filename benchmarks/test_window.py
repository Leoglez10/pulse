import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

import window

SCRIPT = Path(window.__file__)


class WindowInstrument(unittest.TestCase):
    def test_small_run_keeps_the_page_and_orders_every_step(self):
        """Opens a real window for about half a minute. Needs screen recording permission."""
        result = subprocess.run([sys.executable, str(SCRIPT), "--sessions", "1", "--warmups", "1",
                                 "--edits", "2", "--rounds", "1"], capture_output=True, text=True, timeout=600)
        report = json.loads(result.stdout)
        self.assertEqual(result.returncode, 0, (report.get("error"), result.stderr))
        self.assertEqual([row["case"] for row in report["failures"]],
                         [*window.FAULTS, "killed worker", "rapid edits", *["unchanged save"] * 10])
        session, = report["sessions"]
        self.assertGreater(session["cold_ns"], 0)
        self.assertEqual([row["warmup"] for row in session["edits"]], [True, False, False])
        for row in session["edits"]:
            times = list(row["ns"].values())
            self.assertEqual(times, sorted(times))
            self.assertGreater(times[0], 0)
            self.assertGreater(row["relaunch_ns"], 0)

    def test_any_lost_state_is_named(self):
        before = dict(window.SETUP, nonce="a", window=1)
        self.assertIsNone(window.lost(before, dict(before)))
        for name, value in dict(nonce="b", count="Count: 0", draft="", scroll=0, window=2).items():
            self.assertEqual(window.lost(before, {**before, name: value}), f"changed: {name} {before[name]!r} to {value!r}")

    def test_a_missing_tool_never_reports_success(self):
        with tempfile.TemporaryDirectory() as directory:
            result = subprocess.run([sys.executable, str(SCRIPT)], capture_output=True, text=True,
                                    env={"PATH": directory}, timeout=60)
        self.assertEqual(result.returncode, 1)
        self.assertIn("error", json.loads(result.stdout))


if __name__ == "__main__":
    unittest.main()
