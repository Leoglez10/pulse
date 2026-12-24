# Pulse Bench · E01 and E02

Use Python 3.14 and Blood 0.0.22 on macOS arm64 to reproduce these pilots. No packages to install. Run at the repository root with an idle machine and a trusted compiler.

## E01 · compiler

```sh
python3 -B -m unittest discover -s benchmarks
python3 -B benchmarks/compiler.py --help
python3 -B benchmarks/compiler.py --functions 24 249 --blocks 5
```

The last command emits one JSON report on stdout. Redirect to a **new** file outside the repository. Preserve stderr separately for diagnostics. Never overwrite a published result. Exit 0 requires all printed sums and final Blood checks to pass; exit 1 records a runtime failure and partial samples; invalid arguments exit 2. Check for an error key before analyzing data.

- Each size is a new temporary package. Source is 4 × leaf count + 8 lines, excluding the manifest. Only the last source state per size runs check and lint. Every measured build runs the executable.
- The timer covers the compiler process, not source generation, output verification or any UI. The first build is a fresh package, not a cold computer. Use up to eight blocks per session to keep edits equal in length.
- Each sample records size, block, scenario, wall time in nanoseconds, verification and the result on success. Group by size and case; never mix unchanged and changed builds. Record machine model, RAM, SDK and the exact Git revision alongside each report.
- This is a Python measurement driver, not a runtime dependency for Pulse. The measured program is Blood. No synthetic scaling claim extends to real applications.

See the [research manuscript](../docs/index.md) for the protocol and validity limits.

## E02 · transport

```sh
python3 -B benchmarks/transport.py --help
python3 -B benchmarks/transport.py > e02.json
```

The program builds the [worker](../worker) in a temporary folder, then checks its protocol, times single exchanges and replaces it under load. It takes under a minute after the builds. Exit 0 requires every conformance case, reply and request count to be right; exit 1 leaves an `error` key in the report.

- `conformance` lists each case and what differed if it failed.
- `latency` holds raw round trips in nanoseconds per session, subject and payload, in the order they ran. `control` is `/bin/cat`. Summarize each session before combining sessions.
- `replacement` holds one row per healthy swap, bad candidate and crash, and the totals for sent, replied and rejected requests.
- The Python driver stands in for a native host. It is not part of Pulse, and its own cost is inside every timing.
