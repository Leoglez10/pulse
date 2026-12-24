"""Pulse Bench 0.3: edit the Blood worker behind a live window and check what the window keeps."""
import argparse
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import platform
import plistlib
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time

from transport import positive

ROOT = Path(__file__).resolve().parent.parent
GREETING = '"Hello, $name"'
KEPT = ("nonce", "count", "draft", "scroll")
SETUP = {"count": "Count: 7", "draft": "unsaved draft", "scroll": 120}
# Each fault edits one line of the worker: file, original text, faulty text, expected event.
FAULTS = {
    "syntax error": ("main.blood", "pub fn main(", "pub fn main((", "build_failed"),
    "exits at once": ("main.blood", "    run(worker.wire.Registry { echo: false })", "    3", "candidate"),
    "never ready": ("main.blood", "        worker.wire.ready(registry, mut out)\n", "", "candidate"),
    "other contract": ("wire.blood", '[\\"greet\\"', '[\\"other\\"', "candidate"),
}


class Session:
    """One host with a private copy of the worker sources. Events arrive on a thread."""

    def __init__(self, host, folder, port):
        self.sources = folder / "sources"
        self.sources.mkdir(parents=True)
        for path in (ROOT / "worker").glob("*.blood"):
            if path.is_file():
                shutil.copy(path, self.sources)
        self.original = {path.name: path.read_text() for path in self.sources.glob("*.blood")}
        if self.original["main.blood"].count(GREETING) != 1:
            raise ValueError("expected one greeting literal in main.blood")
        self.events, self.changed = [], threading.Condition()
        self.launched = time.monotonic_ns()
        self.proc = subprocess.Popen(
            [str(host), "--worker", str(self.sources), "--ui", str(ROOT / "ui"), "--port", str(port), "--study"],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, bufsize=1)
        threading.Thread(target=self.read, daemon=True).start()

    def read(self):
        for line in self.proc.stdout:
            with self.changed:
                self.events.append(json.loads(line))
                self.changed.notify_all()
        with self.changed:
            self.events.append({"event": "closed", "t": time.monotonic_ns()})
            self.changed.notify_all()

    def wait(self, since, event, seconds=15, **fields):
        """The first event after position `since` that has these fields."""
        def find():
            for item in self.events[since:]:
                if item["event"] == event and all(item.get(k) == v for k, v in fields.items()):
                    return item
                if item["event"] == "closed":
                    raise ValueError(f"the host closed before {event}")
        with self.changed:
            found = self.changed.wait_for(find, seconds)
        if not found:
            raise ValueError(f"no {event} {fields or ''} within {seconds} s")
        return found

    def command(self, word):
        self.proc.stdin.write(word + "\n")

    def save(self, name, text):
        """Replace a source file in one step, as most editors do. Returns the time just before."""
        draft = self.sources / (name + ".tmp")
        draft.write_text(text)
        before = time.monotonic_ns()
        os.replace(draft, self.sources / name)
        return before

    def save_greeting(self, word):
        return self.save("main.blood", self.original["main.blood"].replace(GREETING, f'"{word}, $name"'))

    def state(self):
        since = len(self.events)
        self.command("state")
        item = self.wait(since, "state")
        return dict(item["page"], window=item["window"])

    def workers(self):
        """Processes that the host started from its build folder."""
        table = subprocess.run(["ps", "-axo", "ppid=,command="], capture_output=True, text=True, check=True).stdout
        rows = [line.split(None, 1) for line in table.splitlines()]
        return sum(int(parent) == self.proc.pid and "/worker-" in command for parent, command in rows)

    def prepare(self):
        """Wait for the first greeting, then give the page a state worth keeping."""
        first = self.wait(0, "visible", 30, value="Hello, Leo")
        self.command("setup")
        self.wait(0, "setup")
        self.kept = self.state()
        problem = lost(dict(self.kept, **SETUP), self.kept)
        if problem:
            raise ValueError(f"setup failed: {problem}")
        return first["shown"] - self.launched

    def check(self, greeting):
        """What is wrong with the page now, or None."""
        limit = time.monotonic() + 4
        while self.workers() != 1:
            if time.monotonic() > limit:
                return f"{self.workers()} workers are alive"
            time.sleep(0.05)
        now = self.state()
        if now["greeting"] != greeting or now["problem"]:
            return f"expected {greeting}, found {now['greeting']} {now['problem']}".strip()
        return lost(self.kept, now)

    def close(self):
        try:
            self.proc.stdin.close()
            self.proc.wait(10)
        except (OSError, subprocess.TimeoutExpired):
            self.proc.kill()
            self.proc.wait()


