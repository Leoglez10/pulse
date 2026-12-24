---
title: "Pulse | Research notebook"
---

# Pulse: measuring the cost of changing a desktop application

**Living research manuscript · study design and exploratory evidence · not peer reviewed**

[Phase 0 report](research.md) · [Raw observations](phase-0.csv) · [Lab notebook](lab.md) · [Benchmark protocol](benchmarks.md) · [Publication checklist](publication.md)

## Abstract

A developer changes a backend function. How long until the existing window shows the correct result, and what work did the change invalidate? Pulse investigates this question with a required Blood backend and a web frontend on macOS arm64. The proposed design keeps the native host alive while rebuilding and replacing the backend. Our first experiment measured a reply over a pipe, not pixels. The next study separates compiler cost from process replacement, then adds the browser and an equivalent Tauri application. We report unsuccessful runs and negative results alongside improvements.

## 1. Motivation and scope

An edit that compiles quickly but loses a form, scroll position or in-flight operation imposes a recovery cost. Calling this a fast reload would measure only part of the developer's task. We therefore define a **successful edit** as a verified new result in the same window, with the old client state intact and no duplicate operation. A wrong or stale result counts as failure, never a faster sample.

Blood is a design constraint. The experiment can reject a claim about Blood or a proposed architecture without replacing the language. Our prospective contribution is a reproducible way to attribute delay and state loss across compiler, process, bridge and UI boundaries. We have not established novelty or superiority.

## 2. Prior work and competing explanations

[Tauri, Wry and Tao](competitors.md) separate application management, embedded web content and event delivery. Electrobun provides typed calls and Wails generates bindings. Neutralinojs illustrates process separation. Neither typed IPC nor a system WebView alone distinguishes Pulse. A persistent host could improve recovery with any backend. We need both a product comparison and a same-host control to separate those explanations.

