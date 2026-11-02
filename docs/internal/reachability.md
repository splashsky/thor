# Reachability and dead-code elimination

Reachability and DCE are required in normal build modes, not delegated entirely
to the linker. They must preserve reference-required checking and compile-time
evaluation even when no emitted code needs a declaration. Correctness takes
priority over removing work.

The implementation needs explicit roots and dependencies for entry points,
exports, runtime support, initialization/finalization, foreign interfaces,
reflection, specialization, and address escapes. It must conservatively retain
unknown effects, ordered operations, traps, and externally visible behavior.
Target and ABI policy are inputs; syntax or attribute spelling alone cannot
establish a root or waive a check. A deterministic fixed point can identify live
work; IR and emitted artifacts must preserve the corresponding dependencies.
Explanations are optional observations and must not affect the result.

Verify both removal and retention, including recursive cycles, callbacks,
reflection, initialization, foreign libraries, selected and inactive branches,
generics, bounds checking, traps, and defer order. Compare runtime behavior and
diagnostics with the reference, and inspect retained output where runtime output
alone cannot prove removal. Existing topic notes contain the corresponding
reference probes and fixtures; the former detailed plan remains in Git history.

No liveness analysis is implemented yet. Integrate it with checked semantics and
IR as those paths become available; avoid building speculative machinery ahead
of a testable consumer.
