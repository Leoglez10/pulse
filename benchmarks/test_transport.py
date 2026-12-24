import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

import transport

SCRIPT = Path(transport.__file__)
STUB = """
import json, sys
def put(body):
    raw = json.dumps(body).encode()
    sys.stdout.buffer.write(len(raw).to_bytes(4, "big") + raw)
    sys.stdout.buffer.flush()
put({"v": 1, "ready": True, "commands": ["greet"]})
while head := sys.stdin.buffer.read(4):
    body = json.loads(sys.stdin.buffer.read(int.from_bytes(head, "big")))
    reply = {"v": 1, "id": body["id"], "ok": True, "value": "Hello, " + body["args"]["name"]}
    for _ in range(COPIES):
        put(reply)
"""


class TransportInstrument(unittest.TestCase):
    def stub(self, copies):
        return [sys.executable, "-c", STUB.replace("COPIES", str(copies))]

    def host(self):
        host = transport.Host()
        self.addCleanup(host.close)
        return host

    def test_small_run_passes_every_part(self):
        result = subprocess.run([sys.executable, str(SCRIPT), "--sessions", "1", "--warmups", "5",
                                 "--samples", "20", "--swaps", "2", "--faults", "1"],
                                capture_output=True, text=True, timeout=300)
        report = json.loads(result.stdout)
        self.assertEqual(result.returncode, 0, report.get("error"))
        self.assertTrue(all(row["passed"] for row in report["conformance"]))
        self.assertEqual({(row["subject"], row["payload"]) for row in report["latency"]},
                         {(s, p) for s in ("worker", "control") for p in (32, 1024, 8192)})
        self.assertTrue(all(len(row["ns"]) == 20 and min(row["ns"]) > 0 for row in report["latency"]))
        swap = report["replacement"]
        self.assertEqual([row["promoted"] for row in swap["swaps"]], [True, True])
        self.assertEqual([(row["kind"], row["promoted"]) for row in swap["faults"]],
                         [("exits", False), ("silent", False), ("contract", False)])
        self.assertEqual(swap["sent"], swap["replied"] + swap["rejected"])
        self.assertEqual(swap["rejected"], swap["crashes"][0]["rejected"])
        self.assertEqual(swap["rejected"], transport.PENDING)

    def test_conformance_catches_a_process_that_is_not_a_worker(self):
        rows = transport.conformance(["/bin/cat"])
        self.assertFalse(any(row["passed"] for row in rows))

    def test_payloads_have_the_stated_size(self):
        for size in transport.PAYLOADS:
            self.assertEqual(len(transport.payload(size).encode()), size)

    def test_host_rejects_a_repeated_reply(self):
        host = self.host()
        self.assertTrue(host.replace(self.stub(1), "Hello")["promoted"])
        host.settle(20)
        with self.assertRaisesRegex(ValueError, "repeated reply"):
            host.replace(self.stub(2), "Hello")
            host.settle(20)

    def test_host_rejects_a_reply_from_the_wrong_revision(self):
        host = self.host()
        with self.assertRaisesRegex(ValueError, "wrong reply"):
            host.replace(self.stub(1), "Howdy")

    def test_host_keeps_serving_when_a_candidate_dies_after_ready(self):
        host = self.host()
        host.replace(self.stub(1), "Hello")
        keep = host.active
        deaf = "import os; os.close(0)\n" + STUB.split("while")[0] + "import time; time.sleep(60)"
        self.assertFalse(host.replace([sys.executable, "-c", deaf], "Hello")["promoted"])
        self.assertIs(host.active, keep)
        host.settle(20)

    def test_gap_ends_with_a_reply_after_the_old_worker_left(self):
        host = self.host()
        host.replace(self.stub(1), "Hello")
        host.settle(20)
        discard, seen = host.discard, []

        def record(worker, status=None):
            discard(worker, status)
            seen.append(host.replied)
        host.discard = record
        host.replace(self.stub(1), "Hello")
        self.assertGreater(host.replied, seen[0])

    def test_unusable_json_is_a_value_error(self):
        with self.assertRaises(ValueError):
            transport.unframe(transport.frame("[" * 8000))
        host = self.host()
        listed = STUB.replace("put(reply)", "put([reply])").replace("COPIES", "1")
        with self.assertRaisesRegex(ValueError, "not an object"):
            host.replace([sys.executable, "-c", listed], "Hello")

    def test_missing_compiler_never_reports_success(self):
        with tempfile.TemporaryDirectory() as directory:
            result = subprocess.run([sys.executable, str(SCRIPT)], capture_output=True, text=True,
                                    env={"PATH": directory}, timeout=60)
            self.assertEqual(result.returncode, 1)
            self.assertIn("error", json.loads(result.stdout))


if __name__ == "__main__":
    unittest.main()
