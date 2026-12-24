# Benchmark protocol · proposed

Only the [worker microexperiment](research.md) has results. No Pulse app or competitor ranking exists. This protocol separates **framework experience** from **the effect of using Blood**.

## Fixtures and controls

1. Build Pulse, Tauri, Electrobun and Electron versions of the same one-window app. Share a pinned React/Vite lockfile, viewport, local fonts/assets, stateful counter, input, greeting and rendered revision. No network requests, extra plugins or devtools. Use the default system WebView where applicable; record engine versions and Electron's bundled engine.
2. Change only a constant in the equivalent backend handler. Use unique fixed-length revisions; verify the previous and next values. Use each documented dev workflow, recording restarts, manual actions, HMR behavior and state loss. If unsupported, report that rather than simulating a zero. Never compare a transpilation step to full packaging.
3. Separately run the **same Pulse shell** with a minimal alternative worker (Bun/TypeScript first) using identical framing, validation, process replacement and request corpus. Include runtime startup; record any worker runtime distribution cost. This isolates worker/toolchain effects from the host design. A synthetic echo alone cannot establish application performance.
4. Repeat with a realistic multi-module command/serialization workload. Record source size and dependency graph. Test both leaf edits and shared contract changes separately.

## Execution

Use one physical Mac on AC power, a fixed power mode, stable temperature, identical architecture and no background builds. Record machine, RAM, cores, OS build, SDK, WebKit, all compiler/runtime/framework versions and Git SHAs, lock hashes, flags, commands, cache paths, renderer and signing settings. Install dependencies ahead of time. Disable updates and isolate per-run state. Randomize framework order in paired blocks; retain the seed.

Collect at least 30 independent runs per build/start/edit cell after three uncounted warmups for warm scenarios. Each cold run gets a fresh workspace and empty project/tool build caches, keeping installed dependencies and SDK; record any shared caches that could not be reset. Do not flush system caches. Use release arm64 for runtime and size, development mode for edits. Always report failures, timeouts and missing measurements beside successful samples.

| Metric | Start → stop or method |
| --- | --- |
| Cold build | Monotonic clock before clean build command → zero exit and runnable minimal app, no installation, packaging timed separately. |
| Warm build | Same command with primed outputs, no edit. |
| Incremental build | Changed source written → updated executable/artifact ready. Also record compiler invocation → exit and evidence of actual stage reuse. |
| Save to visible | External driver closes edited file → matching greeting visible. Trace detection, build, spawn, ready, reply and React commit. A double animation-frame callback is a proxy, not proof of pixels; validate with timestamped screen capture or visual sampling and record sampling error. |
| Startup | Launch fresh process → first interactive greeting and working counter. Distinguish first-ever profile from subsequent launches. |
| Memory | After 30 s settle, sample 60 s at 1 Hz. Record physical footprint and RSS by process, including worker, renderer, WebKit helpers and GPU. Identify shared helpers and pages separately; never call summed RSS unique memory. |
| CPU idle | Same interval, no animations or traffic. CPU seconds / elapsed seconds × 100 per process (100% = one core). Record helper attribution gaps. |
| Size | Measure stripped executable, complete runnable app bundle and compressed distribution separately in bytes. Include shipped runtimes, distinguish shared OS prerequisites. |
| IPC latency | JS monotonic clock before invoke → verified response, one in flight. Payloads 32 B, 1 KiB and 8 KiB of UTF-8, fixed echo contract, 1,000 warmups then 10,000 samples per cell. |
| IPC throughput | Same payloads, concurrency 1/8/16, 30 s steady load per run. Count validated completed calls/s and payload bytes/s, errors and queue saturation. |

Use one external monotonic timeline for cross-process milestones; do not subtract timestamps with unrelated origins. Save per-trial CSV with run, framework, scenario, revision, cache, phase, elapsed, unit, status, window/document IDs and counter before/after. Store raw IPC observations separately. Report median and nearest-rank p95 (sorted index ceil(0.95 × n), one-based) and n; for throughput also report p05. Use per-run summaries, not millions of correlated requests as independent trials.

## Decision rule before running

Proposed gates: p95 changed build <1 s, save-to-visible <2 s, first minimal build <5 s with dependencies installed. Require correct output, no lost counter/window on successful backend edits and last-good service after a bad edit. Compare memory against Electron with the same helper accounting. Report sizes even if unfavorable.

Pre-register a meaningful improvement before comparing: proposed **at least 20% lower median save-to-visible** than the fastest comparable state-preserving baseline, with a paired 95% bootstrap interval excluding zero improvement and no p95 regression. Report non-preserving baselines separately. Require a benefit over the same-host control too before attributing a win to Blood. With no comparable baseline or inconclusive data, make no superiority claim.
