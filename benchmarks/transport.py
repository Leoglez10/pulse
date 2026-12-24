"""Pulse Bench 0.2: check, time and replace the framed Blood worker over pipes."""
import argparse
from datetime import datetime, timezone
import gc
import hashlib
import json
import os
from pathlib import Path
import platform
import random
import selectors
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time

WORKER = Path(__file__).resolve().parent.parent / "worker"
PAYLOADS = [32, 1024, 8192]
PENDING = 16
DEADLINE = 2.0
FAULTS = ["exits", "silent", "contract"]


def positive(value):
    number = int(value)
    if number <= 0:
        raise argparse.ArgumentTypeError("expected a positive integer")
    return number


def frame(body):
    raw = body if isinstance(body, bytes) else body.encode()
    return len(raw).to_bytes(4, "big") + raw


def request(id, command, args):
    return frame(json.dumps({"v": 1, "id": id, "command": command, "args": args},
                            ensure_ascii=False, separators=(",", ":")))


def unframe(data):
    """Split bytes into JSON bodies and the unfinished tail."""
    bodies = []
    while len(data) >= 4:
        end = 4 + int.from_bytes(data[:4], "big")
        if end > 4 + 16384:
            raise ValueError("the worker wrote an oversized frame")
        if len(data) < end:
            break
        try:
            bodies.append(json.loads(data[4:end]))
        except RecursionError:
            raise ValueError("a frame is nested too deeply") from None
        data = data[end:]
    return bodies, data


def spawn(command, stderr=subprocess.DEVNULL):
    return subprocess.Popen(command, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                            stderr=stderr, bufsize=0)


# Part A

def ok(id, value):
    return {"v": 1, "id": id, "ok": True, "value": value}


def refused(id, code):
    return {"v": 1, "id": id, "ok": False, "error": code}


def cases():
    """Yield name, chunks written separately, expected replies and exit status."""
    leo, hello = request("1", "greet", {"name": "Leo"}), ok("1", "Hello, Leo")
    ada, hello_ada = request("2", "greet", {"name": "Ada"}), ok("2", "Hello, Ada")
    args = '{"name":"Leo"}'

    def raw(args):
        return frame('{"v":1,"id":"1","command":"greet","args":' + args + "}")

    yield "empty input", [], [], 0
    yield "one request", [leo], [hello], 0
    yield "one byte per write", [bytes([b]) for b in leo], [hello], 0
    yield "split inside the length", [leo[:2], leo[2:]], [hello], 0
    yield "split after the length", [leo[:4], leo[4:]], [hello], 0
    yield "merged requests", [leo + ada], [hello, hello_ada], 0
    yield "merged with a partial tail", [leo + ada[:9], ada[9:]], [hello, hello_ada], 0
    yield "unicode", [request("1", "greet", {"name": "Zoë 👋"})], [ok("1", "Hello, Zoë 👋")], 0
    yield "longest name", [request("1", "greet", {"name": "é" * 64})], [ok("1", "Hello, " + "é" * 64)], 0
    for name, bad in {
        "extra key": '{"name":"Leo","admin":true}',
        "duplicate key": '{"name":"Leo","name":"Ada"}',
        "escaped duplicate key": '{"name":"Leo","n\\u0061me":"Ada"}',
        "missing key": "{}",
        "wrong type": '{"name":12}',
        "nested value": '{"name":{"a":{"b":{"c":1}}}}',
        "empty name": '{"name":""}',
        "name over 128 bytes": '{"name":"' + "é" * 64 + 'a"}',
        "unpaired surrogate": '{"name":"\\ud800"}',
    }.items():
        yield name, [raw(bad), ada], [refused("1", "INVALID_ARGUMENT"), hello_ada], 0
    for name in ("shell", "echo"):
        yield "unregistered " + name, [request("1", name, {"payload": "x"}), ada], \
            [refused("1", "UNKNOWN_COMMAND"), hello_ada], 0
    for name, bad in {
        "malformed json": frame("{"),
        "not an object": frame("[]"),
        "empty body": frame(""),
        "invalid utf-8": frame(b'{"v":1,"id":"\xc3\x28"}'),
        "wrong version": frame('{"v":2,"id":"1","command":"greet","args":' + args + "}"),
        "extra envelope key": frame('{"v":1,"id":"1","command":"greet","args":' + args + ',"origin":"x"}'),
        "duplicate id": frame('{"v":1,"id":"1","id":"2","command":"greet","args":' + args + "}"),
        "trailing data": frame('{"v":1,"id":"1","command":"greet","args":' + args + "}{}"),
        "oversized length": (16385).to_bytes(4, "big"),
        "largest length": b"\xff\xff\xff\xff",
        "unframed text": b"Leo\nAda\n",
        "deep nesting": raw('{"name":' + "[" * 8000),
    }.items():
        yield name, [leo + bad], [hello], 2
    yield "truncated length", [leo + ada[:3]], [hello], 2
    yield "truncated body", [leo + ada[:-1]], [hello], 2


