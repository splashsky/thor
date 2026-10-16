# File-level `when` selections and file-item composition

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Selections retain every written
branch with source order and provenance. Spelling alone authorizes no branch
pruning, evaluation, retention, or removal.

## Implemented boundary

File outlining now structures `when` selections instead of retaining them as
opaque regions. A `When_Statement` holds the `when` operator, a `Condition`
wrapper, the branch body, and any `else` operator with its alternative in
written order. `else when` chains nest as `When_Statement` alternatives;
a trailing `else` branch attaches its block or `do` body directly. Conditions
stay `Value_Region` children for the ordinary expression entry with ranges
disabled; their literal findings and nested obligations remain independent.
Braced branches hold recursively outlined file items in `Block_Statement`
nodes; `do` branches hold one file item in a `Do_Body` node.

Branch bodies compose imports, attributes, foreign regions, declarations,
and nested selections through one shared file-item rule. Value and import
declarations keep their ordinary outline layouts; attributed declarations
attach through the existing wrapper; foreign headers and blocks stay whole
regions for their dedicated entries; nested selections recurse with the same
rule. An import inside a branch is retained with a `PAR137` finding, since
the reference requires conditional imports to use file suffixes or build
tags. Statements that cannot appear at file scope (`if`, `for`, `switch`,
`return`, `defer`, bare `do`, bare `using`, bare blocks) are retained with
the shared `PAR117` finding, at top level and inside branches alike.
Foreign headers, directives, and unrecognized items stay silent regions
with independent grammar obligations.

Missing conditions and bodies recover with `PAR138` and `PAR139` findings
while retaining the surrounding structure. A `do` body must start on the
same line as its `when` or `else`, reported with the shared `PAR059`
finding. Conditions containing composite literals keep their braces:
each brace at condition level is tried as the branch body in order, and only
a body followed by `else` or the selection end is accepted, so no boundary
is guessed. Newlines are allowed before branch braces and before `else`;
a synthetic separator continues the selection across them. Selections that
cannot be structured (unbalanced delimiters, trailing tokens, nesting
beyond a depth of 512) fall back to whole-selection regions, preserving
prior delimiter findings where the scan already established them.

Ten parser tests cover chains, composite conditions, `do` bodies and their
line rule, newline placement, attribute/foreign/nested composition,
placement findings, missing parts, unbalanced recovery, stray delimiters,
and 100-deep nesting. A driver test composes a selection condition through the
expression entry and a branch initializer through literal decoding, with
independent tree-local IDs and caller-owned buffers. Seven corpus additions
record branch and chain selection at runtime, the accepted `do` form, and
four intended rejections with exact positions.

Name resolution, condition constness, branch selection, checking timing,
initialization, and retention stay deferred to semantic analysis with
explicit provenance. Required checks on every branch remain independent of
which branch the reference would select or emit.

## Evidence

Reference probes establish every boundary: branch and chain selection,
`do` bodies, newline placement before braces and `else`, same-line `do`,
missing conditions and bodies, imports and statements in branches,
attributes on branch declarations, foreign items in branches, and
initializer-free conditions. Local system-compiler probes and the
[official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
provide grammar evidence. No upstream implementation or fixtures were copied.
Reference identity is `dev-2026-10-nightly:84bc3fc`. Verification passes 18
component checks, 389 compiler tests, 25 tooling tests, and 876 reference
cases. Raw evidence stays in ignored artifacts. Candidate compatibility
remains unmeasured; no compiler CLI, semantic checker, or emitter is supplied
here.

## Next sequence

Compose remaining file-level directives, settle expression-statement policy
at file scope, and add driver orchestration for nested grammar regions
across all entry points before publishing a distinct full-unit parse
result. Keep grammar, checking timing, liveness, and observability as
separate, reviewable seams.
