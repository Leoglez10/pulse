# Pulse

[![Status: feasibility study](https://img.shields.io/badge/status-feasibility_study-7253b3)](docs/research.md)
[![Target: macOS arm64](https://img.shields.io/badge/target-macOS_arm64-374151)](ROADMAP.md)
[![Blood tested: 0.0.19](https://img.shields.io/badge/Blood_tested-0.0.19-9f2437)](docs/blood-feasibility.md)

**Can a developer edit a native backend without losing the state of a web UI?** Pulse is a working name for an experiment with [Blood](https://github.com/anomalyco/blood), a system WebView and an independently replaceable backend.

There is **no installable framework, SDK or CLI** here. Phase 0 contains research, reproducible lab inputs and a prototype specification. The intended open-source license has not been selected.

## First result

[Read the living research manuscript](docs/index.md) · [Study roadmap](ROADMAP.md) · [Publication plan](docs/publication.md)

A small Blood worker was rebuilt and answered through a pipe in **298.9 ms median, 309.4 ms p95** across 20 edits on one M1 Pro. The old worker still answered. This excludes a watcher, WebKit and React. It is not an app reload benchmark or a win over Tauri.

- [Read the technical report](docs/research.md) or [reproduce the probes](docs/lab.md).
- [Review the architecture](docs/architecture.md) and [why the worker is separate](docs/adr/0001-worker-boundary.md).
- [See the first prototype's acceptance tests](ROADMAP.md) and [security constraints](SECURITY.md).

## What would make this worth building?

A measurable improvement over existing tools and over another language in the same shell. See the [vision](docs/vision.md), [competitor source review](docs/competitors.md) and [benchmark design](docs/benchmarks.md). To challenge a result, start with the [contribution guide](CONTRIBUTING.md).
