# Roadmap · prove one edit loop

**Phase 0 — evidence collected.** [Local feasibility and limits](docs/research.md). **S1 is done. S2 to S5 have a prototype that has not passed yet**: see the [E02 and E03 results](docs/index.md). An update is sometimes not shown in the window, and the cause is unknown. There is no framework yet. The following is the acceptance specification, not a feature list.

## Research track

Follow the [study register](docs/index.md) alongside the product milestones. E01 measures compiler scaling before the UI. E02 covers S1 and rehearses the worker replacement in S4 with a Python driver. E03 maps to S2–S5. E04–E06 evaluate matching apps, release time and agent workflows only after an end-to-end fixture exists. Preserve the protocol and raw results for each edition.

## M1 · macOS arm64 only

| Step | Build next | Test before advancing |
| --- | --- | --- |
| S1 · worker | Implement one registered Blood `greet` command and a bounded framed pipe codec. | Split header/body across writes, batch requests, use Unicode, reject malformed, extra, duplicate, oversized and unknown inputs. Verify stdout contains frames only. |
| S2 · host | Create one AppKit window and WKWebView on the main thread. Load the supervised React/Vite origin. | Increment a counter to 7. Record native window ID and a document nonce. Deny a wrong port, child frame and external navigation. |
| S3 · bridge | Connect the WebKit reply handler to the supervised child. Render the Blood result. | Calling with Leo displays Hello, Leo. Changing only the Blood literal changes the output after a manual worker swap. No host fallback greeting. Reject stale and unsolicited replies. |
| S4 · reload | Watch Blood sources, stage builds, verify readiness and promote only the latest healthy revision. | Force a syntax error, worker crash, failed handshake and rapid successive edits. No frozen UI, leaked child, double reply or automatic command replay. Failed build retains last good behavior. |
| S5 · observable proof | Trigger a new greeting on promotion without navigating. Measure end to end. | On every successful edit, same window and document, counter still 7, new revision visible. Record cold, no-op, edit and visible timings with raw traces and p95. |

**Stop conditions:** if S1 cannot reject malformed frames safely, do not attach the bridge. If S4 requires reloading the page, investigate watcher scope and navigation before adding APIs. Missing performance goals must be reported rather than hidden with warm-only data.

## After M1, conditional on evidence

- **M2:** compare the same-host language control and four applications using the [benchmark protocol](docs/benchmarks.md). Prototype one generated TS contract and prove that unsupported shapes fail closed.
- **M3:** only after a measured benefit, evaluate CLI scaffolding, a second frontend and one migrated Tauri screen. Validate sandboxing and identify a license and reporting channel before distribution.
- **Later:** assess Windows WebView2/Win32 and Linux WebKitGTK individually. No simultaneous ports, update system, plugin platform, bundled browser or custom visual toolkit in M1.
