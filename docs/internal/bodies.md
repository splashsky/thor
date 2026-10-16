# Statement bodies and immutable region consumption

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Blocks, declarations, assignments,
returns, branch labels, defer registrations, and every statement after an exit
retain source order and raw provenance. Semantic analysis must preserve required
checking, effects/traps, roots, dependency edges, and retention reasons before
removal. Syntax does not decide execution order or omit unreachable statements.

## Implemented boundary

`measure_body` and `parse_body` consume one exact braced statement-body selection
from a full normalized stream. `Body_Result` separates its body handle, counts,
source findings, and remaining grammar obligations. The same explicit reusable
workspace serves expression, type, and body entry points. Publication remains
atomic, parsing/measurement allocate nothing, cancellation is between calls, and
nesting uses frames rather than the host call stack. The four-allocation lifecycle
and partial-allocation cleanup retain their shared failure-injection tests.

Output has a full-file wrapper, selected `Body_Region`, and parsed block when
present. It forms a distinct immutable syntax artifact. Consumers associate the
original body region with the result by source identity, exact normalized range,
and span; IDs and results from different artifacts cannot be interchanged or
implicitly patched. Nested procedure literals carry their own counted regions.
Discharging an outer region therefore need not finish all grammar work.

Grammar covers nested blocks, explicit empty statements, expression lists,
plain/compound assignments, typed/inferred mutable and constant declarations,
'using' statements/declarations, returns, branch labels, fallthrough, and defer
statements/blocks. Name lists and type/initializer roles remain distinct. Mutable
initializers can retain multi-valued expressions. Written constant counts and
invalid declaration names have source findings; type and assignment/result arity
remain semantic work. Returns permit a trailing comma before a separator or close;
assignment/declaration lists require an operand after each comma. Blocks do not
require an intervening semicolon before the next statement. Newline context stays
local to groups, calls, subscripts, composites, and type annotations.

`PAR045` through `PAR054` identify body delimiters, missing declaration data,
statement separators, expression counts, name/value counts, invalid defer forms,
declaration names, trailing body tokens, and invalid statement starts. Empty,
return, and nested defer operands are syntax errors. Deferred declarations,
unreachable statements, unused expressions, labels, assignability, type rules,
feature policy, and effect scheduling require semantic/driver checking.

Directives and attributed foreign
and import constructs, and other opaque grammar still retain the entire selected
body as one counted region. Whole-selection handoff discards provisional nodes
and findings while preserving prior source errors. No clean result or nonzero body
handle authorizes semantic use without zero regions and separate literal/name/type
validation. Procedure expression parsing continues to retain token-only bodies;
the caller must explicitly consume their statement-context obligations.

## Evidence

Fourteen body tests cover source-ordered layouts, scopes, expression lists, local
declarations, type/initializer roles, returns and branch labels, defer structure,
newline/separator rules, recovery, prior errors, handoff, nested body counts,
atomic publication, input failures, workspace reuse, and full-stream/raw origins.
Stress checks use 2,000 nested blocks, 2,000 assignments, 1,000 nested defer forms,
and 2,048 generated token streams. Every published result crosses public immutable
syntax validation. Two driver tests associate exact body regions with distinct
trees, carry nested obligations forward, and decode caller-owned literal digits
that survive source/tree/workspace release.

Twenty-one original corpus additions exercise scope/shadowing, multi-value
declarations/assignments, evaluation order, deferred value timing, return commas,
newlines, and 'using' scope, plus sixteen rejections tied to intended diagnostic
positions. In these reference traces, assignment indices precede RHS calls and a
compound target index is evaluated once. Deferred reads observe exit-time values,
while the returned value is determined before deferred mutation. An explicit
unreachable-statement rejection records checking that default DCE must preserve.
Do not derive evaluation or checking policy solely from syntax child order.

Local probes establish reference expectations; the
[official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
provides primary grammar context. Implementation and fixtures are original.
This milestone passed 18 component checks, 141 compiler tests, 23 tooling tests,
and 158 reference cases. Raw evidence stays under ignored artifacts. No compiler
CLI or candidate-versus-reference compatibility measurement exists.

## Next sequence

Conditional statements and their header contexts are covered in `conditionals.md`.
Loop headers and body grammar are covered in `loops.md`.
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
Extend type directives, complex mixed fields, file attributes/directives, and
file/package policy before full parse success. Establish owned semantic values,
name/type/control-flow checking, typed IR with default first-class reachability/DCE,
and an explicit target/ABI before direct machine encoding.