def lost(before, after):
    """Describes each part of the page's state that changed."""
    changes = [f"{name} {before.get(name)!r} to {after.get(name)!r}"
               for name in (*KEPT, "window") if before.get(name) != after.get(name)]
    return "changed: " + ", ".join(changes) if changes else None


def edit(session, word):
    """One edit of the greeting. Every time is in nanoseconds after the save."""
    since, greeting = len(session.events), f"{word}, Leo"
    saved = session.save_greeting(word)
    visible = session.wait(since, "visible", value=greeting)
    detected = session.wait(since, "detected")
    revision = detected["revision"]
    steps = dict(detected=detected["t"])
    for name in ("build_start", "build_end", "launch", "ready"):
        steps[name] = session.wait(since, name, revision=revision)["t"]
    steps["promoted"] = session.wait(since, "candidate", revision=revision, outcome="promoted")["t"]
    steps["reply"] = session.wait(since, "reply", value=greeting)["t"]
    steps["visible"] = visible["shown"]
    again = len(session.events)
    session.command("relaunch")
    launch = session.wait(again, "launch", revision=revision)
    ready = session.wait(again, "ready", generation=launch["generation"])
    session.wait(again, "candidate", generation=launch["generation"])
    time.sleep(0.5)
    seen = session.events[since:]
    problem = session.check(greeting)
    if not problem and sum(item["event"] == "reply" for item in seen) != 1:
        problem = "the page did not get exactly one reply"
    if not problem and any(item["event"] in ("fault", "refused", "document") for item in seen):
        problem = "unexpected event"
    return dict(revision=revision, ns={name: at - saved for name, at in steps.items()},
                relaunch_ns=ready["t"] - launch["t"], problem=problem)


def ask_again(session, greeting):
    """The page calls the worker once more and must get this greeting."""
    since = len(session.events)
    session.command("greet")
    session.wait(since, "reply", value=greeting)


def failures(session, rounds):
    """Yield one result per case. The page must keep the last healthy greeting and its state."""
    session.prepare()
    word = "Hello"
    for index in range(1, rounds + 1):
        for case, (name, right, wrong, event) in FAULTS.items():
            text = (session.sources / name).read_text()
            if text.count(right) != 1:
                raise ValueError(f"cannot prepare {case}")
            since = len(session.events)
            session.save(name, text.replace(right, wrong))
            outcome = session.wait(since, event)
            problem = None if outcome.get("outcome") != "promoted" else "a faulty worker was promoted"
            ask_again(session, f"{word}, Leo")
            problem = problem or session.check(f"{word}, Leo")
            session.save(name, text)
            session.wait(since, "candidate", outcome="promoted")
            yield dict(case=case, round=index, problem=problem or session.check(f"{word}, Leo"))

        since = len(session.events)
        generation = [item for item in session.events if item.get("outcome") == "promoted"][-1]["generation"]
        os.kill(session.wait(0, "spawned", generation=generation)["pid"], signal.SIGKILL)
        session.wait(since, "candidate", outcome="promoted")
        ask_again(session, f"{word}, Leo")
        yield dict(case="killed worker", round=index, problem=session.check(f"{word}, Leo"))

        since = len(session.events)
        for step in range(1, 6):
            word = f"R{index:02}{step:02}"
            session.save_greeting(word)
            time.sleep(0.05)
        session.wait(since, "visible", value=f"{word}, Leo")
        time.sleep(1)
        order = [item["revision"] for item in session.events[since:] if item.get("outcome") == "promoted"]
        problem = session.check(f"{word}, Leo")
        yield dict(case="rapid edits", round=index,
                   problem=problem or (None if order == sorted(set(order)) else "revisions went backwards"))

    for index in range(1, 11):
        since = len(session.events)
        session.save("main.blood", (session.sources / "main.blood").read_text())
        time.sleep(0.5)
        started = any(item["event"] in ("detected", "build_start") for item in session.events[since:])
        yield dict(case="unchanged save", round=index,
                   problem="a build started" if started else session.check(f"{word}, Leo"))