[Kalibera and Jones (ISMM 2013)](https://kar.kent.ac.uk/33611/) motivate measuring variation at several levels. Repeating an edit within one process does not replicate a fresh toolchain session. [Maricq et al. (OSDI 2018)](https://www.usenix.org/conference/osdi18/presentation/maricq) motivate retaining hardware and execution context. These studies inform our method, not predictions about Blood.

## 3. Questions and decisions

| ID | Question | Evidence that would change the design |
| --- | --- | --- |
| RQ1 | How do size and dependency reach affect build time? | A shared edit that repeatedly exceeds the one-second p95 budget motivates changing package boundaries, then rerunning the same workload. |
| RQ2 | Does keeping the shell alive shorten correct edit-to-pixel time? | A lost counter, stale reply or new document fails the trial. If process startup dominates, test batching or a linked control. |
| RQ3 | Is the same React application faster than its Tauri counterpart? | Compare identical locked assets and data. If render time is unchanged but IPC improves, attribute the effect to the bridge, not React. |
| RQ4 | Can an agent complete a verified task with less intervention? | Compare task success first, then wall time, cost, failed tool calls and human interventions. A shorter incorrect solution loses. |
| RQ5 | Can a release reach a user in under two minutes? | Report tag-to-downloadable artifact and runner-only time separately. A queued or unsigned run cannot stand in for a signed public release. |

## 4. Study register

| Study | Experimental unit | Evidence required to advance |
| --- | --- | --- |
| E00 · feasibility | One edited greeting and a child-process swap | Returned value, old worker liveliness and compiler identity. [Observed](research.md). |
| E01 · compiler | A build of one generated package | Pilot complete. [Raw JSON](data/e01-2026-12-24.json) includes all 32 builds, their scenario and output checks. |
| E02 · transport | A request and a replacement under load | Pilot complete. [Raw JSON](data/e02-2026-12-24.json) and [rerun](data/e02-2026-12-24-rerun.json). Split and merged frames, strict keys, bounds, failure recovery and latency distribution. |
| E03 · window | A visible update in a persistent WKWebView | **Open defect, not passed**: [run 1, failed](data/e03-2026-12-24-run-1.json), [run 2, passed](data/e03-2026-12-24-run-2.json), [run 3, failed](data/e03-2026-12-24-run-3.json). Native window identity, document nonce, counter and observed pixels. |
| E04 · comparison | A paired edit in matched applications | Tauri first, then Electrobun and Electron; separate same-host control. |
| E05 · delivery | One candidate release | Queue, dependency restore, build, verification, packaging, signing, notarization and artifact availability. |
| E06 · agents | A fresh task attempt | Fixed prompt, model version, tool permissions, time budget and hidden functional acceptance checks. |

### E01 protocol, recorded before the pilot

Use the installed Blood 0.0.22 toolchain, development builds, no resident daemon and a fresh temporary package per size. Generate 24 and 249 reachable functions for roughly 100 and 1,000 nonblank source lines. Every function calls one shared function. Accumulate every return value and verify the printed sum **after** timing each compiler invocation. Generated source and output checking are outside the timed interval.

Observe one fresh-package build per size. Then measure five blocks, each containing one unchanged build, one edit to a single leaf and one edit to the common function. Reverse edit order on alternating blocks. Keep file length fixed for edits, change the expected result each time and use the same output path. Time wall-clock elapsed with a monotonic clock. Keep the raw sequence, failures and actual line counts. Fresh package does not imply cold OS or compiler caches.

The pilot tests the instrument, not a performance threshold. Report medians, not a credible population tail from five trials. Only after checking correctness, expand to 10k, 50k and 100k lines in separate sessions. Randomize size order, include multiple independent packages, measure diagnostic latency and peak memory, and contrast synthetic fan-out with realistic command modules. Use the [comparison rules](benchmarks.md) for confirmatory runs.

### E02 protocol, recorded before the pilot

E02 asks whether a framed pipe can carry commands safely, what one exchange costs and whether a worker can be replaced while requests are pending. The first step of the [roadmap](../ROADMAP.md) supplies the worker; a Python driver stands in for the future Swift host. No WebView, watcher or compiler time is included.

**Subject.** A release build of the `worker` package with the installed Blood 0.0.22. Each frame is a four-byte unsigned big-endian length and one UTF-8 JSON object of at most 16 KiB. The product entry registers only `greet`. A separate benchmark entry adds `echo`, which returns its payload unchanged.

**Part A, conformance.** Send split, merged, malformed, extra-key, duplicate-key, wrong-type, oversized, truncated, non-UTF-8 and unknown-command input to the product entry. A request with a valid envelope and a bad argument gets one fixed error and the worker keeps serving. A broken frame or envelope ends the worker with status 2 after it answers the requests that came before. Standard output must contain frames only. One failed case fails the study and blocks the bridge.

**Part B, latency.** Time one request at a time, from before the write until the whole reply is read, with payloads of 32 B, 1 KiB and 8 KiB. In each of five sessions start a fresh process per cell, discard 1,000 exchanges and keep 10,000. Shuffle cell order with a recorded seed. `/bin/cat` returning the same bytes is the control: it measures the pipes, the scheduler and the driver. Decode and compare every reply outside the timed interval. Summarize each session first, then report the median across sessions. Requests within a session are not independent trials.

**Part C, replacement.** Keep 16 `greet` requests pending. Start a candidate with a different greeting, require its ready frame and one correct reply, route new requests to it, then let the old worker finish and exit. Repeat 30 times. Also offer candidates that exit at once, never become ready or announce another command list, 10 times each, and kill the active worker under load 10 times. Every request must end exactly once, as a correct reply from the worker that received it or as one `BACKEND_RESTARTED` error. Nothing is sent twice. Both workers are built in advance.

**Decision rules.** Attach the bridge only if every case in A and C passes. If the session p95 reaches 1 ms at any payload, test batching before adding commands. If replies pause for 100 ms or more during a healthy replacement, revisit the switch. Throughput is left for a later run.

### E03 protocol, recorded before the pilot

E03 asks whether a developer can save a Blood file and see the new result in the same window, without losing the page's state, and where the time goes. It covers steps S2 to S5 of the [roadmap](../ROADMAP.md).

**Subject.** A Swift host owns one AppKit window and one WKWebView. It starts Vite on a fixed loopback port, loads one React page from it, watches the `worker` sources, makes a development build after each change and replaces the Blood worker only when the new one is healthy. The page has a counter, a name field, a draft field, a scroll position and a random document nonce. Beside the greeting it paints two color patches derived from the greeting text.

**Observed pixels.** The host captures its own window with ScreenCaptureKit. A revision counts as visible at the display time of the first captured frame whose patches match the greeting that the worker returned. This observes the image macOS composes, not the light from the panel, and it checks the patches, not the letters. Capture runs at up to 120 frames per second, so each time can be late by about one frame. All events share one monotonic clock with the external driver that saves the file.

**Part A, isolation and bridge.** Automated tests with a real WKWebView must show that a wrong port, a child frame, a new window and an external navigation are denied, and that only the main frame of the exact origin can call `greet`. Unknown commands, extra keys, wrong types and names outside 1 to 128 UTF-8 bytes get one fixed error. A stale or unsolicited worker reply never reaches the page.

**Part B, failures.** In a running window, save a syntax error, a worker that exits at once, one that never becomes ready and one that announces another command list, and kill the active worker. Do each 5 times. Then save five revisions 50 ms apart, 5 times. Also save an unchanged file 10 times, which must start no build. After every case the page must show the greeting of the last healthy revision, its state must be intact, and only one worker may remain alive.

**Part C, timing.** Run five sessions, each with a fresh host, a fresh copy of the sources and an empty project store. Record launch to first visible greeting. Then make 3 warmup edits and 10 measured edits of the greeting literal, at fixed length, waiting 500 ms after each result. For each edit record save, detection, build start and end, worker launch, ready frame, promotion, reply and visible pixels. After promotion, launch the same binary a second time and time its ready frame, to separate the cost of the first run of a new file.

**State check.** Before the edits, set the counter to 7, fill the draft and scroll the page. After every edit and every failure, the window number, nonce, counter, draft and scroll position must be unchanged. One lost value fails that trial, whatever its speed.

**Decision rules.** The design advances to E04 only if every case in A and B passes and all 50 measured edits keep their state. The proposed limits are a build p95 under 1 s and a save-to-visible p95 under 2 s. Summarize each session first, then report the median across sessions, and also the p95 over all 50 edits. If worker launch is more than half of the median save-to-visible time, study it before adding commands.

## 5. Analysis and limitations

### E01 · compiler pilot, 2026-12-24

All **32 of 32** generated executables returned the expected sum. Final package checks and lints passed. Times below are compiler wall time in milliseconds, rounded to one decimal. The first value per row is a single observation. Each remaining value is the median of five observations.

| Source lines | Fresh package (n=1) | Unchanged | Leaf edit | Shared edit |
| ---: | ---: | ---: | ---: | ---: |
| 104 | 665.3 | 29.7 | 245.9 | 248.2 |
| 1,004 | 495.3 | 28.2 | 262.5 | 261.9 |

**Interpretation.** Median leaf-edit time increased by 16.6 ms between these two fixtures. The larger package's first build was faster, but size order was fixed and neither first build was replicated. Shared edits reached 357.3 and 376.1 ms respectively. Five samples cannot distinguish cache effects, machine variation and true scaling. The next run should counterbalance package order and repeat in independent sessions before increasing fixture size.

**Reproduction.** Instrument revision `52e95f8862104ef26fed2881cc44c37c4ed60b98`, after protocol commit `2052538`. Run from the repository root:

```sh
python3 -B benchmarks/compiler.py --functions 24 249 --blocks 5
```

Machine: M1 Pro, 8 logical CPUs, 16 GiB, macOS 27.2.1 arm64, SDK 27.3, Apple Clang 21.0.0. Python 3.14.6 drove Blood 0.0.22 (compiler 609f4152, store 97d9c993). [Download the original report](data/e01-2026-12-24.json). For each size and case, take the median of `build_ns` and divide by 1,000,000. Keep the original sequence for order analysis.

**Instrument limitations.** The initial test suite does not exercise a failure partway through a series, an incorrect binary result or a failed final check. A subprocess timeout can discard partial diagnostic text. Add these controls before using the instrument as a release gate.

### E03 · window pilot, 2026-12-24

A saved Blood edit reached the pixels of the same window in **384 ms** median, and the page kept its state in all 50 measured edits of the second run. **E03 has not passed.** Of three full runs, only the second one completed. The first failed its state check and the third stopped because an update never became visible.

**Open defect: an update is sometimes not shown.** In run 3, edit 8 of session 4 did not become visible within 15 s. Shorter repetitions under heavy CPU load failed the same way in some runs. The [one failure with a complete event trace](data/e03-2026-12-24-missed-update.json) shows that the change was detected, built and promoted, and that the host had the new worker's reply `R0102`. The window still did not show it. Frames recorded in two other failures kept arriving with the previous greeting, so the capture had not stopped. The update is therefore lost after the host receives the reply: in the bridge's delivery, in the page or in WebKit's painting. Which one is **unknown**. A separate loop of 208 edits under load, without the state checks and relaunches, did not reproduce it. All traced failures used a study window kept behind the others, with WebKit's occlusion detection switched off. Whether a normal window is affected is also unknown.

The next step is to read the page's own greeting when an update is missed. If the page has the new text, the fault is in painting; if not, it is in delivery. The decision to advance to E04 waits for that.

**Part A, isolation and bridge.** All 27 host tests passed, eight of them with a real WKWebView or its origin rules. They cover the denied ports, frames, windows, redirects and navigations, the closed argument schema, and stale or unsolicited replies. One result was unexpected: WebKit replaces an unpaired surrogate with U+FFFD before the host sees the text. The host therefore refuses every name that contains U+FFFD.

**First run.** All 40 failure cases passed, but in one of five sessions the scroll position changed, and later the counter too. The window number, nonce and draft did not change, so the page was not reloaded. A person using the Mac could have scrolled and clicked the floating window, but the instrument did not record the values or block the pointer, so this cause is **not confirmed**. The window was then made to ignore the pointer, the instrument was made to record lost values, and the whole protocol was run again.

**Part B, failures, second run.** All 40 cases passed: five each of a syntax error, a worker that exits at once, one that is never ready, one with another contract, a killed worker and five rapid edits, plus ten unchanged saves. The last healthy greeting stayed, the state was intact and one worker remained alive every time.

**Part C, timing, second run.** The first value is the median of five session medians. The second is the p95 over all 50 edits. Times are in milliseconds.

| Step | Median | p95 |
| --- | ---: | ---: |
| Save to change detected | 13.1 | 17.5 |
| Development build | 247.0 | 370.6 |
| Launch of the new worker to its ready frame | 112.5 | 129.5 |
| Health check and switch | 1.1 | 1.3 |
| Switch to the page's reply | 0.6 | 0.9 |
| Reply to visible pixels | 8.4 | 11.9 |
| **Save to visible pixels** | **384.2** | **518.8** |
| Second launch of the same binary, outside the total | 3.2 | 3.8 |

Host launch to the first visible greeting took 1,138 ms median over five sessions, including Vite and the first build. The slowest edit took 600 ms. In the first run, which was slower throughout, save to visible took 452 ms median and 575 ms p95, and one edit took 1,203 ms.

**Interpretation, second run only.** The proposed limits hold in that run: the build p95 is under 1 s and the save-to-visible p95 is under 2 s. The build is about two thirds of the delay. Launching the new worker is 29%, under the registered threshold of one half, but nearly all of it is the cost of running a file for the first time: the same binary is ready in 3.2 ms the second time. macOS checks new executables when they first run, which is a likely cause that this study did not isolate. The bridge, the switch and React together cost about 10 ms.

**Reproduction.** Protocol commit `7aa4ac8`, instrument `3f7b760` for the first run and `b5536fb` for the second. The program opens a window and needs screen recording permission. Run `bun install` in `ui/` first, then, from the repository root:

```sh
python3 -B benchmarks/window.py > e03.json
```

**Third run.** After the second run the study window was moved behind every other window, so that it does not disturb the person using the Mac. All 40 failure cases passed and the 34 measured edits before the stop kept their state. Median save to visible was 470 ms, and reply to visible rose from 8 to 41 ms. The machine was also busier, so the cause of that rise is not isolated.

**Limits.** One small worker, one short edit and one machine, on battery with other applications open (load average 5 to 9), so the timings are exploratory. The study sets the state by script, not by hand. It checks color patches, not the letters. It did not measure whether the page stays responsive during a build. No other framework was measured, so nothing here shows an advantage over Tauri or any other tool.

### E02 · transport pilot, 2026-12-24

Every registered rule passed. The transport may be attached to a bridge for the next study. This says nothing yet about a WebView or a real Swift host.

**Part A, conformance.** All **34 of 34** cases gave the expected replies, exit status and diagnostics. Unlike the derived decoder in E00, the worker reads each object field by field and refuses extra, repeated and escaped duplicate keys.

**Part B, latency.** Each value is the median of five session summaries, in microseconds, with 10,000 exchanges per session.

| Payload | Control median | Worker median | Difference | Control p95 | Worker p95 |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 32 B | 4.54 | 5.58 | 1.04 | 10.33 | 14.17 |
| 1 KiB | 4.75 | 6.17 | 1.42 | 14.25 | 16.92 |
| 8 KiB | 6.83 | 11.96 | 5.13 | 19.29 | 28.79 |

The highest p95 of any worker session was 30.7 µs, far below the 1 ms rule. Most of a small exchange is the pipe, the scheduler and the driver, not the worker. The slowest single worker exchange took 569 µs; the slowest control exchange took 6.8 ms, so rare long pauses come from the system or the driver, not only from a worker.

**Part C, replacement.** All 30 healthy candidates took over with 16 requests pending. The time from launch to a ready frame was 72.1 ms median and 78.0 ms p95, and the old worker had exited 72.9 ms after the launch at the median. The longest pause between replies in a healthy replacement was 7.9 ms, measured in the corrected rerun below, against a limit of 100 ms. All 30 bad candidates were refused while the old worker kept answering. Each of the 10 kills ended exactly 16 requests with `BACKEND_RESTARTED`, and service returned in 91.9 ms median. Of 4,346,813 requests, 4,346,653 got one correct reply and 160 got one rejection. None was lost, repeated or answered by the wrong worker.

**Corrected rerun.** A code review after the pilot found that its pause figure (3.4 ms at most) was unreliable. It included the time to copy the candidate, and it missed a pause still open when the old worker had left. The instrument was fixed and the whole protocol was run again on the same day. Every rule passed again: 34 of 34 cases, 30 of 30 replacements, 30 of 30 bad candidates refused and 16 rejections in each of 10 kills, over 3,589,089 requests. The machine was busier (load average about 7), and exchanges were slower:

| Payload | Control median | Worker median | Control p95 | Worker p95 |
| ---: | ---: | ---: | ---: | ---: |
| 32 B | 4.96 | 5.92 | 23.33 | 26.92 |
| 1 KiB | 4.92 | 7.88 | 24.71 | 32.29 |
| 8 KiB | 7.46 | 13.71 | 32.96 | 42.38 |

The highest p95 of any worker session was 62.8 µs. Launch to ready took 68.0 ms median and 77.3 ms p95. The longest pause was 7.9 ms in a healthy replacement and 15.5 ms while a bad candidate was being refused. The first table and the benchmark lab keep the original pilot; the difference between the runs shows how much these timings depend on the state of the machine.

**Interpretation.** Exchange cost is not a reason to reconsider the [process boundary](adr/0001-worker-boundary.md). Launching the candidate dominates a replacement. A separate probe of 20 new copies of the product worker, not part of the registered protocol, took 87.2 ms median on the first run of each copy and 11.1 ms on the second. That points to work macOS does the first time it runs a new file. Every rebuild produces a new file, so E03 should time first launch as its own step.

**Reproduction.** Protocol commit `0bee188`, instrument revision `9f517cfa2cd47bcc7d9c10b3c6ffa0cf1607639d`. The rerun used `85ae9cbb9562ca625f90248b7cbaf2ebc6514415`. Run from the repository root:

```sh
python3 -B benchmarks/transport.py > e02.json
```

The machine and tools match E01. The command exits 1 if any case, reply or count is wrong.

**Deviations and limits.** Two details were fixed after small trial runs and before the pilot. Each candidate starts from a new copy of its binary, as a rebuild would. The active worker is stopped just before it is killed, because otherwise it often answered everything first and the case tested nothing. The Mac ran on battery with other applications open (load average 5.1), so these timings are not confirmatory. The Python driver also limits precision at a few microseconds. Only one fault of each kind was modeled, and throughput was not measured.

### E00 · earlier feasibility experiment

E00 observed 298.9 ms median and 309.4 ms sample p95 across 20 changed builds through the first new worker reply. The experiment used Blood **0.0.19** and no watcher or browser. It also exposed a coalesced-read failure and permissive handling of an extra JSON field. Those negatives define E02 tests. E01 uses different inputs and a different compiler; comparing their medians would not measure the effect of an upgrade.

Track edits that fail to compile separately from successful edits. Count timeouts, invalid outputs, lost state and missing measurements against the full denominator. For paired comparisons, report absolute differences and uncertainty by session. Do not pool individual messages as independent devices. Retain unsuccessful series; corrections get a new study revision and a reason.

### Threats to validity

- **Construct:** reply time is not paint time, source lines are not semantic complexity and agent tokens are not human satisfaction.
- **Internal:** caches, power state, fixed size order, compiler optimizations and filesystem activity can confound differences. A fan-out edit need not recompile every caller.
- **External:** one Apple Silicon machine cannot represent other systems. A generated arithmetic package is not a production application.
- **Selection:** keep trial order, failed attempts and protocol changes. A new threshold after observing results starts a new hypothesis.

## 6. Toward a thesis

Separate the future thesis into research question and related work, design rationale, instrument validation, controlled comparisons, negative results and limitations. Archive the exact inputs with each reported table. Before a human developer study, obtain applicable institutional approval and consent; do not collect personal prompts, code or identifiers by default. Agent-only results cannot establish human usability.

The [architecture decision](adr/0001-worker-boundary.md), [Blood feasibility matrix](blood-feasibility.md) and [source comparison](competitors.md) form the technical appendix. A future literature review should document search terms, inclusion criteria, editions and access dates; the engineering scan is not a systematic review.
