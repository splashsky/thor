# Full-unit grammar discharge and authorization

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Discharge retains every region,
finding, and literal with source provenance; structure alone authorizes no
checking, selection, retention, or removal.

## Implemented boundary

The driver now discharges a whole outlined file through `discharge_unit`.
Every region obligation walks to its grammar entry: values and conditions
through the expression entry without range permission, types through the
type entry, procedure bodies through the body entry, foreign headers and
bodies through their entries with explicit file placement, and constrained
attribute groups through their dedicated entry. Nested obligations exposed
by each parsed artifact join an explicit caller-bounded worklist, so bodies
inside values, values inside bodies, and foreign bodies behind headers all
discharge across independent artifacts with artifact-local IDs. Structural
echoes of just-discharged ranges are recognized, never re-discharged.

Import paths are skipped as package policy rather than grammar; directives,
statements, and unrecognized regions stay opaque and keep the gate closed.
Literal leaves in every parsed artifact decode through authentic raw
origins into caller digit and text pools, proving decodability while the
semantic layer keeps ownership of values. Exhausting any caller buffer
(outcomes, worklist, pools) fails the gate without hiding collected
findings. The result carries found, discharged, opaque, and skipped counts,
decoded literals and value errors, aggregated diagnostics, error state,
capacity exhaustion, and a `complete` flag. Semantic input requires a
complete unit with no errors; a clean outline with an opaque remainder and
a recovered tree both fail, for different recorded reasons.

Seven driver tests cover clean units with nested bodies and literals,
recovered trees, opaque statements, foreign/attribute/selection
composition, decode-time value errors, import-path skipping, and caller
buffer exhaustion. No corpus changes were needed: the gate exercises our
own composition machinery, while reference behavior for every construct it
touches already has corpus cover.

Name resolution, type checking, selection, initialization, roots, and
retention remain untouched downstream obligations. The gate proves grammar
and decodability only; it authorizes no semantic success.

## Evidence

Reference probes establish range-free value grammar and the remaining
placement rules used by the dispatch table. Local system-compiler probes
and the
[official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
provide grammar evidence. No upstream implementation or fixtures were copied.
Reference identity is `dev-2026-10-nightly:84bc3fc`. Verification passes 18
component checks, 396 compiler tests, 25 tooling tests, and 876 reference
cases. Raw evidence stays in ignored artifacts. Candidate compatibility
remains unmeasured; no compiler CLI, semantic checker, or emitter is supplied
here.

## Next sequence

Compose the remaining file-level directives, settle expression-statement
policy at file scope, and define owned package inputs with deterministic
file selection, import collection, and external-input provenance before
semantic checking. Keep grammar, checking timing, liveness, and
observability as separate, reviewable seams.