def conformance(command):
    """Run every case in a fresh process. Each result says what differed, if anything."""
    results = []
    for name, chunks, expected, status in cases():
        proc = spawn(command, subprocess.PIPE)
        killer = threading.Timer(10, proc.kill)
        killer.start()
        try:
            for chunk in chunks:
                proc.stdin.write(chunk)
                time.sleep(0.001 if len(chunk) == 1 else 0.01)
            proc.stdin.close()
        except BrokenPipeError:
            pass  # The worker may stop reading after a violation. Its replies still count.
        out, err = proc.stdout.read(), proc.stderr.read()
        got = proc.wait()
        killer.cancel()
        proc.stdout.close()
        proc.stderr.close()
        problem = None
        try:
            bodies, tail = unframe(out)
            if tail or not bodies or bodies[0] != READY:
                problem = "standard output is not a ready frame followed by frames"
            elif bodies[1:] != expected:
                problem = "unexpected replies"
        except (ValueError, UnicodeDecodeError):
            problem = "standard output holds something other than frames"
        if got != status:
            problem = f"expected status {status}, received {got}"
        elif len(err) > 200 or b"Leo" in err or (status == 0 and err):
            problem = "unexpected diagnostics"
        results.append(dict(case=name, passed=problem is None, **({"problem": problem} if problem else {})))
    return results


READY = {"v": 1, "ready": True, "commands": ["greet"]}


# Part B

def receive(fd):
    data = os.read(fd, 65536)
    while len(data) < 4 or len(data) < 4 + int.from_bytes(data[:4], "big"):
        more = os.read(fd, 65536)
        if not more:
            raise ValueError("the worker closed its output")
        data += more
    return data


