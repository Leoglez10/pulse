# Phase 0 technical report · 2026-12-24

**Proceed to one macOS experiment, not a framework commitment.** A Blood executable can answer over pipes and be replaced without killing the existing worker. That is enough to try a persistent host. It does **not** establish that Blood is faster than an alternative, nor that React survives a rebuild.

## What was tested

| Environment | Observed locally |
| --- | --- |
| Machine | MacBookPro18,3 · Apple M1 Pro · 8 logical CPUs · 16 GiB |
| System | macOS 27.2.1 (26B131), arm64 · macOS SDK 27.3 |
| Native | Apple Clang 21.0.0 · Apple Swift 6.4.4 · Xcode developer directory |
| Blood | 0.0.19, compiler 54f5e63e, store vintage c0ae8ad1 |
| Other tools | Bun 1.4.0 · Node 24.18.0 · Python 3.14.6 (timing driver) |

The workspace started empty, without a Git history, app, lockfile or test runner. All executable experiments ran outside it. The local Blood skill and installed CLI guides informed the probes. The [upstream release page](https://github.com/anomalyco/blood/releases/tag/v0.0.22) reported **0.0.22** (0d07ddc); it was not installed or measured. Do not combine results across versions. Online source references are snapshots of moving branches unless tagged.

| Question | Result | Consequence |
| --- | --- | --- |
| Can a real Blood function respond without EOF? | Yes. An interactive worker greeted Léo while its input stayed open. | Test a framed transport, not shell-per-call. |
| Can the old process live through replacement? | Yes, it answered correctly after the candidate in all 20 trials. | Keep the host and last healthy worker alive during builds. |
| Can we cross native boundaries? | C → Blood static and dynamic, Swift → Blood static, Blood → Objective-C class lookup passed. | A small native adapter is plausible. No tested WebKit lifecycle yet. |
| Is automatic decoding sufficient? | No for the tested policy: an extra key was accepted. Two requests also coalesced in a naive reader. | Reject extra keys explicitly; implement bounded framing before exposing JS. |
| Can we use the proposed decorator? | The local compiler rejected it. | Start with an explicit registry, no compiler fork. |

## Local timings, not framework benchmarks

[Raw data](phase-0.csv) · [inputs and driver](lab.md) · 20 observations per row, ms. Median averages the middle pair. p95 is sorted observation 19. Values below are rounded to one decimal.

| Measurement | Median | p95 |
| --- | ---: | ---: |
| No source change, primed build | 15.5 | 17.3 |
| Changed literal, dev build | 200.5 | 207.1 |
| End of write → verified new process reply, including build | 298.9 | 309.4 |

The driver used the same store and directory, default object caching, daemon disabled and a preinstalled toolchain. It called the compiler directly after writing. It did not include file detection, scheduling by a watcher, WebKit, React, paint, cold installation or a competing framework. A no-op cache hit is **not** a changed build. A changed build is **not proof** of which compiler stages were reused. The small sample and single package do not characterize tail latency at application scale.

The worker executable was 440,419 bytes (dev). Separate arithmetic artifacts were 442,256 bytes (archive) and 101,563 bytes (C-facing shared library). These are different products with different inputs, not app sizes; do not sum or rank them.

## Decision and falsification

Choose [C for the prototype](adr/0001-worker-boundary.md). The largest uncertainty is not whether the compiler emits native code. It is whether real edits become visible quickly, *without UI or request loss*, and whether Blood contributes to that result. A persistent shell might give the same benefit to another language.

1. First prove [the smallest end-to-end loop](https://github.com/Leoglez10/pulse/blob/main/ROADMAP.md) with a fixed command and a visible counter.
2. Then hold the host and protocol fixed and swap only the worker implementation. Compare that control separately from the [framework benchmark](benchmarks.md).
3. If the control matches Blood, credit the architecture, not the language. If the benefit disappears at realistic scale or requires weakening validation, stop before investing in packaging and plugins.

See [Blood evidence](blood-feasibility.md), [eight source comparisons](competitors.md), [architecture](architecture.md) and [security gates](https://github.com/Leoglez10/pulse/blob/main/SECURITY.md).
