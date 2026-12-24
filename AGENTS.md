# Pulse working agreement

- Write repository documentation, code, comments, commits and issues in English. Communicate with the project owner in Spanish.
- Start at [the phase report](docs/research.md) and [milestone specification](ROADMAP.md). Research is not implementation approval. Keep tested, reported upstream, proposed and unknown behavior separate.
- Use spec-driven changes: state the observable requirement, write a failing case when applicable, implement the smallest slice, verify and record evidence. Capture consequential tradeoffs in [ADRs](docs/adr/0001-worker-boundary.md).
- Consult the local Blood skill and the installed compiler's guides. Record the exact version and store vintage. Never assume upstream syntax works locally. For Blood packages use targeted `blood test`, then `blood check`, `blood lint` and a build for executables. There is no root Blood package yet.
- Keep probes and caches outside the project. Do not install global tools, change system settings, switch toolchains or publish without explicit permission.
- Target macOS arm64 first. Keep business logic in Blood and native glue narrow. Do not add mandatory Rust, a bundled browser or another OS port to the first prototype.
- Apply [security constraints](SECURITY.md). Never use pre-alpha crypto or TLS for real data. Reject unregistered commands and keep untrusted content away from privileged handlers.
- Never infer application performance from compiler-only timings. Preserve raw samples, environment, failures, median and p95.
- Use Conventional Commits without AI attribution or co-author trailers. Follow the owner's separate authorization for Git and remote operations.
