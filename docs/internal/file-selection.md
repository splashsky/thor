# File and build-tag selection

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Selection records every decision
with source provenance; exclusion authorizes no checking, retention, or
removal on its own.

## Implemented boundary

The driver now selects caller-supplied files against an injected target
configuration through `select_package_files`, without touching the
filesystem. Each `#+build` line holds comma-separated words that OR
together; every line must hold, and files without build lines are selected.
Words prefixed with `!` negate, empty words are skipped, and a line without
words holds. A word holds on equality with the configured operating system
or architecture, except `ignore`, which never holds even negated: the
reference excludes `#+build !ignore` while still including
`ignore, windows`. Unknown words, space-separated words, detached `!`, and
empty tag names are hard errors with word-precise spans; excluded files
vanish silently and non-build tags never select. Misplaced file tags — any
tag outside the leading pre-package position, including inside branches —
are rejected at outline time with `PAR141`, since the reference only allows
tags before the package line.

The recognized word set combines a measured list (operating systems,
architectures, `freestanding`, `ignore`, `js`, `wasi`) with the configured
names, so future targets validate without source changes while genuinely
unknown words keep failing. The measured list reflects the reference
nightly named below and must be re-measured when its vocabulary changes.
Per-file decisions record selection, build-line counts, and the first
failing line, so excluded input keeps its checking obligations visible.
Caller selections, findings, and text all use caller buffers whose
exhaustion fails the composition without hiding findings.

Six driver tests cover configured os/arch selection on both sides,
line combination, negation, emptiness, `ignore` behavior, malformed lines,
non-build tags, and buffer exhaustion with host-independent injected
configs. Two parser tests cover misplaced tags at top level and inside
branches. Seven corpus additions record the reference's malformed tags,
misplaced tags, silent exclusion by `ignore` and `!ignore`, and selection
by an empty build line — all host-independent.

Feature and style policies, search paths, discovery, loading, digests, and
validation remain open package work; semantic checking owns all name,
type, and use decisions with explicit provenance.

## Evidence

Reference probes establish every boundary: os/arch words, comma OR,
multi-line AND, negation, empty lines and tags, `ignore` and `!ignore`,
trailing and doubled commas, space separation, detached `!`, unknown
platforms, tag placement, silent exclusion, and target-driven evaluation
for both axes. Local system-compiler probes and the
[official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
provide grammar evidence. No upstream implementation or fixtures were copied.
Reference identity is `dev-2026-10-nightly:84bc3fc`. Verification passes 18
component checks, 412 compiler tests, 25 tooling tests, and 886 reference
cases. Raw evidence stays in ignored artifacts. Candidate compatibility
remains unmeasured; no compiler CLI, semantic checker, or emitter is supplied
here.

## Next sequence

Route discovery, import resolution, and compile-time file access through
driver-injected platform capabilities with canonical identities, digests,
and deterministic ordering, then validate identity, suffix, metadata, and
target policy before checking. Keep filesystem access behind the platform
seam and lookup separate from it.
