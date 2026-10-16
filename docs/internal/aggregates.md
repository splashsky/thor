# Aggregate types and composite literals

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Aggregate fields, variants, enum values,
composite keys/ranges, and initialization values retain their full syntax and raw
origins. Parsing neither removes declarations nor infers effects, allocation,
layout, enum numbering, initialization order, or liveness. Semantic analysis must
preserve reference-required checking and expose roots, dependencies, effects,
traps, and retention reasons before a default liveness transformation.

## Implemented boundary

Basic struct, union, and enum grammar and typed/bare composite literals share the
existing iterative expression/type workspace. No public owner, allocation site,
import allowance, or hidden grammar mode was added. Publication remains atomic;
measurement and parsing allocate nothing. Trees cross the public immutable syntax
validator, including recovery. Source errors, API failures, remaining grammar
regions, and semantic validation remain separate obligations.

Named struct fields preserve multiple names, optional single-name `using`, type
syntax, and string tags. Defaults are retained with a source error. Union lists
preserve type variants; enum lists preserve their optional base type and cases
with or without explicit values. Typed composite bodies attach to the complete
type before postfix operations; nested element types stop before literal bodies.
Bare literals omit a type child. Keyed elements preserve key/'='/value children,
including numeric indices, ranges, names, and arbitrary map-key expressions.

Every list owns its comma/newline context. Parenthesized outer expressions do not
erase missing commas; grouped element subexpressions establish their own context.
Ranges are enabled locally for composite elements and enum expressions, while
subscripts retain their independent restriction. Struct field types retain type
newline rules. `PAR030` through `PAR035` identify separators/closers, missing
bodies, trailing name commas, defaults, and multiple `using` names. Existing
operand/type findings handle missing children. Recovery never invents tokens.

Record parameters/constraints and unnamed struct fields are covered in
`record-headers.md`; aggregate header tags are covered in `aggregate-tags.md`.
Complex mixed field forms,
type directives, and opaque expressions still hand
off the entire selection as a counted region. Provisional grammar diagnostics are discarded on
handoff, while prior source errors remain set. No node handle or clean storage
artifact can authorize compilation until all grammar and semantic obligations are
resolved. Names, duplicate fields/cases, mixed keyed/positional elements, implicit
allocation policy, bounds, layout, and value validity belong to later stages.

## Evidence

Original tests cover source-ordered layouts, enum bases and implicit values,
type/literal binding, list-local newline/range contexts, explicit source findings,
prior-error propagation, grammar handoff, atomic output capacities, workspace
reuse/destruction, and declaration regions with full-stream/raw origins. Stress
checks use 2,000 nested bare literals, 1,000 nested structs, and 1,024 generated
token streams through both type and value entry points. All allocations remain
explicit and the shared four-allocation lifecycle retains failure-injection tests.

Original corpus fixtures record embedded records/tags, enum/union values, indexed
and range initialization, inferred array lengths, nested literals, evaluation
order, and accepted/rejected newline forms. Negative fixtures bind intended
messages to byte offsets and scalar line/column positions. Dynamic map literals
are rejected by default; the effects fixture explicitly enables file policy.
The installed reference evaluates range initializer values once for each written
range, retains written field order even when layout order differs, and evaluates
map keys/values in written order in these fixtures. Preserve this evidence for
semantic lowering and default DCE instead of deriving an evaluation schedule from
storage layout.

Local reference probes establish fixture behavior; the
[official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
provides primary grammar context. No upstream implementation or fixtures were
copied. This milestone passed 18 component checks, 108 compiler tests, 23 tooling
tests, and 117 reference corpus cases. Raw evidence remains in ignored artifacts.
Reference runs validate fixture expectations, not candidate compatibility. No
compiler CLI or end-to-end candidate compatibility measurement exists.

## Next sequence

Partial literal decoration and its separate grammar/value obligations are covered
in `control-directives.md`.

Procedure signatures and separate counted body regions are covered in
`procedures.md`; basic statement bodies and region consumption are covered in
`bodies.md`; conditional headers are covered in `conditionals.md`.
Loop headers are covered in `loops.md`.
Switch headers and case grammar are covered in `switches.md`.
Label attachment and branch provenance are covered in `labels.md`.
Polymorphic procedure signatures and constraints are covered in `polymorphic-procedures.md`.
Record headers and unnamed fields are covered in `record-headers.md`.
Matrix/bit-set/bit-field syntax is covered in `specialized-types.md`.
Aggregate header tags are covered in `aggregate-tags.md`.
Procedure suffix tags are covered in `procedure-tags.md`.
Procedure parameter prefixes are covered in `parameter-prefixes.md`.
Shared signature names and prefix placement are covered in `shared-names.md`.
Local declaration attributes are covered in `local-attributes.md`.
Extend type directives, complex mixed field forms, attributes, and directives before
claiming full parse success. Then establish owned semantic values, name/type and
file-policy checking, typed IR with default first-class reachability/DCE, and an
explicit target/ABI before direct machine encoding.
