# Switch headers, cases, and branch obligations

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Retain every header, case/default,
binding, statement, raw origin, and counted nested body obligation. Required
checking, roots/dependencies, effects, traps, and validated control flow must
precede removal or direct machine emission, including for literal switch values.

## Implemented boundary

Body grammar now records value/type switches, headerless value switches, value
initializers, and ordered case clauses. Value headers retain explicit initializer,
separator, and switch-value roles. Type switches retain binding expression lists,
'in', and input; they cannot follow a value-switch initializer. Empty leading
initializers are invalid. Header-local brace/membership context distinguishes
binding clauses from grouped membership and nested composite expressions.

Switch bodies retain braces and cases; each case retains its keyword, optional
values, colon, and optional unbraced statement body. Empty cases invent no body or
statement, and absent values with a written colon distinguish default syntax.
Value cases permit ranges and composites. Type cases prohibit top-level range
operators, but keep type-denoting expressions for separate semantic checking.
Every case and statement after an exit remains present. Type spelling, coverage,
branch targets, evaluation, scopes, and liveness are not inferred by parsing.

The shared workspace keeps four explicit allocations and `2 * capacity + 8`
scratch bounds. No owner/public procedure, dependency allowance, hidden global
mode, or target policy was added. Parsing/measurement remain allocation-free,
iterative, deterministic, failure-atomic, and subject to the same source/token
lifetimes, exclusive access, cancellation, and API failure rules. Published
artifacts own independent copied syntax; workspace reuse cannot mutate them.

`PAR066` through `PAR071` report header, binding, colon, body, case-placement,
and closing-brace constraints. Existing findings report initializer separators,
operand/list syntax, and statement terminators. Case boundaries complete malformed
call, aggregate, signature, and block frames while retaining source errors. Empty
missing switch bodies are omitted rather than publishing spans outside their
parent. Rejected case ranges retain invalid tails with source provenance. A
focused union-operand regression also fixes an aggregate recovery loop: a failed
type operand must consume an invalid token or complete a frame, never repeatedly
revisit the same token until diagnostic capacity is exhausted.

Opaque directive, foreign/import, and other productions still hand off
the whole selected body, preserving prior errors and one counted obligation.
Parsed switches can retain multiple nested procedure-body regions across all
written cases. No semantic switch analysis, lowering, compiler CLI, or liveness
transform is implemented by this milestone.

## Evidence and semantic obligations

Twelve parser tests cover source roles, empty/default clauses, headerless and type
switches, initializers, composites/ranges/membership, case/newline policy, focused
recovery, required syntax retention, nested obligations, handoffs, output capacity,
ownership, and workspace reuse. Stress checks include 2,000 nested switches,
2,000 empty cases, 2,000 missing-colon clauses, and 2,048 generated token streams
including nested aggregate/signature/control constructs. All published results
cross immutable syntax validation under allocation-free parsing checks. A driver
test decodes five header/case/body literals into independent buffers, checks them
after artifact/source/scratch release, and retains a nested body obligation.

Twenty-four original corpus additions comprise six runtime cases and eighteen
intended rejections tied to structured diagnostic positions. Runtime cases record
initializer/value and case-expression effects, default placement, case ranges,
composite equality, headerless membership, type binding/input evaluation, case
defers, fallthrough, break/continue within loops, and accepted newlines. A written
default waits for value-case matching even when it occurs first. The reference
case defers execute before entering the next clause on fallthrough; continue
within a switch reaches the enclosing loop, while break leaves the switch.
These cases establish evidence, not a universal evaluation schedule for all types.

Rejections cover malformed headers/cases, empty initializers, separators, binding
counts, type-case ranges, type-switch initializer/fallthrough constraints, case
scope, duplicates/defaults, and unmatched-case checking. An unmatched numeric case
still reports a missing symbol in its body. The final-case fallthrough runtime
case is accepted by the selected reference. Keep these distinctions as semantic
obligations before default reachability/DCE; do not guess from a branch spelling
or skip checking based on a constant header.

Installed-reference probes establish fixture behavior; the
[official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
provides primary grammar context. Implementation and fixtures are original.
Verification passes 18 component checks, 178 compiler tests, 23 tooling tests,
and 221 reference cases. Raw evidence stays under ignored artifacts. These are
self-test and reference results; candidate compatibility remains unmeasured.

## Next sequence

Partial switch directives, label placement, and their distinct return-completion
obligations are covered in `control-directives.md`.

Label attachment and branch provenance are covered in `labels.md`.
Polymorphic signatures and constraints are covered in `polymorphic-procedures.md`.
Record headers and unnamed fields are covered in `record-headers.md`.
Matrix/bit-set/bit-field syntax is covered in `specialized-types.md`.
Aggregate header tags are covered in `aggregate-tags.md`.
Procedure suffix tags are covered in `procedure-tags.md`.
Procedure parameter prefixes are covered in `parameter-prefixes.md`.
Shared signature names and prefix placement are covered in `shared-names.md`.
Local declaration attributes are covered in `local-attributes.md`.
Extend type directives, complex mixed fields,
attributes/directives, and file/package policy before full parse success.
Establish owned semantic values and name/type/control-flow checking before typed
IR with default first-class reachability/DCE. Choose an explicit target/ABI before
direct machine encoding.
