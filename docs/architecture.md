# Prototype architecture

**Status:** a first prototype follows this design in `host/`, `ui/` and `worker/`. [E03](index.md) reports what was tested. The contract experiment at the end is still only proposed.

**One window, one command, one healthy worker at a time.** During replacement, two worker generations may briefly coexist. [ADR 0001](adr/0001-worker-boundary.md) explains the trade.

```text
React counter + greeting             Vite (dev assets and HMR only)
          │ invoke("greet", { name })           │
          ▼                                     │
WKWebView ──────────────────────────────────────┘
          │ WebKit message + asynchronous reply
Swift host: AppKit main thread · navigation / origin / capability gate
          │ serial supervisor off UI thread
          │ inherited stdin / stdout               stderr → bounded diagnostics
          ▼
Blood executable: frame decoder → explicit registry → validate → greet
```

The worker owns application logic, not window handles. The host owns sender identity and lifecycle, not business rules. Bun is a potential development driver, not a required shipped backend. No plugin API, cross-platform interface hierarchy or public SDK until there is a second concrete use case.

## One request, end to end

1. Load only the supervised Vite origin. Keep the backend directory outside Vite's reload graph. Use a [WebKit reply handler](https://developer.apple.com/documentation/webkit/wkscriptmessagehandlerwithreply); validate the actual WebView, main frame and [security origin](https://developer.apple.com/documentation/webkit/wkframeinfo/securityorigin). The host tests exercise these APIs in a live page.
2. The host assigns an opaque string ID and binds it to the current document and worker generation. Never trust IDs, permissions or identity supplied by page code. Enforce [limits](https://github.com/Leoglez10/pulse/blob/main/SECURITY.md) on both boundaries.
3. Exchange one UTF-8 JSON object per **four-byte unsigned big-endian length** plus body. Read exactly the header, check size before allocating, accumulate partial data, process consecutive frames and handle short writes. Reject truncation; never infer boundaries from reads. No logs on stdout.
4. The worker checks protocol version, explicit command and closed argument schema, then calls Blood. Return data or a stable error, never generated JavaScript. The host verifies response shape and pending ID, resolves once on the main thread and drops stale replies.

Example worker wire bodies, not a released protocol:

```json
{"v":1,"id":"7:1","command":"greet","args":{"name":"Leo"}}
```

```json
{"v":1,"id":"7:1","ok":true,"value":"Hello, Leo"}
```

## Replace without navigating

- Serialize watcher notifications; coalesce rapid edits. Build the latest revision to a unique private path. Ignore generated files, stores and outputs. Do not rebuild the host. Discard superseded candidates even if they finish last.
- Start the candidate with fresh pipes. Require a versioned ready frame, contract match and bounded health check **before** redirecting calls. A compile error, timeout or bad handshake leaves the old child active. Keep diagnostics separate from the page.
- Commit the routing change on one serial queue. Drain old requests to their deadline or reject once with `BACKEND_RESTARTED`; never replay side effects. Close pipes, terminate on deadline, reap the old child. On host exit, clean up both. Bound crash retries.
- Send a host-owned development notification after promotion. React calls the pure greeting again; do not navigate, remount the root or replay arbitrary commands. Worker memory is disposable. Preserve and assert the local counter, document ID and window identity. An incompatible schema requires explicit client regeneration, not a silent switch.

## Contract experiment

The local compiler accepted this body and exposed its signature via `blood map --sig probe.greet`:

```blood
pub fn greet(name: str) -> str {
    "Hello, $name"
}
```

First register only `greet`. Prototype an allowlisted extractor against the pinned compiler; support only named string parameters and a string result, fail closed on unknown shapes. Generate the TS command map, runtime field checks and a schema revision from one input. Compare generated fixtures in tests. If signature output lacks stable structure, use a small explicit schema to generate both sides and compile-check the Blood adapter; do not parse arbitrary Blood source with regex.

Target type, **not available today**:

```ts
type Commands = { greet: { args: { name: string }; result: string } };
declare function invoke<K extends keyof Commands>(
  command: K, args: Commands[K]["args"]
): Promise<Commands[K]["result"]>;
```

Test missing and extra keys in literal calls, wrong types and unknown commands, then send invalid data from plain JS. TypeScript is not a runtime authority. Keep the protocol independent of React.
