# Postfix grammar and local context

Reachability and dead-code elimination are default, first-class compiler
capabilities. Calls, arguments, bases, indices, optional-result control, labels,
and source origins remain explicit syntax for semantic effect/control-flow and
root/dependency analysis. Parsing does not prune calls, skip required checking,
reorder evaluation, or treat an optional-result exit as a liveness decision.

## Implemented boundary

The existing iterative expression parser now records dot/arrow selectors, calls
with positional/named/prefix-spread arguments, index/slice/matrix subscripts,
dereferences, inferred assertions, and optional-result return/break/continue forms.
Argument/subscript wrappers and operator tokens preserve written order and missing
slice-bound positions. New nodes cross the same immutable syntax contract; no
production dependency, public owner, or allocation point was added.

Grammar context is frame-local. Calls reset argument newline handling even inside
outer parentheses; grouped subexpressions and subscripts accept synthetic newlines.
A final newline before a call's ')' is accepted, while a newline between arguments
requires a comma. Subscripts disable range operators locally and restore enclosing
range permission through frame ownership. Implicit selectors require grouping
before postfix use. Optional-result control expressions require grouping before
selection, calls, indexing, dereference, and assertions.

Lists use private temporary links, then publish preorder records by value. Parsing
remains allocation-free after explicit workspace creation and uses no recursive
calls. Tests exercise 2,000 nested calls, 2,000 arguments, malformed selectors,
delimiters, spread/control constraints, and 1,024 deterministic postfix samples.
The existing allocation-failure and atomic-output tests still apply. A driver
composition test decodes numeric leaves inside call arguments through authentic
raw origins and keeps caller-owned digits alive after all syntax/source cleanup.

Original reference fixtures record named argument effects in written order,
variadic calls, index/slice/matrix results, base-before-index effects, arrow calls,
inferred assertions, and return/break/continue behavior. Rejection fixtures cover
commas/newlines, missing selectors/indices, slice ranges, matrix coordinates,
spread ordering (including repeated spread), control parentheses, and implicit
selector suffixes. The installed compiler was probed directly; the
[official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
provides primary grammar context. No upstream code or fixtures were copied.

The postfix milestone passed all 18 component packages, 83 compiler tests, 23 tooling
tests, and 90 reference cases. Raw results remain under ignored `artifacts/` paths.
Reference runs verify fixture expectations; they do not measure a candidate's
compatibility. A compiler CLI and complete grammar/semantic checking remain absent.

## Next sequence

Type constructors, casts, and typed assertions now have explicit syntax; see
`types.md`. Basic aggregates/composites are covered in `aggregates.md`, and procedure
signatures/body obligations in `procedures.md`. Type directives and complex
mixed field forms still retain an explicit counted region for the entire selected
expression. Basic statement bodies/expression lists are covered in `bodies.md`.
Conditional headers are covered in `conditionals.md` and loop headers in
`loops.md`. Switch headers/cases are covered in `switches.md`.
Label attachment and branch provenance are covered in `labels.md`.
Polymorphic signatures and constraints are covered in `polymorphic-procedures.md`.
Record headers and unnamed fields are covered in `record-headers.md`.
Matrix/bit-set/bit-field syntax is covered in `specialized-types.md`.
Aggregate header tags are covered in `aggregate-tags.md`.
Procedure suffix tags are covered in `procedure-tags.md`.
Procedure parameter prefixes are covered in `parameter-prefixes.md`.
Shared signature names and prefix placement are covered in `shared-names.md`.
Local declaration attributes are covered in `local-attributes.md`.
Resolve the remaining type/header forms, attributes/directives, and package
policy before a complete parse-success boundary. Resolve names/types, own semantic values,
and establish typed IR before default first-class reachability/DCE and direct
machine encoding under an explicit target/ABI. Keep source errors, resource/API
failure, recovery, and remaining grammar obligations distinguishable throughout.
