# Blood feasibility: what crosses the boundary?

**Local** means observed with 0.0.19 in the [lab](lab.md). **Source** means documented or read upstream, not executed. **Open** means the prototype must not depend on it yet.

## Compiler and interoperability

| Surface | Evidence | Limit |
| --- | --- | --- |
| C imports | **Local E4:** an `extern service` called a whitelisted C symbol in a manifest-linked Objective-C file. | Foundation/WebKit class lookup only. No callbacks, event delivery or Swift ABI assumption. |
| C exports | **Local E3:** `@export`, generated header, `staticlib` and `cdylib`; both C clients got 42, trap 0. Swift imported that header and linked the archive. | Scalar ABI only. Swift importing C is not Blood importing Swift. |
| Reload images | **Local E3:** emitted `--emit dylib` and a separate `--export-rt` host. [FFI guide](https://github.com/anomalyco/blood/blob/v0.0.22/docs/guide/ffi.md) distinguishes a runtime-sharing image from a self-contained C library. | No load/swap test. Do not unload with live callbacks, foreign threads, allocations or stale function pointers. |
| Native OS calls | **Source:** FFI symbol declarations, selectors, Objective-C blocks, platform-specific link fields, C layout and callbacks. | No direct selector/block probe. Prefer a narrow adapter, generated headers, caller-owned buffers and explicit lengths. Check trap status immediately, not just a zero result. |
| Syntax and metadata | **Local E1:** `blood map --sig probe.greet` returned the public signature; `@command` gave `not_built_yet: construct: malformed`. | A display signature is not a stable schema API. No evidence of a supported custom decorator. |
| Build reuse | **Local E2:** changed and unchanged builds differ substantially. [Performance guide](https://github.com/anomalyco/blood/blob/dev/docs/guide/perf.md) describes an object cache. | No pass-level trace or proof of incremental linking. Repeat on multiple packages, with cache disabled as a control; profile separately from timed runs. |

## Runtime and package model

- **Memory — source.** [Ownership](https://github.com/anomalyco/blood/blob/dev/docs/guide/ownership.md) uses borrowed, exclusive and moved values rather than tracing GC. Views must not outlive storage. Keep Blood strings and allocations on their side of a boundary. The [security policy](https://github.com/anomalyco/blood/blob/v0.0.22/.github/SECURITY.md) explicitly warns that unsafe programs can pass checks. Do not treat ownership as a process sandbox.
- **Concurrency — source.** [Scoped tasks](https://github.com/anomalyco/blood/blob/dev/docs/guide/concurrency.md), joins, cancellation, pools and channels are useful inside a worker. An in-memory channel is not cross-process IPC. Start sequentially; verify a blocked read can be interrupted before depending on cooperative shutdown.
- **IPC — local E1/E2.** A Python parent drove inherited stdio with a live Blood child, including non-ASCII input. No sockets, independent sandbox, WebKit message handling or durable state tested. The reader merged a pair of requests. The [E02](index.md) worker uses a length prefix, handles partial frames and reserves stdout for protocol data.
- **Serialization — local E5.** A derived JSON record accepted a valid string, rejected a number and duplicate field, but **accepted an extra field**. The E02 worker enforces a closed schema by reading each field with `std.json.Cursor` (0.0.22). Test malformed UTF-8, limits and nested values before use.
- **Packages — local + source.** `blood new` generated `package.blood`; [package guide](https://github.com/anomalyco/blood/blob/dev/docs/guide/packages.md) describes workspaces, dependencies, grants and capabilities. The CLI uses a local store. Do not commit stores or trust prebuilt caches. No third-party package installation or resolution test. Pin the compiler and store together for comparisons; do not trigger implicit toolchain downloads.

## Platform assessment

| Platform | What the sources establish | Still needed |
| --- | --- | --- |
| macOS arm64 | [Upstream host matrix](https://github.com/anomalyco/blood#readme) lists Apple Silicon macOS 15+. Native execution verified here. | AppKit main-thread window, WKWebView bridge, cancellation, signing and sandbox behavior. |
| Windows | [Windows guide](https://github.com/anomalyco/blood/blob/dev/docs/windows-bootstrap.md) describes experimental x86-64 tooling, UCRT and DLL emission. [UI manifest](https://github.com/anomalyco/blood/blob/dev/pkg/ui/package.blood) links Win32 libraries through C. | Verify pipes, COM apartment, message pump, WebView2 availability and packaging on Windows. No parity claim. |
| Linux | Upstream lists x86-64 and arm64 hosts; `pkg/ui` has its own Linux graphics path. | Test a specific distro, WebKitGTK ABI, GLib integration and process lifecycle. No Linux build here. |

### Why not build on pkg/ui?

The [toolkit](https://github.com/anomalyco/blood/blob/dev/pkg/ui/README.md) provides retained UI, windows and drawing. Its [macOS shell](https://github.com/anomalyco/blood/blob/v0.0.22/pkg/ui/mac/shell_mac.m) uses NSWindow; its manifest includes Metal. The reviewed surface did not establish a supported WKWebView embedding API. A web target for rendering Blood UI is the opposite direction. Reuse ideas from its platform bridges, not an extra rendering stack. Revisit if a public child-view API and compatible lifecycle are demonstrated.
