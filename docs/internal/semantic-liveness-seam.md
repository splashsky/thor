# Semantic/liveness seam proposal

Milestones 3 and 5 share one seam, designed here before either is
implemented, so milestone 5 never becomes a late optimization retrofit.
The seam has three parts: the semantic artifact (what checking publishes),
the dependency evidence liveness consumes, and the validated handoff into
`lower`/IR.

## 1. The semantic artifact

One checked package owns one `semantic.Artifact`: an opaque handle over
allocator-owned tables with artifact-scoped IDs (`Scope_ID`, `Symbol_ID`,
`Type_ID`, `Constant_ID`, `Checked_ID`). Zero is invalid for every ID, IDs
never cross artifacts, and no parser scratch or mutable syntax storage is
retained — names are copied into an artifact text pool and referenced by
offset, so queries stay valid across pool growth and until destroy.

Ordering does the heavy validation lifting. Every reference (scope parent,
symbol scope, symbol type, expression type) must already exist when
recorded: parent and referee IDs are numerically smaller than the
referring entry, exactly like syntax nodes. Cycles are impossible by
construction rather than detected after the fact. Appends fail closed on
allocation failure with the recorded prefix left valid and queryable;
publication re-checks global invariants (ID ranges, kind validity,
pool consistency) and only a published artifact may enter lowering.

## 2. Checking obligations and provenance (milestone 4 fills this in)

Checking never infers retention from spelling, and liveness never suppresses
required diagnostics. The artifact therefore separates three things that
must not collapse into one flag:

- **Checking obligations**: what must still be checked, and when —
  ordinary, generic (declaration versus instantiation), selected versus
  inactive `when` branches, foreign, and explicitly unused declarations.
  Reference timing (eager outline findings versus deferred semantic checks
  established by the corpus work) is preserved as data, not as call order.
- **Provenance**: where each symbol, type, check, and dependency came from —
  source span, import path, instantiation site, selection branch, or
  configuration. Diagnostics, specialization identity, and retention
  explanations all read the same provenance.
- **Liveness evidence** (next section): what keeps code alive, kept
  independent of what requires checking. An unused procedure with a required
  static error keeps its error and loses its body; a generic body checked
  only at instantiation keeps neither until used.

## 3. Dependency evidence for liveness (milestone 5 consumes this)

The artifact exposes, per symbol:

- **Dependencies**: ordered symbol references its body and initializers
  name, with conditional edges gated on `when` selection or generic
  instantiation. Conditions reference provenance, never guessed evaluation.
- **Address escapes**: symbols whose address flows somewhere the analysis
  cannot see stay live conservatively, recorded with the escaping span.
- **Effects**: calls, memory writes, traps, and bounds checks that ordering
  and emission must preserve, distinct from pure values.
- **Root reasons**: entry points, exports, initializers/finalizers, foreign
  links, and reflection targets arrive as queryable values with reasons,
  assembled by the driver from build and target policy — never as global
  flags, and never inferred from spelling by semantic analysis.

The dedicated fixed-point analysis (reachability plan item 3) is a later
component with its own contract; this proposal only obliges the artifact to
carry everything that analysis needs, so the analysis adds no new
semantic queries when it arrives.

## 4. Validated handoff into lower/IR

`lower` (which already depends on semantic and IR) owns the only
semantic-to-IR translation. Its input contract: a published, error-free
artifact plus an explicit retained set (roots plus analysis output, or the
conservative whole-package set before the analysis exists). Its output
contract: IR that validates after every transformation, with types, control
flow, effects, traps, and layout explicit and source-mapped. Static errors
prevent lowering of the erroneous expressions; required checks on removed
branches still ran before removal. No syntax trees or semantic caches cross
into IR — only IDs resolved through the artifact during lowering.

## 5. Sequencing

This turn builds item 1: the artifact, its five ID tables, and publication
validation. Later milestone-3 items add collection/lookup, type identity,
constants, and aggregates without changing these ownership rules; milestone
4 fills obligations and provenance per construct; milestone 5 adds the
analysis and the retained-set handoff. Each step keeps every earlier
invariant green.
