# Vision · keep the UI, change the backend

The test case is a developer who has a Vite frontend and native commands in Tauri. They should be able to keep components, styles and local state while moving business logic to Blood. The cost of replacing plugins, permissions and event calls must be visible, not hidden behind a compatibility claim.

**The proposed experience:** run a dev command, edit a Blood handler, and see its new result in the same window. Invalid code should leave the last working backend available. Neither the UI nor the backend should depend on the other's compiler.

- Start with React and TypeScript. Keep the bridge usable from plain JavaScript; Vue and Svelte are later integration tests.
- Treat Tailwind CSS, shadcn/ui and GSAP as frontend choices, not runtime dependencies. Test WebKit compatibility rather than assuming Chromium behavior.
- Aim for `bun create pulse-app`, `bun pulse dev` and `bun pulse build`. These are design targets, **not runnable commands**. Keep web code under `src/` and the Blood package under `src-pulse/`.
- Prefer OS WebViews and a small platform adapter. No required Rust toolchain, bundled Chromium, new DOM, CSS engine or component library.

Blood is required. If the results do not support a practical advantage after accounting for process startup, memory, validation and tooling, revise the architecture or the claim, not the language. [What counts as evidence](benchmarks.md).
