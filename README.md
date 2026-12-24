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
> This is research. **There is no framework or SDK to install yet.** The repository contains a working compiler benchmark, its raw data, a prototype design and the research site.

## The idea

```mermaid
flowchart LR
    UI["Web UI<br/>system WebView"] <--> Host["Native host<br/>stays alive"]
    Host <--> Old["Current Blood worker"]
    Host -. "switches once healthy" .-> New["Rebuilt Blood worker"]
```

If a build fails, the last working backend should keep answering. This design is **proposed, not implemented**: see the [architecture](docs/architecture.md) and [why the worker is a separate process](docs/adr/0001-worker-boundary.md).

## Results so far

All measurements come from one M1 Pro.

| Study | What was measured | Result |
| --- | --- | --- |
| **E00** · Blood 0.0.19 | Edit, rebuild and first reply from the new worker over a pipe (20 edits) | **298.9 ms** median, 309.4 ms p95 |
| **E01** · Blood 0.0.22 | Development build after a leaf edit, 104 lines (5 edits) | **245.9 ms** median |
| **E01** · Blood 0.0.22 | Development build after a leaf edit, 1,004 lines (5 edits) | **262.5 ms** median |

In E00, the old worker still answered after every replacement. In E01, all 32 generated binaries returned the expected sum.

<a href="https://leoglez10.github.io/pulse/lab/"><img src=".github/assets/benchmark-lab.png" alt="Benchmark lab showing E01 build times for 104 lines: fresh build 0.665 s (one observation), and medians of 0.030 s unchanged, 0.246 s after a leaf edit and 0.248 s after a shared edit" width="700"></a>

Explore every observation in the [interactive benchmark lab](https://leoglez10.github.io/pulse/lab/).

**What these numbers do not show:** neither study includes a file watcher, WebKit or React. They are not app reload times, and they do not show an advantage over Tauri or any other tool. E00 and E01 use different inputs and compilers, so do not compare them with each other.

Raw data: [E00](docs/phase-0.csv) · [E01](docs/data/e01-2026-12-24.json). Method and limits: [phase 0 report](docs/research.md) · [manuscript](docs/index.md).

## Status

| Stage | State |
| --- | --- |
| E00 · feasibility | Observed |
| E01 · compiler | Pilot complete |
| E02 · transport | Next |
| E03 · window, E04 · comparison, E05 · delivery, E06 · agents | Planned |

The [roadmap](ROADMAP.md) defines the acceptance tests and the conditions for stopping.

## Try it

### Reproduce the compiler benchmark

Requires macOS arm64, Python 3.14 and Blood 0.0.22. There are no packages to install. From the repository root:

```sh
python3 -B -m unittest discover -s benchmarks
python3 -B benchmarks/compiler.py --functions 24 249 --blocks 5
```

The second command prints a JSON report. Read the [benchmark guide](benchmarks/README.md) before comparing results.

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
| [`benchmarks/`](benchmarks/README.md) | E01 compiler benchmark and its tests |
| [`site/`](site/) | Astro Starlight site: search, benchmark lab and frozen study editions |

Further reading: [vision](docs/vision.md) · [competitor source review](docs/competitors.md) · [benchmark design](docs/benchmarks.md) · [phase 0 lab notebook](docs/lab.md) · [publication plan](docs/publication.md)

## Contributing

Challenging a result is as useful as adding one. Start with a falsifiable question and the [contribution guide](CONTRIBUTING.md). Read the [security constraints](SECURITY.md) first: there is no private reporting channel yet, so do not post sensitive details in public issues.

## License

No license has been selected yet. The intent is to release Pulse as open source, but until a license is added, public access does not grant reuse rights.
