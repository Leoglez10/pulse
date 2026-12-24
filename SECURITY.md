# Security posture · research only

No supported release or hardened bridge exists. Use synthetic names and isolated test data. Do not supply secrets, load remote pages with native privileges or use Blood's experimental crypto/TLS for real data. See [upstream limitations](https://github.com/anomalyco/blood/blob/v0.0.22/.github/SECURITY.md).

## Trust model for the prototype

Assume hostile page input, including injected scripts and subframes, malformed worker output and local port conflicts. The developer's source tree, build tools and native adapter are trusted. Process separation contains some crashes; a same-user child can still exercise OS privileges. Language effects and FFI grants are not an OS sandbox.

| Boundary | Required behavior before enabling the bridge |
| --- | --- |
| Page → host | Bind to one known WebView, current navigation and main frame. Match exact scheme, host and port from WebKit, never a JS field. Deny redirects, new windows and unexpected navigations. No remote views in M1; future remote views get no handler or capabilities. |
| Development server | Supervise Vite on a fixed loopback address with [strict port handling](https://vite.dev/config/server-options). Abort on conflict or server exit. Never attach to an arbitrary existing server. The port is not authentication. No HTTP or WebSocket command endpoint. |
| Capabilities | Default deny. Only the local prototype window may call `greet`. No shell, file, plugin or arbitrary URL command. Do not infer grants from a method name or a public function. |
| Arguments | Require exactly one string field `name`, 1–128 UTF-8 bytes. Reject invalid encoding, unexpected types, extra keys and duplicate wire keys before lossy decoding. Never accept a client-selected path or worker executable. |
| Transport | Restrict inherited descriptors and environment. Provisional limits: 16 KiB per frame both ways, depth 4, 16 pending calls per view, 2 s per call, bounded diagnostic buffer. Disconnect malformed workers, rate-limit repeated faults and cap restarts. Limit page message size before forwarding; WebKit may already have allocated the page body. |
| Replies | Correlate with the pending call, document and generation. Reject once, invalidate on navigation. Return fixed errors such as `INVALID_ARGUMENT`, `DENIED`, `TIMEOUT`; no stack, path, raw input or native error text. |

**Content policy.** For packaged local assets start from `default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self'; connect-src 'none'; object-src 'none'; base-uri 'none'; frame-src 'none'; form-action 'none'`. Test via response headers. Development may need an explicit HMR socket and per-response nonces for injected modules/styles. Do not ship development exceptions. Verify inline injection and external loads are blocked. [CSP guide](https://developer.mozilla.org/en-US/docs/Web/HTTP/Guides/CSP).

**Filesystem and containment.** No filesystem command in M1. If added later, scope user-selected roots to explicit grants, use descriptor-relative opens, reject traversal and symlink escapes and verify the opened object. Before distribution, test [App Sandbox](https://developer.apple.com/documentation/security/app-sandbox), entitlements, child access, resource exhaustion and signing. Do not advertise isolation until denied operations are tested.

**Reporting.** No private reporting channel has been established here. Do not publish sensitive reproduction material in public issues. Establish and test a private intake route before inviting public use.
