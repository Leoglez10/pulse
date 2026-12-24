<div align="center">

<img src="site/src/assets/mark.svg" alt="Pulse logo" width="96">

# Pulse

**Can you edit a native backend without losing the state of the web UI in front of it?**

[![Research site](https://github.com/Leoglez10/pulse/actions/workflows/pages.yml/badge.svg?branch=main)](https://github.com/Leoglez10/pulse/actions/workflows/pages.yml)
[![Status: feasibility study](https://img.shields.io/badge/status-feasibility_study-7253b3)](docs/research.md)
[![Target: macOS arm64](https://img.shields.io/badge/target-macOS_arm64-374151)](ROADMAP.md)
[![Compiler pilot: Blood 0.0.22](https://img.shields.io/badge/Blood_pilot-0.0.22-9f2437)](docs/index.md)

[Research site](https://leoglez10.github.io/pulse/) · [Manuscript](docs/index.md) · [Roadmap](ROADMAP.md) · [Contributing](CONTRIBUTING.md)

</div>

Changing backend code in a desktop app often means restarting it, and losing the half-filled form or scroll position you were testing. Pulse studies a different loop: keep the window open and replace only the backend, written in [Blood](https://github.com/anomalyco/blood).

> [!IMPORTANT]
> This is research. **There is no framework or SDK to install yet.** The repository contains a first macOS prototype, the benchmarks, their raw data and the research site.

## The idea

```mermaid
flowchart LR
    UI["Web UI<br/>system WebView"] <--> Host["Native host<br/>stays alive"]
    Host <--> Old["Current Blood worker"]
    Host -. "switches once healthy" .-> New["Rebuilt Blood worker"]
```

If a build fails, the last working backend should keep answering. A first prototype of this design works on one Mac with one command: see the [architecture](docs/architecture.md) and [why the worker is a separate process](docs/adr/0001-worker-boundary.md).

## Results so far

All measurements come from one M1 Pro.

| Study | What was measured | Result |
| --- | --- | --- |
| **E00** · Blood 0.0.19 | Edit, rebuild and first reply from the new worker over a pipe (20 edits) | **298.9 ms** median, 309.4 ms p95 |
| **E01** · Blood 0.0.22 | Development build after a leaf edit, 104 lines (5 edits) | **245.9 ms** median |
| **E01** · Blood 0.0.22 | Development build after a leaf edit, 1,004 lines (5 edits) | **262.5 ms** median |
| **E02** · Blood 0.0.22 | One 1 KiB request and reply over a pipe (5 sessions of 10,000) | **6.2 µs** median, 16.9 µs p95 |
| **E02** · Blood 0.0.22 | Launch a prebuilt worker until it is ready, under load (30 replacements) | **72.1 ms** median, 78.0 ms p95 |
| **E03** · Blood 0.0.22 | Save a Blood edit until its result is visible in the same window (50 edits) | **384 ms** median, 519 ms p95, in the only run of three that completed |

In E00, the old worker still answered after every replacement. In E01, all 32 generated binaries returned the expected sum. In E02, no request was lost or repeated across 30 replacements, 30 bad candidates and 10 crashes. In E03, the page kept its counter, draft and scroll position in all 50 edits of the second run. A first run failed that check in one session, probably because someone touched the window, which was not confirmed. A third run stopped because one update never became visible. [That defect is open](docs/index.md).

<a href="https://leoglez10.github.io/pulse/lab/"><img src=".github/assets/benchmark-lab.png" alt="Benchmark lab showing E01 build times for 104 lines: fresh build 0.665 s (one observation), and medians of 0.030 s unchanged, 0.246 s after a leaf edit and 0.248 s after a shared edit" width="700"></a>

Explore every observation in the [interactive benchmark lab](https://leoglez10.github.io/pulse/lab/).

**What these numbers do not show:** E03 uses one tiny page and one command, so it is not the reload time of a real app. No study measured another framework, so they do not show an advantage over Tauri or any other tool. The studies use different inputs and compilers, so do not compare them with each other.

Raw data: [E00](docs/phase-0.csv) · [E01](docs/data/e01-2026-12-24.json) · [E02](docs/data/e02-2026-12-24.json) · [E03](docs/data/e03-2026-12-24-run-2.json). Method and limits: [phase 0 report](docs/research.md) · [manuscript](docs/index.md).

## Status

| Stage | State |
| --- | --- |
| E00 · feasibility | Observed |
| E01 · compiler | Pilot complete |
| E02 · transport | Pilot complete |
| E03 · window | Open defect: an update is sometimes not shown |
| E04 · comparison | Waits for E03 |
| E05 · delivery, E06 · agents | Planned |

The [roadmap](ROADMAP.md) defines the acceptance tests and the conditions for stopping.

## Try it

### Run the prototype

Requires macOS 15 or later on arm64, Swift 6 (tested with Xcode 27.3), Blood 0.0.22, Node 24 and Bun. From the repository root:

```sh
(cd ui && bun install --frozen-lockfile)
swift run --package-path host pulse-host --worker worker --ui ui
```

Change `"Hello, $name"` in `worker/main.blood` and save. The greeting changes in the open window, and the counter and the draft stay. This is a research prototype: read the [security constraints](SECURITY.md) and use only synthetic data.

### Reproduce the benchmarks

Requires macOS arm64, Python 3.14 and Blood 0.0.22. There are no packages to install. From the repository root:

```sh
python3 -B -m unittest discover -s benchmarks
python3 -B benchmarks/compiler.py --functions 24 249 --blocks 5
python3 -B benchmarks/transport.py
python3 -B benchmarks/window.py      # opens a window, needs screen recording permission
```

The last three commands each print a JSON report. Read the [benchmark guide](benchmarks/README.md) before comparing results.

### Run the research site

Requires Bun and Node 24.

```sh
cd site
bun install --frozen-lockfile
bun run dev     # http://localhost:4321/pulse/
bun run check   # tests, build and internal links
```

Edit the Markdown and data at their original paths, then restart `dev`. Files under `site/src/content/docs/` are generated. Each push to `main` runs the checks and publishes the site.

## Find your way around

| Path | Contents |
| --- | --- |
| [`docs/`](docs/index.md) | Manuscript, reports, design documents and raw data |
| [`worker/`](worker/) | Blood worker: framed protocol, closed `greet` command and tests |
| [`host/`](host/) | Swift host: window, bridge, worker supervision and reload, with tests |
| [`ui/`](ui/) | React page of the prototype |
| [`benchmarks/`](benchmarks/README.md) | E01 compiler, E02 transport and E03 window benchmarks, with their tests |
| [`site/`](site/) | Astro Starlight site: search, benchmark lab and frozen study editions |

Further reading: [vision](docs/vision.md) · [competitor source review](docs/competitors.md) · [benchmark design](docs/benchmarks.md) · [phase 0 lab notebook](docs/lab.md) · [publication plan](docs/publication.md)

## Contributing

Challenging a result is as useful as adding one. Start with a falsifiable question and the [contribution guide](CONTRIBUTING.md). Read the [security constraints](SECURITY.md) first: there is no private reporting channel yet, so do not post sensitive details in public issues.

## License

No license has been selected yet. The intent is to release Pulse as open source, but until a license is added, public access does not grant reuse rights.
