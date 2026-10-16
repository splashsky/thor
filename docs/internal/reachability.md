# Reachability and dead-code elimination

Reachability and dead-code elimination must be default, first-class compiler
capabilities, including debug and minimally optimized builds. This is a design
requirement, not an optional final optimization or a dependency on linker GC.
Correctness comes first, performance second, observability third.

## Planned seams

1. Semantic artifacts expose stable symbols and typed dependency edges. Separate
   reference-required checking/evaluation from emission reachability. Record
   conditional dependencies and specialization provenance without guessed roots.
2. The driver assembles explicit entry/export/runtime/init/fini/foreign/reflection
   roots from build and target policy. Address escapes retain the necessary
   targets conservatively. Root reasons are queryable values, not global flags.
3. A dedicated analysis computes deterministic fixed points over symbol, block,
   and value dependencies, with artifact-scoped IDs and validated input ownership.
   Add its component contract and dependency edges before implementing it.
4. IR describes calls, memory effects, volatile/atomic behavior, traps, control
   flow, and necessary ordering. Transformations remove only proven dead work and
   validate IR after changes. Unknown or externally visible effects remain live.
5. Code generation and object emission consume explicit retained sets. Symbols,
   sections, and relocations preserve dependencies across ABI boundaries. Linker
   garbage collection supplements rather than replaces compiler-owned liveness.
6. Observability explains each root and a path of retention or removal without
   changing the result or polluting normal diagnostics and program output.

## Evidence required

Original minimized fixtures must distinguish dead pure work from live effects,
unused declarations from required static errors, mutually recursive dead cycles
from rooted cycles, and local reachability from exports/callbacks/reflection.
Include initialization order, finalization, foreign calls, address escapes,
conditional compilation, type metadata, traps, and bounds checks. Validate all
normal build modes. Check generated retained symbols or bytes as well as process
behavior; identical runtime output alone cannot prove that dead work was removed.
File-attribute fixtures distinguish retained initializer effects from an unused
file variable whose initializer does not run, and custom metadata whose written
call is neither checked as an ordinary call nor executed as initialization. See
`file-attributes.md`. Explicit policy must determine required checking and
initialization roots; written effects alone cannot decide either obligation.
Foreign fixtures distinguish omission of an unused nonexistent library from
required unused signature/path checks and checks suppressed by inactive 'when'.
See `foreign-declarations.md`. Track symbol-to-library dependencies and checking/
selection provenance independently; a foreign declaration is not an unconditional
link root or permission to ignore errors.
Foreign-body fixtures additionally distinguish eager file placement/attribute
syntax findings from selection-dependent declaration checks and ignored conditional
non-declarations, including an unchecked active call. See `foreign-bodies.md`.
Retain placement and foreign selection provenance before creating checking,
effect, or symbol/library edges; apparent syntax alone cannot decide them.

Type-directive fixtures distinguish constructor checks required even in unused
generic bodies or inactive branches from element checks deferred to instantiation.
See `type-directives.md`. Nested directives can replace inner layout policy;
preserve written order and checking provenance until semantic resolution. Runtime
cases preserve SIMD values, SoA initializer effects, matrix storage order, and
sparse enum-indexed values. Layout syntax alone establishes neither roots nor
permission to remove checks, initialization, traps, or observable storage behavior.

Basic directive fixtures distinguish assertions and missing input checks required
in unused ordinary procedures from checks deferred in unused generic bodies or
skipped in inactive 'when'. Runtime-false branches do not suppress compile-time
assertions. Selected foreign 'when' branches check '#assert', unlike ignored
ordinary calls in the same foreign grammar context. See `basic-directives.md`.
Track input/configuration and source/caller/branch metadata dependencies with
checking provenance; neither filesystem access during compilation nor an assertion
spelling supplies a runtime root or permission to erase required diagnostics.

Checking-policy fixtures distinguish eager applicability/repetition/conflict
findings from reference-required policy effects. Disabled bounds checking accepts
a constant out-of-range access in an unused ordinary procedure, while enabled or
inner re-enabled checking rejects it; these fixtures never execute invalid access.
Disabled bounds checking does not suppress compile-time assertions. Generic and
inactive 'when' checking retain separate timing. See `checking-directives.md`.
Resolve effective nested policy before building dependencies or removing checks;
do not preserve every possible check or remove every written unchecked operation.
Retain initializer/index effects, defer ordering, required errors, and traps under
the selected reference policy. Matching runtime output alone cannot prove DCE.

Control-directive fixtures preserve zero-filled omitted enum-array entries and
unmatched partial-switch continuation. A partial enum switch with every enum case
written still receives the reference's missing-return finding; coverage spelling
cannot authorize an exhaustive control-flow edge. Reverse iteration retains
collection evaluation, value/index order, labels, and per-iteration defer effects.
An empty reverse loop still receives required body checking. See
`control-directives.md`. Numeric-range/map/enum capability checks and partial
literal count/all-or-none rules remain separate from eager shape checks and from
generic/inactive-branch timing. Default liveness must preserve each distinction.

Unroll fixtures distinguish eager argument/binding syntax from specialization-
dependent amount, input, and branch checks. A valid empty constant array still
receives body checking. Named arguments can be skipped under inactive 'when' or
unused generic bodies while empty parentheses and excessive bindings are rejected.
Runtime cases retain one-time array/slice-producing calls, values/indices, Unicode
iteration, count remainders, and per-iteration defer effects. See `unroll-loops.md`.
Keep expansion instances and their input/checking provenance explicit; a static
trip count or unroll spelling is not permission to discard validation or effects.

## Current sequencing

Source, diagnostics, raw lexing, parser input normalization, and exact literal
decoding are present. Selected expression/type and basic statement-body grammar
preserve scopes, exits, defer structure, and source order; see `bodies.md`.
Complete compilation-unit parsing precedes semantics, typed IR, and
a target/backend. Preserve lexical spans, comments, directives, and
all declarations so reachability analysis receives correct provenance. Establish
the analysis seam alongside semantic and IR design before emission work; do not
postpone it to a late performance milestone. There is no working compiler CLI or
reachability implementation yet.
