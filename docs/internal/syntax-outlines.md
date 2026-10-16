# Syntax ownership and declaration outlines

Reachability and dead-code elimination are default, first-class compiler
capabilities. Trees preserve all declarations and source provenance, including
conditional and unused bodies. No outlining decision authorizes pruning or skips
reference-required checking; semantic roots, dependencies, effects, and retention
reasons must be represented explicitly downstream.

## Implemented boundary

`syntax.Tree` owns copied normalized tokens and preorder nodes behind an opaque
handle. Creation validates spans, token ranges, root coverage, ancestry, sibling
ordering, and count/allocation bounds. Queries return values and ordered traversal
handles without allocation or exposed slices. An explicit allocator owns four
allocations; failure injection verifies cleanup for reported and silent failures.
Source/raw artifacts stay separate and are retained by their caller when source
bytes, trivia, or raw origins are needed. Node queries themselves do not borrow
those owners. `parser.Input_Token` aliases the syntax vocabulary to avoid a cycle
or duplicated provenance records. The sole new production standard-library
dependency is `syntax` -> `core:mem` for explicit storage ownership.

Parser outlining is a structural pass, not full compilation-unit grammar. It
recognizes package clauses, import aliases/quoted paths, name-list declarations,
type/value separators, and delimiter groups. Attribute attachment and independent
metadata value regions are detailed in `file-attributes.md`. Directives, conditional
and foreign forms remain file regions; expression/type/procedure-body syntax is
retained in token regions. Their contents can still be grammatically invalid even
when `has_errors` is false. There is no complete parse-success result or compiler
CLI. Semantic consumers must not treat the storage handle as a validated AST.

Measurement and publication use disposable caller workspace with iterative
delimiter tracking, no recursion or implicit allocation. Output capacity failures
leave node/message buffers unchanged. Upstream error state is a required input;
recovery can publish useful structure while continuing to prohibit success.
Balanced separators resume later items. Unterminated groups retain the remaining
file as one region; recovery does not invent a full tree for that tail.

Original unit tests cover copy ownership, preorder/range validation, traversal,
all allocation-failure points, buffer atomicity, source-error propagation, later
declaration recovery, 300 nested groups, and 256 repeatable malformed-input samples.
Every parser sample is passed across the public storage seam for validation.
Original corpus fixtures cover accepted declaration forms/raw import aliases and
package/import/declaration/delimiter rejections. These reference observations and
unit checks are not candidate-versus-reference compatibility measurements.

Verification for this milestone passes all 18 component packages, 60 compiler
unit tests, 23 tooling tests, and 67 reference corpus cases. Raw evidence remains
under the ignored `artifacts/` directory; no candidate comparison is possible until
a distinct compiler command exists.

Installed compiler probes determined acceptance/rejection expectations. The
[official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
provides grammar context; no upstream code or fixtures were copied. Component
findings use structured human-first wording. No CLI presentation compatibility
claim or exception to full diagnostic comparison is introduced.

## Next sequence

Operator expression parsing and driver-level caller-owned literal decoding now
consume selected ranges; see `expressions.md`. Postfix/call/index grammar is detailed
in `postfix.md`, basic type/cast/assertion grammar in `types.md`, and basic
aggregate/composite grammar in `aggregates.md`, and procedure signatures/body
obligations in `procedures.md`. Basic statement bodies and expression lists are
covered in `bodies.md`, and conditional headers in `conditionals.md`.
Loop headers are covered in `loops.md`.
Switch headers and case grammar are covered in `switches.md`.
Label attachment and branch provenance are covered in `labels.md`.
Polymorphic signatures and constraints are covered in `polymorphic-procedures.md`.
Record headers and unnamed fields are covered in `record-headers.md`.
Matrix/bit-set/bit-field syntax is covered in `specialized-types.md`.
Aggregate header tags are covered in `aggregate-tags.md`.
Procedure suffix tags are covered in `procedure-tags.md`.
Procedure parameter prefixes are covered in `parameter-prefixes.md`.
Shared signature names and prefix placement are covered in `shared-names.md`.
Local declaration attributes are covered in `local-attributes.md`.
File declaration attribute attachment is covered in `file-attributes.md`.
Foreign header/path grammar and body obligations are covered in `foreign-declarations.md`.
Foreign body placement, declarations and conditional roles are covered in `foreign-bodies.md`.
Type directives are covered in `type-directives.md` and basic query/assertion/input
operands in `basic-directives.md`.
Statement checking policies and value applicability are covered in `checking-directives.md`.
Partial literals/switches and reverse iteration are covered in `control-directives.md`.
Unroll arguments, bindings, and iteration bodies are covered in `unroll-loops.md`.
File-level `when` selections and file-item composition are covered in
`file-when.md`.
Other directives and complex mixed fields still require expansion.
Attach remaining directives, then validate
conditional/foreign forms and file/package policy.
Retain recovered nodes with a separate complete-grammar result before adding
semantic name/type checking. Preserve all syntax until explicit semantic liveness
analysis can prove a removal valid. Establish typed IR roots/dependencies/effects
and a selected target/ABI before direct machine encoding.
