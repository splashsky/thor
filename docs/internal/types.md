# Type syntax and destination ownership

Reachability and dead-code elimination are default, first-class compiler
capabilities. Type parameters, bounds, cast operands, and assertion destinations
remain explicit syntax with raw/source origins. Parsing does not evaluate bounds,
skip reference-required checking, choose layouts, remove declarations, or decide
effects/traps. Semantic roots/dependencies and retention reasons must remain
explicit before any default liveness transformation or direct machine emission.

## Implemented boundary

`measure_type` and `parse_type` reuse `Expression_Workspace`, `Expression_Error`,
and immutable preorder publication. `Type_Result` separates its node handle from
source-error and remaining-region obligations. Source/range validation, explicit
allocator lifecycle, output sizing/atomicity, and cancellation stay shared. No new
production dependency, owner, allocation site, or global grammar mode was added.
Private type phases participate in the same iterative frame machine.

Grammar covers pointers, multi-pointers, slices, explicit/inferred array bounds,
dynamic arrays/capacities, maps, distinct forms, named/qualified types, and
type-producing calls/grouping. Cast/transmute nodes retain a destination type and
operand with unary binding. Typed assertions retain a parenthesized type argument
and support existing postfix operations/control-parenthesis rules. Numeric and
text spellings remain with the separate literal seam. Type names, constant bounds,
capacity rules, map key validity, actual type identity, bit conversions, and target
layout are semantic work; a parsed node does not prove it denotes a type.

Installed probes established context-sensitive newline behavior: array bounds in
value operands can span lines, annotation bounds need grouping, element types
inherit enclosing newline policy, and assertion/cast destination parentheses have
their own policy even inside outer grouping. Type context permits absent dynamic
capacity after an explicit semicolon and can retain a missing map key for semantic
rejection. Implicit selectors cannot start type productions. No type names or
compiler/version identities are special-cased by spelling.

Tests cover constructor/operand order, pointer conversion binding, typed assertion
and cast precedence, local newline contexts, missing delimiters/types, unchanged
buffers on API/capacity failure, prior-error propagation, and declaration type
regions with full-stream/raw origins. Stress checks use 2,000 pointer constructors,
1,000 nested casts, and 512 mixed-token inputs through both type and value modes.
All results cross the public syntax storage validator, including recovery.

Original corpus cases exercise container values, cast effects/bit patterns, typed
union assertions, accepted newline contexts, empty dynamic capacity, and intended
type/cast/assertion rejections. Reference observations were probed locally; the
[official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
provides primary grammar context. All implementation and fixtures are original.
At this milestone, verification passed 18 component packages, 94 compiler tests, 23 tooling tests,
and 104 reference cases. Raw evidence stays under ignored `artifacts/` paths.

## Next sequence

Basic aggregate bodies and composite literals are covered in `aggregates.md`.
Procedure signatures and counted body regions are covered in `procedures.md`.
Basic statement bodies and expression lists are covered in `bodies.md`.
Conditional statement context is covered in `conditionals.md` and loop headers
in `loops.md`. Switch headers and case grammar are covered in `switches.md`.
Label attachment and branch provenance are covered in `labels.md`.
Polymorphic procedure signatures and constraints are covered in `polymorphic-procedures.md`.
Record headers and unnamed fields are covered in `record-headers.md`.
Matrix/bit-set/bit-field syntax is covered in `specialized-types.md`.
Aggregate header tags are covered in `aggregate-tags.md`.
Procedure suffix tags are covered in `procedure-tags.md`.
Procedure parameter prefixes are covered in `parameter-prefixes.md`.
Shared signature names and prefix placement are covered in `shared-names.md`.
Local declaration attributes are covered in `local-attributes.md`.
Type directives are covered in `type-directives.md`. Complex mixed field forms
and other directives still retain explicit counted grammar obligations.
Expand these and attribute attachment,
file/package policy, and remaining body grammar before complete parse success.
Then establish owned semantic values, name/type checking, typed IR with default
first-class reachability/DCE, and an explicit target/ABI for direct encoding.
No compiler CLI or candidate-versus-reference compatibility measurement exists;
reference corpus runs establish fixture expectations only.
