"""Pulse Bench 0.1: instrument Blood builds, not application reloads."""
import argparse
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import platform
import subprocess
import sys
import tempfile
import time

BUILD = ["blood", "build", "--dev", "-o", "../worker"]


def positive(value):
    number = int(value)
    if number <= 0:
        raise argparse.ArgumentTypeError("expected a positive integer")
    return number


def fixture(count, leaf, shared):
    lines = ["namespace scale", "priv fn common() -> u64 {",
             f"    {shared}", "}"]
    for i in range(count):
        delta = leaf if i == 0 else 0
        lines.extend([f"priv fn part_{i}() -> u64 {{",
                      f"    common() + {delta}", "}"])
    lines.extend(["pub fn main() needs { std.sys.Stdio } fails { std.sys.IoError } {",
                  "    let total: u64 = 0"])
    lines.extend(f"    total += part_{i}()" for i in range(count))
    lines.extend(['    std.sys.Stdio.write_out("$total")?', "}"])
    return "\n".join(lines) + "\n"


def edits(blocks):
    yield 0, "fresh", 0, 1
    leaf, shared = 0, 1
    for block in range(1, blocks + 1):
        yield block, "unchanged", leaf, shared
        order = ("leaf", "shared") if block % 2 else ("shared", "leaf")
        for case in order:
            if case == "leaf":
                leaf += 1
            else:
                shared += 1
            yield block, case, leaf, shared


def run_size(count, blocks, samples):
    with tempfile.TemporaryDirectory(prefix="pulse-bench-") as tmp:
        package = Path(tmp) / "scale"
        package.mkdir()
        env = dict(os.environ, TMPDIR=tmp + "/", BLOOD_DAEMON="0",
                   BLOOD_OFFLINE="1", CLANG_MODULE_CACHE_PATH=tmp + "/clang")
        env.pop("BLOOD_DB", None)
        env.pop("BLOOD_OBJ_CACHE", None)

        def run(command):
            return subprocess.run(command, cwd=package, env=env, text=True,
                                  check=True, capture_output=True, timeout=60)

        (package / "package.blood").write_text(
            'Package { name: "scale", entry: "scale.main" }\n')
        for block, case, leaf, shared in edits(blocks):
            source = fixture(count, leaf, shared)
            if case != "unchanged":
                (package / "main.blood").write_text(source)
            row = dict(functions=count, lines=source.count("\n"), block=block,
                       case=case, verified=False)
            samples.append(row)
            start = time.perf_counter_ns()
            try:
                run(BUILD)
            finally:
                row["build_ns"] = time.perf_counter_ns() - start
            expected = count * shared + leaf
            output = run(["../worker"]).stdout
            if output != str(expected):
                raise ValueError(f"Expected {expected}, received {output!r}")
            row.update(value=expected, verified=True)
        for action in ("check", "lint"):
            run(["blood", action])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--functions", nargs="+", type=positive, default=[24, 249],
                        help="leaf counts, each in a fresh package (default: 24 249)")
    parser.add_argument("--blocks", type=positive, default=5,
                        help="edit blocks per size, 1–8 to keep literals one digit")
    args = parser.parse_args()
    if args.blocks > 8:
        parser.error("use at most 8 blocks; repeat sessions for more samples")
    report = dict(schema="pulse.compiler/1", started=datetime.now(timezone.utc).isoformat(),
                  system=platform.system(), arch=platform.machine(), os=platform.mac_ver()[0],
                  python=platform.python_version(), cpu_count=os.cpu_count(), command=BUILD,
                  blocks=args.blocks, sizes=args.functions, samples=[])
    try:
        version = subprocess.run(["blood", "--version"], check=True, timeout=10,
                                 capture_output=True, text=True)
        report["compiler"] = (version.stdout + version.stderr).strip()
        for count in args.functions:
            run_size(count, args.blocks, report["samples"])
    except (OSError, subprocess.SubprocessError, ValueError) as exc:
        report["error"] = str(exc)
        if isinstance(exc, subprocess.CalledProcessError):
            print(exc.stderr or exc.stdout, file=sys.stderr)
    print(json.dumps(report, indent=2))
    return int("error" in report)


if __name__ == "__main__":
    sys.exit(main())
