# Repository rules

Read this file, `docs/architecture.md`, `docs/diagnostics.md`, and the contract
of each affected component before changing compiler code.

## Order of decisions

1. Correctness: preserve the reference compiler's observable behavior for the
   selected compiler, target, libraries, flags, and environment.
2. Performance: optimize only after correctness is demonstrated; measure the
   relevant workload and retain the reproducer.
3. Observability: make behavior explainable without changing program behavior.

Never trade correctness for speed or tracing convenience. Never infer complete
compatibility from the corpus or from a reference-versus-reference run.
Prefer general semantic rules over special cases. Remove duplicate passes and
ceremony when their ownership and observable behavior can be preserved; do not
add abstractions, exhaustive planning, or tests that repeat the same obligation.

## Strict seams

- Every component has one responsibility, an explicit public contract, and an
  allowlist in `config/architecture.json`. No new package without both.
- All imports, including standard-library imports, must be declared. No cycles,
  relative-import bypasses, grouped/conditional import bypasses, or unowned files.
- Depend on another component's documented public values and procedures only.
  Mark implementation declarations package-private. Never expose internal
  storage, mutable globals, arenas, caches, or concrete implementation types.
  Test entry procedures retain the visibility required by the test protocol;
  test helpers remain package-private and are not component public APIs.
- Specify units, valid ranges, lifetimes, ownership, allocation, cancellation,
  failure behavior, and determinism at every seam. A contract change includes
  its consumers, tests, and documentation in the same change.
- Each stage owns its output. It borrows read-only input only for the duration
  stated in its contract. Use handles across stages; do not retain pointers into
  another stage's mutable state. No hidden shared context.
- The driver composes stages. Only platform/linker adapters perform external
  I/O or launch processes. Inject these capabilities. Front-end and backend
  components never invoke the reference compiler, an assembler, or another code
  generator. The backend emits machine instructions directly.
- The linker may consume object files and resolve symbols. It must not become
  a disguised compiler, code generator, or assembly pipeline.
- Target layouts and calling conventions are explicit input, never inferred
  from the compiler host. No architecture-specific policy in the front end.
- Optimizations preserve the semantics of the typed IR. Debug/tracing facilities
  observe immutable events and do not control language behavior.
- Reachability and dead-code elimination are default, first-class capabilities
  in all normal build modes. Model roots, dependencies, effects, and retention
  reasons explicitly; do not defer all liveness to a linker or optimization flag.
  Preserve reference-required checking, diagnostics, compile-time evaluation,
  initialization, exports, reflection, address escapes, traps, and runtime effects.

## User-visible behavior

- Errors, warnings, and information are written for people. State what happened,
  point to the relevant source, and give an actionable correction where known.
  Structured diagnostics and terminal rendering are separate contracts.
- Preserve diagnostic severity, relevant locations, ordering, and failure
  semantics. Do not silently weaken diagnostic comparison; intentional wording
  differences need a documented compatibility decision and focused tests.
- Language identity, compiler identity, source suffixes, and versions come from
  configuration or injected build/reference metadata. Do not duplicate literals
  in source, scripts, diagnostic prose, or command construction. Protocol tokens
  and language syntax in fixtures are semantic data, not product branding.
- Never embed implementation status, roadmaps, placeholders, feature progress,
  or unsupported-yet wording in executable code, tests, public messages, or
  comments. Record implementation progress only under `docs/internal/`.
- Do not publish guessed versions. Record the reference's actual version output
  and binary digest with test results; derive candidate versions from build data.

## Verification and changes

- Run `python tools/check.py` for every change. It checks architecture policy,
  tooling tests, and all component packages with the configured compiler.
- Run `python tools/corpus.py reference` when changing fixtures or protocols.
- Run `python tools/corpus.py compare --candidate <executable>` when changing
  language behavior. Always use a distinct candidate in a compliance run.
- Every behavior fix includes a minimal corpus regression. Rejected programs
  must fail for the intended reason; crashes and timeouts never count as valid
  rejection. No silent skips, xfails, or automatic baseline updates.
- Keep runtime stdout/stderr and exit status exact. Normalize only the documented
  machine-specific diagnostic paths. Keep raw evidence alongside comparisons.
- Keep generated binaries, machine-specific paths, and results out of Git.
  Do not vendor upstream code or fixtures without license/provenance review.
- Do not introduce dependencies or broaden component allowlists as incidental
  cleanup. Explain the need in the affected contract and review the seam.
