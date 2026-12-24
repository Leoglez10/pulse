# Pulse

[![Status: feasibility study](https://img.shields.io/badge/status-feasibility_study-7253b3)](docs/research.md)
[![Target: macOS arm64](https://img.shields.io/badge/target-macOS_arm64-374151)](ROADMAP.md)
[![Compiler pilot: Blood 0.0.22](https://img.shields.io/badge/Blood_pilot-0.0.22-9f2437)](docs/index.md)

**Can a developer edit a native backend without losing the state of a web UI?** Pulse is a working name for an experiment with [Blood](https://github.com/anomalyco/blood), a system WebView and an independently replaceable backend.

There is **no installable desktop framework or SDK** here. The repository contains a working [compiler benchmark](benchmarks/README.md), research and a prototype specification. The intended open-source license has not been selected.

## Early results

[Read the living research manuscript](docs/index.md) · [Study roadmap](ROADMAP.md) · [Publication plan](docs/publication.md)

**E01 · Blood 0.0.22.** All 32 generated binaries returned the expected sum. Median development build time after a leaf edit was **245.9 ms** at 104 lines and **262.5 ms** at 1,004 lines (five edits each). [Raw pilot data](docs/data/e01-2026-12-24.json).

**E00 · Blood 0.0.19.** A small Blood worker was rebuilt and answered through a pipe in **298.9 ms median, 309.4 ms p95** across 20 edits on one M1 Pro. The old worker still answered. This excludes a watcher, WebKit and React. It is not an app reload benchmark or a win over Tauri.

- [Read the technical report](docs/research.md) or [reproduce the probes](docs/lab.md).
- [Review the architecture](docs/architecture.md) and [why the worker is separate](docs/adr/0001-worker-boundary.md).
- [See the first prototype's acceptance tests](ROADMAP.md) and [security constraints](SECURITY.md).

## Research site

[Read the site](https://leoglez10.github.io/pulse/). `site/` builds these documents and datasets with Astro Starlight and adds search, a benchmark lab and frozen study editions. Each push to `main` runs the checks and publishes it. To work on it locally with Bun and Node 24:

```sh
cd site
bun install --frozen-lockfile
bun run dev     # http://localhost:4321/pulse/
bun run check   # tests, build and internal links
```

Edit the Markdown and data at their original paths, then restart `dev`. Files under `site/src/content/docs/` are generated.

## What would make this worth building?

A measurable improvement over existing tools and over another language in the same shell. See the [vision](docs/vision.md), [competitor source review](docs/competitors.md) and [benchmark design](docs/benchmarks.md). To challenge a result, start with the [contribution guide](CONTRIBUTING.md).
