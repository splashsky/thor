# Aggregate header tags and warning publication

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Retain written tags/arguments, warnings,
raw origins, checking provenance, nested grammar regions, and initializer effects.
Required checking, semantic roots/dependencies, layout/nil policy, effects/traps,
and retention reasons must precede removal and machine emission.

## Implemented boundary

Struct/union header tags now have ordered list/entry syntax between parameter
lists and constraints/body. Tag entries retain '#' tokens, written names, and
expression arguments. Names are queried from the borrowed snapshot during the
call; no source string is stored in scratch. Alias spellings remain in the tree.
Private per-frame seen sets track duplicates and the minimum-alignment alias.
Known tags cover struct packing/raw/simple/all-or-none and alignment forms, plus
union alignment/no-nil/shared-nil and invalid 'maybe' spelling.

`PAR086` through `PAR089` report missing/invalid/duplicate/conflicting tags;
`PAR092` reports invalid '#maybe'. `PAR090` and `PAR091` retain warning severity
for missing parentheses and deprecated '#field_align'. The latter's guidance
covers both replacement spelling and grouping. Warnings neither set nor clear
the error flag. Warning capacity is mandatory even for a clean error state;
promotion remains future explicit driver policy, never a grammar side effect.

Top-level tag arguments stop before the next '#' and body suffix braces; unary,
binary, conditional, and cast operands inherit this local boundary. Nested
groups/calls/subscripts establish their own contexts. Newlines between tags
produce a source finding even inside outer grouping; body/constraint newlines
remain allowed. Parameter lists precede tags. Annotation alignment arguments
can remain absent for semantic checking. Nested procedures retain counted body
regions. Opaque nested type/default directives retain whole-selection handoff
with prior errors and no provisional grammar findings.

The same four-allocation workspace, `2 * capacity + 8` scratch bounds, immutable
call-only borrows, exclusive access, iterative allocation-free parsing/measurement,
determinism, cancellation, and failure-atomic publication remain. No public owner/
procedure, dependency allowance, callback, cache, hidden context, or target policy
was added. Header storage is copied into immutable artifacts and survives scratch
reuse/destruction. Syntax does not choose alignment, offsets, representation, or
constant values and does not prune initializer work.

## Evidence and checking obligations

Semantic expression reparsing must accept warnings already emitted during
discharge without emitting them twice. The existing `tag_warning_align`,
`tag_warning_alias`, and `tag_warning_union` corpus cases exercise this path;
command and driver tests additionally cover nine warnings and a later semantic
error. With the reference `dev-2026-10-nightly:84bc3fc` on Windows/amd64,
nine nested `#align 1` warnings complete successfully. The candidate now
also completes with nine warnings at the same starting locations, but warning
text, suggestions, and end columns still differ. The package-directory corpus
comparison remains blocked by the file-only command path.

Body reparsing follows the same warning rule: a warning in a local type must
not suppress a later semantic error. `body_warning_undeclared_reject` pins this
with the reference, and a command test covers nine warnings before the error.

For `#field_align(2)`, `PAR091` now uses the reference wording and a
zero-width name span. `tag_warning_alias` compares byte-exact in single-file
mode. Unparenthesized `#field_align` still lacks the reference's suggestion;
`PAR090` also retains its separate wording, span, and suggestion differences.

Discharge appends and source-orders findings from independently parsed regions.
The `multiple_region_warnings` corpus case pins two warnings in separate
declarations; driver tests also cover mixed warnings/errors and a short message
buffer. Parser capacity failure now closes the discharge gate as a tool failure.

Ten parser tests cover ordered tag/name/argument roles, parameter/constraint/body
boundaries, aliases/families, warning severity/source position/prior errors,
focused recovery, local contexts, nested regions, whole-selection handoff, atomic
output capacities, and workspace reuse. Stress tests use 2,000 nested tagged
records, 2,000 repeated alignment tags, 2,000 deprecated bare tags, and 2,048
generated streams in both expression/type modes. Outputs cross immutable syntax
validation under allocation-free parsing. A driver test renders a warning into
caller bytes while decoding two alignment literals into independent digit
buffers; rendered text and values survive source/artifact/workspace cleanup.

Twenty-five original corpus additions comprise six runtime cases, three successful
warning checks, and sixteen intended rejections. They cover packed/aligned/min/max
layouts, raw unions, all-or-none/simple records, union nil/alignment forms,
parameterized alignment, written initializer order, warning spellings/severity,
duplicates/conflicts/names/newlines, constant arguments, and checking provenance.
Layout evidence belongs to the selected reference host/target, never front-end
host defaults. Initializer calls retain written order despite storage tags.

The reference rejects a bad literal alignment on an unused generic declaration,
yet accepts parameter-dependent alignment there. An unused generic record can
retain a nested invalid alignment and is diagnosed when instantiated. Deprecated
tags also warn on unused declarations. Default reachability/DCE must preserve
required declaration warnings/errors and instance-dependent validation with their
provenance, rather than deriving checking policy from apparent use.

The corpus protocol can bind severity, message, and position to one structured
diagnostic on successful or failed compilation. Two tooling regressions verify
warning success, promotion failure, mismatched severity/position/message, split
diagnostics, and manifest validation. Full raw/normalized stream comparisons and
independently authored expectations remain unchanged.

Installed-reference probes establish behavior; the
[official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
provides primary grammar context. Implementation and fixtures are original.
Verification passes 18 component checks, 235 compiler tests, 25 tooling tests,
and 340 reference cases. Raw evidence remains under ignored artifacts. Candidate
compatibility remains unmeasured; these are self-test and reference results.

## Next sequence

Procedure suffix tags and parameter prefixes are covered in `procedure-tags.md`
and `parameter-prefixes.md`.
Extend file attributes/directives, complex mixed field forms, and
file/package policy before complete parse success. Establish owned semantic values
and explicit name/type/control-flow checking with specialization provenance before
typed IR and default first-class reachability/DCE. Choose and document an explicit
target/ABI before direct machine encoding.
