# ADR 0001 · Keep the host alive; replace the Blood worker

**Status:** proposed for the macOS development prototype only · 2026-12-24

The first proof must change a Blood command without rebuilding the window or resetting React. Blood is pre-alpha. [Local experiments](../research.md) show several viable linkage options but only process replacement was exercised repeatedly.

| Criterion | A · linked backend | B · reloadable image | C · restartable worker |
| --- | --- | --- | --- |
| Performance hypothesis | Direct calls, no worker start; relink on edits | Direct calls after load; relocation and runtime compatibility costs | Encoding, copies, scheduling and extra memory; unchanged host stays built |
| Complexity | Smallest first call; lifetime and callback ownership cross ABI | Highest: quiesce, version ABI, migrate state, handle failed loads | Framing, supervision, deadlines, generation routing |
| Stability | Fatal backend faults can end the host | Old callbacks or pointers may target unloaded code | Worker failure need not kill host; requests can still be lost |
| Security | Same privileges and address space | Same, plus trust in loaded code paths | Address-space boundary, not a permission sandbox |
| Portability | Native linkage per target | Loader, signing and library replacement vary by OS | Common wire format; spawn, handles and cleanup still vary |
| Developer experience | Restart normally loses the view | Window survives if reloading is correct | Window stays owned by host; worker state resets by design |

**Propose C.** Accept a second process to make a failed build recoverable without relying on safe unloading. Use a small Swift host for the first adapter, not a second application backend. Keep command behavior and argument rules in Blood. Keep the same boundary in dev and release experiments until measurements justify divergence.

**Rejected shortcuts.** A new worker per request measures startup repeatedly and cannot maintain a session. An HTTP command server is unnecessary for a direct child. A runtime-sharing Blood image is different from reloading a C ABI library; emitting both is not evidence that either unloads safely.

**Revisit** if framing dominates a real workload, memory exceeds the comparison budget, or app sandbox constraints make a child impractical. Profile batching first, then compare A on identical inputs. Reconsider B only after demonstrating bounded memory over repeated swaps, no live pointers across unload, ABI mismatch rejection and rollback. Do not build three production paths now.
