# Label attachment and branch provenance

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Retain definitions, attachments,
alternatives, branch references, nested grammar obligations, and every written
statement. Required checking, roots/dependencies, effects, traps, and validated
branch edges must precede removal, even when labels and branch spellings match.

## Implemented boundary

Body grammar now records labels on blocks, 'if', ordinary/range 'for', and value/
type switches. A declaration retains name and colon, and a labeled-statement
wrapper retains the complete attachment, including alternatives. Definitions and
branch names keep separate spans and raw origins. Local declarations and header
contexts remain distinct; labels are not inferred from every colon or introduced
within simple-statement headers. Partial/reverse label attachment is covered in
`control-directives.md`. Other opaque directive forms retain counted whole-body
handoffs.

Single-expression list scratch is replaced by label-declaration syntax before
publication without discarding expression children. Non-identifier names and
multiple names produce `PAR072`; rejected prefixes/attachments produce `PAR073`.
Recovery retains expressions/lists, prefixes, and rejected attached statements
with source findings. Known control statements that cannot take labels are
recovered explicitly. Blank labels, duplicates, scope, name validity as values,
and branch applicability remain semantic obligations. No name table, target edge,
label lookup, or semantic scope is created by the parser.

The existing four-allocation workspace and `2 * capacity + 8` bounds are
unchanged. No public owner/procedure, allocator, dependency allowance, global
mode, or target policy is added. Measurement/parsing remain allocation-free,
iterative, deterministic, and failure-atomic with the same borrowed input
lifetimes, exclusive scratch access, cancellation, and failure rules. Published
artifacts own their syntax independently of workspace reuse and destruction.

Newlines after ':' preserve attachment, while newlines between the name and ':'
end the preceding statement. A labeled construct requires a statement separator
even when its unlabeled counterpart can be followed directly by a statement.
The parser accepts an already-consumed 'do' child separator and consumes a written
next separator before falling back to that rule. Missing separators reuse
`PAR048`; no empty statement is invented to satisfy the requirement.

Every alternative and nested procedure-body region remains available. Directive/
attribute, foreign/import, and other opaque productions still hand off the whole
selected body, discarding provisional findings and preserving prior errors.
No semantic label resolution, lowering, liveness transform, or compiler CLI is
implemented by this milestone.

## Evidence and semantic obligations

Eleven parser tests cover all six attachment forms, complete 'if' alternatives,
nested labels/branches, optional-result branch names, raw origins, declaration/
header separation, newlines, 'do' terminators, focused recovery, semantic syntax
retention, grammar obligations, atomic output, and workspace reuse. Stress checks
include 2,000 nested labeled blocks, 2,000 labeled 'do' loops, 2,000 invalid-name
labeled loops, and 2,048 generated token streams. All published output crosses
immutable storage validation under allocation-free parsing checks. A driver test
retains name/token queries after source/scratch destruction, checks three decoded
numeric values in independent caller buffers after artifact release, and preserves
a nested procedure-body obligation across a labeled loop.

Twenty-four original corpus additions comprise six runtime cases and eighteen
intended rejections tied to structured diagnostic positions. Runtime cases cover
block/'if'/ordinary/range/value-switch/type-switch exits, nested break/continue,
deferred effects, 'do'/newline separators, and optional-result branch labels.
Rejections establish plain/blank name constraints, multiple names, invalid
attachments/prefixes, missing separators, duplicate labels, forward visibility,
scope/procedure boundaries, use as a value, and continue applicability.

The reference accepts labels on blocks and 'if', in addition to loops/switches.
Block/'if'/switch labels accept break rather than continue; loop labels can be
continue targets. Matching labels do not cross procedure or completed-construct
boundaries, and forward visibility cannot be assumed. The nested duplicate case
also fails, so a future resolver must establish the reference's label namespace
rules explicitly rather than treating each braced block as an independent table.
Default reachability/DCE must preserve these required checks and all deferred
effects before branch retention/removal. Runtime evidence is not permission to
skip checking syntax after an apparent exit or within a literal-false branch.

Installed-reference probes establish fixture behavior; the
[official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
provides primary grammar context. Implementation and fixtures are original.
Verification passes 18 component checks, 190 compiler tests, 23 tooling tests,
and 245 reference cases. Raw evidence stays under ignored artifacts. These are
self-test and reference results; candidate compatibility remains unmeasured.

## Next sequence

Polymorphic procedure signatures and constraints are covered in `polymorphic-procedures.md`.
Record headers and unnamed fields are covered in `record-headers.md`.
Matrix/bit-set/bit-field syntax is covered in `specialized-types.md`.
Aggregate header tags are covered in `aggregate-tags.md`.
Procedure suffix tags are covered in `procedure-tags.md`.
Procedure parameter prefixes are covered in `parameter-prefixes.md`.
Shared signature names and prefix placement are covered in `shared-names.md`.
Local declaration attributes are covered in `local-attributes.md`.
Extend type directives, complex mixed fields, file attributes/directives, and file/package policy
before full parse success. Establish owned semantic values and name/type/control-
flow checking before typed IR with default first-class reachability/DCE. Choose
an explicit target/ABI before direct machine encoding.