def payload(size):
    return "é123456" * (size // 8)


def latency(subject, command, size, warmups, samples):
    """Round trips in nanoseconds, one request in flight."""
    text = payload(size)
    proc = spawn(command)
    killer = threading.Timer(120, proc.kill)
    killer.start()
    times = []
    try:
        source, sink = proc.stdin.fileno(), proc.stdout.fileno()
        if subject == "worker":
            receive(sink)
        gc.disable()
        for index in range(warmups + samples):
            message = request(str(index), "echo", {"payload": text})
            expected = message if subject == "control" else ok(str(index), text)
            start = time.perf_counter_ns()
            written = os.write(source, message)
            if written != len(message):
                raise ValueError("short write")
            data = receive(sink)
            elapsed = time.perf_counter_ns() - start
            if (data if subject == "control" else unframe(data)) != \
                    (expected if subject == "control" else ([expected], b"")):
                raise ValueError(f"wrong reply to {subject} request {index}")
            if index >= warmups:
                times.append(elapsed)
        proc.stdin.close()
        if proc.wait(DEADLINE) != 0:
            raise ValueError(f"{subject} exited with {proc.returncode}")
    finally:
        gc.enable()
        killer.cancel()
        proc.kill()
        proc.wait()
        proc.stdout.close()
    return times


# Part C

class Worker:
    def __init__(self, command, greeting):
        self.proc, self.greeting = spawn(command), greeting
        self.buffer, self.ready, self.closed = b"", None, False
        self.pending = {}


class Host:
    """A small stand-in for the future native host. It never sends a request twice."""

    def __init__(self):
        self.selector = selectors.DefaultSelector()
        self.workers, self.active = [], None
        self.sent = self.replied = self.rejected = 0
        self.last = None
        self.gap = 0

    def start(self, command, greeting):
        worker = Worker(command, greeting)
        self.workers.append(worker)
        self.selector.register(worker.proc.stdout, selectors.EVENT_READ, worker)
        return worker

    def send(self, worker, probe=False):
        self.sent += 1
        id, name = str(self.sent), f"name {self.sent}"
        worker.pending[id] = (name, probe)
        worker.proc.stdin.write(request(id, "greet", {"name": name}))

    def pump(self):
        """Keep the active worker loaded, then handle whatever arrived."""
        if self.active and not self.active.closed:
            while len(self.active.pending) < PENDING:
                try:
                    self.send(self.active)
                except BrokenPipeError:
                    break  # Its output closes too, and that path rejects what is pending.
        for key, _ in self.selector.select(0.05):
            worker = key.data
            data = os.read(key.fd, 65536)
            if not data:
                worker.closed = True
                self.selector.unregister(worker.proc.stdout)
                self.rejected += len(worker.pending)  # BACKEND_RESTARTED, once each.
                worker.pending.clear()
                continue
            bodies, worker.buffer = unframe(worker.buffer + data)
            for body in bodies:
                if worker.ready is None:
                    worker.ready = body
                    continue
                if not isinstance(body, dict):
                    raise ValueError("a reply is not an object")
                if body.get("id") not in worker.pending:
                    raise ValueError(f"unsolicited or repeated reply: {body}")
                name, probe = worker.pending.pop(body["id"])
                if body != ok(body["id"], f"{worker.greeting}, {name}"):
                    raise ValueError(f"wrong reply: {body}")
                self.replied += 1
                if not probe:
                    now = time.perf_counter_ns()
                    if self.last:
                        self.gap = max(self.gap, now - self.last)
                    self.last = now

    def until(self, done, seconds=DEADLINE):
        limit = time.monotonic() + seconds
        while not done():
            if time.monotonic() > limit:
                return False
            self.pump()
        return True

    def settle(self, count=500):
        target = self.replied + count
        if not self.until(lambda: self.replied >= target, 10):
            raise ValueError("the active worker stopped answering")

    def check(self, candidate):
        """True once the candidate announced the contract and answered one request."""
        self.until(lambda: candidate.ready is not None or candidate.closed)
        if candidate.closed or candidate.ready != READY:
            return False
        candidate.ready_ns = time.perf_counter_ns()
        try:
            self.send(candidate, probe=True)
        except BrokenPipeError:
            return False
        self.until(lambda: not candidate.pending)
        return not candidate.pending and not candidate.closed

    def discard(self, worker, status=None):
        if not worker.closed:
            worker.proc.stdin.close()
            if status is None:
                worker.proc.kill()
            if not self.until(lambda: worker.closed):
                raise ValueError("a worker did not stop")
        code = worker.proc.wait(DEADLINE)
        if status is not None and code != status:
            raise ValueError(f"a worker exited with {code}")
        worker.proc.stdout.close()
        if not worker.proc.stdin.closed:
            worker.proc.stdin.close()
        self.workers.remove(worker)

    def replace(self, command, greeting):
        old, self.gap = self.active, 0
        start = time.perf_counter_ns()
        candidate = self.start(command, greeting)
        if not self.check(candidate):
            self.discard(candidate)
            decided = time.perf_counter_ns()
            return dict(promoted=False, decided_ns=decided - start, gap_ns=self.close_gap())
        self.active = candidate
        promoted = time.perf_counter_ns()
        if old:
            if not self.until(lambda: not old.pending):
                raise ValueError("the old worker did not drain")
            self.discard(old, status=0)
        retired = time.perf_counter_ns()
        return dict(promoted=True, ready_ns=candidate.ready_ns - start, promoted_ns=promoted - start,
                    retired_ns=retired - start, gap_ns=self.close_gap())

    def close_gap(self):
        """The longest pause, including one still open when the replacement ended."""
        if self.active:
            answered = self.replied
            if not self.until(lambda: self.replied > answered):
                raise ValueError("replies did not resume after a replacement")
        return self.gap

    def crash(self, command, greeting):
        """Kill the active worker with requests pending, then start another."""
        old, before = self.active, self.rejected
        # Stop it first. Otherwise it may answer everything before the signal lands.
        os.kill(old.proc.pid, signal.SIGSTOP)
        # Each pump refills the queue, then reads replies written before the stop.
        if not self.until(lambda: len(old.pending) == PENDING and not self.selector.select(0.02)):
            raise ValueError("the crash did not catch a full set of pending requests")
        start = time.perf_counter_ns()
        old.proc.kill()
        self.active = None
        self.until(lambda: old.closed)
        self.discard(old)
        result = self.replace(command, greeting)
        if not result["promoted"]:
            raise ValueError("no healthy worker after a crash")
        # Promotion waited for a reply under load, so service is back.
        return dict(rejected=self.rejected - before, recovered_ns=time.perf_counter_ns() - start)

    def finish(self):
        last, self.active = self.active, None  # Without an active worker nothing new is sent.
        if not self.until(lambda: not last.pending):
            raise ValueError("the last worker did not drain")
        self.discard(last, status=0)
        if self.sent != self.replied + self.rejected:
            raise ValueError(f"{self.sent} requests, {self.replied} replies, {self.rejected} rejections")

    def close(self):
        for worker in self.workers:
            worker.proc.kill()
            worker.proc.wait()
            worker.proc.stdout.close()
            worker.proc.stdin.close()
        self.selector.close()


def replacement(binaries, folder, swaps, faults, report):
    """Binaries maps a greeting to its worker. Every start uses a new copy, as a rebuild would."""
    copies = 0

    def fresh(path):
        nonlocal copies
        copies += 1
        return [shutil.copy(path, folder / f"candidate-{copies}")]

    host = Host()
    report.update(swaps=[], faults=[], crashes=[])
    names = list(binaries)
    try:
        if not host.replace(fresh(binaries[names[0]]), names[0])["promoted"]:
            raise ValueError("the first worker did not start")
        for index in range(swaps):
            name = names[(index + 1) % 2]
            command = fresh(binaries[name])  # Copy first: the host answers nothing meanwhile.
            host.settle()
            row = host.replace(command, name)
            report["swaps"].append(row)
            if not row["promoted"]:
                raise ValueError("a healthy candidate was not promoted")
        candidates = {"exits": lambda: ["/usr/bin/false"], "silent": lambda: ["/bin/sleep", "60"],
                      "contract": lambda: fresh(report_bench)}
        report_bench = folder / "bench"
        for index in range(faults):
            for kind in FAULTS:
                command = candidates[kind]()
                host.settle()
                keep = host.active
                row = dict(kind=kind, **host.replace(command, "Hello"))
                report["faults"].append(row)
                if row["promoted"] or host.active is not keep:
                    raise ValueError(f"a {kind} candidate was promoted")
        for index in range(faults):
            name = names[index % 2]
            command = fresh(binaries[name])
            host.settle()
            report["crashes"].append(host.crash(command, name))
        host.settle()
        host.finish()
    finally:
        report.update(sent=host.sent, replied=host.replied, rejected=host.rejected)
        host.close()


# Program

def build(folder):
    """Build the product worker, one with another greeting and the benchmark entry."""
    env = dict(os.environ, TMPDIR=str(folder) + "/", BLOOD_DAEMON="0", BLOOD_OFFLINE="1",
               CLANG_MODULE_CACHE_PATH=str(folder / "clang"))
    env.pop("BLOOD_DB", None)
    source = folder / "worker"
    shutil.copytree(WORKER, source, ignore=shutil.ignore_patterns(".blood"))

    def compile(entry, name):
        subprocess.run(["blood", "build", entry, "-o", str(folder / name)], cwd=source, env=env,
                       check=True, capture_output=True, text=True, timeout=180)
        return folder / name

    hello, bench = compile("worker.main", "hello"), compile("worker.bench.main", "bench")
    main = source / "main.blood"
    text = main.read_text()
    if text.count("Hello, $name") != 1:
        raise ValueError("expected one greeting literal in main.blood")
    main.write_text(text.replace("Hello, $name", "Howdy, $name"))
    return {"Hello": hello, "Howdy": compile("worker.main", "howdy")}, bench


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sessions", type=positive, default=5, help="fresh processes per latency cell")
    parser.add_argument("--warmups", type=positive, default=1000, help="discarded exchanges per process")
    parser.add_argument("--samples", type=positive, default=10000, help="kept exchanges per process")
    parser.add_argument("--swaps", type=positive, default=30, help="healthy replacements under load")
    parser.add_argument("--faults", type=positive, default=10, help="crashes, and bad candidates of each kind")
    parser.add_argument("--seed", type=int, default=2, help="seed for the latency cell order")
    args = parser.parse_args()
    report = dict(schema="pulse.transport/1", started=datetime.now(timezone.utc).isoformat(),
                  system=platform.system(), arch=platform.machine(), os=platform.mac_ver()[0],
                  python=platform.python_version(), cpu_count=os.cpu_count(), load=os.getloadavg(),
                  arguments=vars(args), pending=PENDING, conformance=[], latency=[], replacement={})
    try:
        version = subprocess.run(["blood", "--version"], check=True, timeout=10,
                                 capture_output=True, text=True)
        report["compiler"] = (version.stdout + version.stderr).strip()
        if shutil.which("pmset"):
            power = subprocess.run(["pmset", "-g", "batt"], capture_output=True, text=True, timeout=10)
            report["power"] = power.stdout.partition("\n")[0]
        with tempfile.TemporaryDirectory(prefix="pulse-transport-") as tmp:
            folder = Path(tmp)
            binaries, bench = build(folder)
            report["binaries"] = {path.name: dict(bytes=path.stat().st_size,
                                                  sha256=hashlib.sha256(path.read_bytes()).hexdigest())
                                  for path in [*binaries.values(), bench]}
            report["conformance"] = conformance([str(binaries["Hello"])])
            failed = [row["case"] for row in report["conformance"] if not row["passed"]]
            if failed:
                raise ValueError("conformance failed: " + ", ".join(failed))
            order = random.Random(args.seed)
            commands = {"worker": [str(bench)], "control": ["/bin/cat"]}
            for session in range(1, args.sessions + 1):
                cells = [(subject, size) for subject in commands for size in PAYLOADS]
                order.shuffle(cells)
                for subject, size in cells:
                    times = latency(subject, commands[subject], size, args.warmups, args.samples)
                    report["latency"].append(dict(session=session, subject=subject, payload=size, ns=times))
            replacement(binaries, folder, args.swaps, args.faults, report["replacement"])
    except (OSError, subprocess.SubprocessError, ValueError) as exc:
        report["error"] = str(exc)
        if isinstance(exc, subprocess.CalledProcessError):
            print(exc.stderr or exc.stdout, file=sys.stderr)
    report["finished"] = datetime.now(timezone.utc).isoformat()
    print(json.dumps(report, separators=(",", ":")))
    return int("error" in report)


if __name__ == "__main__":
    sys.exit(main())