def text_of(*command):
    result = subprocess.run(command, check=True, capture_output=True, text=True, timeout=30)
    return (result.stdout + result.stderr).strip()


def environment():
    webkit = Path("/System/Library/Frameworks/WebKit.framework/Resources/Info.plist")
    lock = json.loads((ROOT / "ui/package.json").read_text())
    found = dict(system=platform.system(), arch=platform.machine(), os=platform.mac_ver()[0],
                 python=platform.python_version(), cpu_count=os.cpu_count(), load=os.getloadavg(),
                 compiler=text_of("blood", "--version"), swift=text_of("swift", "--version").splitlines()[0],
                 node=text_of("node", "--version"), packages={**lock["dependencies"], **lock["devDependencies"]},
                 power=text_of("pmset", "-g", "batt").partition("\n")[0])
    if webkit.exists():
        found["webkit"] = plistlib.loads(webkit.read_bytes()).get("CFBundleVersion")
    return found


def build_host():
    if not (ROOT / "ui/node_modules/vite").is_dir():
        raise ValueError("run bun install in ui/ first")
    command = ["swift", "build", "-c", "release", "--package-path", str(ROOT / "host")]
    subprocess.run(command, check=True, capture_output=True, text=True, timeout=600)
    return Path(text_of(*command, "--show-bin-path").splitlines()[-1]) / "pulse-host"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sessions", type=positive, default=5, help="fresh hosts for the timed edits")
    parser.add_argument("--warmups", type=positive, default=3, help="edits per session that are kept apart")
    parser.add_argument("--edits", type=positive, default=10, help="measured edits per session")
    parser.add_argument("--rounds", type=positive, default=5, help="times that each fault is repeated")
    parser.add_argument("--port", type=positive, default=5179, help="loopback port for Vite")
    args = parser.parse_args()
    report = dict(schema="pulse.window/1", started=datetime.now(timezone.utc).isoformat(),
                  arguments=vars(args), failures=[], sessions=[])
    try:
        report.update(environment())
        host = build_host()
        with tempfile.TemporaryDirectory(prefix="pulse-window-") as tmp:
            session = Session(host, Path(tmp) / "failures", args.port)
            try:
                for row in failures(session, args.rounds):
                    report["failures"].append(row)
            except ValueError:
                report["last_events"] = session.events[-60:]
                raise
            finally:
                session.close()
            for number in range(1, args.sessions + 1):
                session = Session(host, Path(tmp) / f"session-{number}", args.port)
                row = dict(session=number, edits=[])
                report["sessions"].append(row)
                try:
                    row["cold_ns"] = session.prepare()
                    row["frames_per_second"] = session.wait(0, "page")["frames_per_second"]
                    for index in range(1, args.warmups + args.edits + 1):
                        result = edit(session, f"R{number:02}{index:02}")
                        row["edits"].append(dict(warmup=index <= args.warmups, **result))
                except ValueError:
                    report["last_events"] = session.events[-60:]
                    raise
                finally:
                    session.close()
        bad = [row for row in report["failures"] if row["problem"]]
        bad += [row for item in report["sessions"] for row in item["edits"] if row["problem"]]
        if bad:
            raise ValueError(f"{len(bad)} trials failed, the first with: {bad[0]['problem']}")
    except (OSError, subprocess.SubprocessError, ValueError) as exc:
        report["error"] = str(exc)
        if isinstance(exc, subprocess.CalledProcessError):
            print(exc.stderr or exc.stdout, file=sys.stderr)
    report["finished"] = datetime.now(timezone.utc).isoformat()
    print(json.dumps(report, separators=(",", ":")))
    return int("error" in report)


if __name__ == "__main__":
    sys.exit(main())
