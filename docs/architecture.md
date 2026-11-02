# Architecture

Thor aims to match the selected reference compiler's observable behavior. The
priority is correctness, then measured performance, then observability. See
`docs/compatibility.md` for the comparison contract and `docs/diagnostics.md`
for diagnostics. Neither a passing corpus nor a reference-versus-reference run
establishes complete compatibility.

## Pipeline and ownership

The intended pipeline is:

```text
source -> lexer -> parser -> syntax -> semantic -> lower -> ir
                                                       |
                                target ------------> codegen
                                                       |
                                                   machine
                                                       |
                                                object -> linker
```

The driver composes the stages. `diagnostic` represents findings; `observe`
represents optional events; `platform` supplies injected filesystem and process
services; `identity` carries injected build metadata. Only platform and linker
adapters perform external I/O or launch processes. Frontend and backend stages
must not invoke the reference compiler or another code generator. The backend
emits machine instructions directly, without an assembly pipeline.

Each component's `CONTRACT.md` documents its actual API, lifetimes, ownership,
allocation, failure behavior, and determinism. `config/architecture.json` is the
authoritative dependency allowlist; `python tools/architecture.py` checks it.
Inputs are immutable during a call. Stage-owned artifacts and their handles must
not outlive their owners; no pointer into another stage's mutable storage crosses
a boundary. No universal shared compiler context is assumed across components.

Source snapshots and raw tokens preserve text and trivia. The parser normalizes
tokens, outlines files, and parses regions; syntax stores node and token values.
Grammar, literal decoding, and semantic validity are separate obligations.
The current driver discharges regions and reparses some for checking; that is an
implementation detail, not a desired requirement for future designs. Preserve
diagnostic ordering, source provenance and failure semantics when changing it.

Target layout, operating system, object format, ABI, runtime and library policy
are explicit inputs, not inferred from the compiler host inside a stage. The
command may select a documented host default. The linker resolves symbols and
consumes objects; it is not a compiler or code generator.

## Correctness and liveness

Normal builds must include compiler-owned reachability and dead-code elimination.
Model roots, dependencies, effects and retention reasons explicitly, while
preserving reference-required checking, compile-time evaluation, initialization,
exports, reflection, address escapes, traps and runtime behavior. Linker garbage
collection is not a substitute. Keep analysis, transformation and optional
explanations separate; observations cannot alter program behavior.

## Changing a boundary

Prefer the smallest design that expresses the necessary ownership and correctness
invariants. Do not retain duplicate representations or passes merely to preserve a
seam. When changing a component API, update its contract, consumers, dependency
policy and tests together. Measure performance only with a retained reproducer and
recorded input, build, target, environment and correctness results.

For implementation status and sequencing, see `docs/internal/progress.md` and
`docs/internal/frontend-todos.md`; they are not public API contracts.
