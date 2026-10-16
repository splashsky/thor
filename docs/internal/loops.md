# Loop statements and iteration headers

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Preserve all loop syntax, required
checking, effects, traps, deferred operations, and counted body obligations.
Semantic roots, dependencies, control-flow edges, and retention reasons must
precede liveness transformation and direct machine emission.

## Implemented boundary

Body grammar now records headerless, condition-only, three-part, and iteration
'for' statements. Iteration can follow a simple initializer and explicit ';'.
Distinct nodes retain condition values and binding/input clauses; written header
separators distinguish absent slots without inventing true conditions. Binding
expressions preserve address markers, names, and source order for semantics.
Braced and single-statement 'do' bodies retain every written statement, including
unreachable-looking operations and nested procedure-body regions.

The shared workspace keeps its four explicit allocations and `2 * capacity + 8`
scratch bounds. Calls remain allocation-free, iterative, deterministic, and
failure-atomic with the same input lifetimes, ownership, cancellation, and API
errors. No new public owner/procedure, dependency allowance, global grammar mode,
or target policy was added. Frame-local context stops header literal suffixes
before bodies and distinguishes 'in' bindings from membership operators. Unary,
binary, conditional, and cast operands inherit that context; groups/calls/
subscripts establish independent value context. Iteration input permits numeric
range operators while retaining subscript range rules.

Three-part headers require explicit semicolons, including empty slots. A written
initializer needs a condition or post statement unless followed by iteration.
Synthetic separators may precede braces but cannot replace header semicolons.
Loop 'do' statements must start on the same source line as 'for', including when
the condition starts later; their child must be non-empty and not a block.
`PAR061` through `PAR065` describe binding/header/condition/body constraints;
inner operands and 'do' reuse existing findings. Recovery preserves storage
invariants without turning malformed syntax into success.

Reverse iteration and its label placement are covered in `control-directives.md`.
Unroll iteration grammar and its distinct checking policy are covered in `unroll-loops.md`.
Other opaque directives, foreign/import forms,
and other opaque productions retain whole-body handoff. Prior errors survive;
provisional nodes/findings are discarded and one grammar obligation remains.
Parsed loop artifacts can retain additional nested procedure-body obligations.
No semantic control flow, scope resolution, iteration typing, post validation,
lowering, liveness, or compiler command is implemented by this milestone.

## Evidence and semantic obligations

Ten parser tests verify source roles, header variants, iteration initializers,
range/binding/address syntax, grouped membership and nested literal contexts,
newlines, 'do' rules, focused recovery, prior errors, nested obligations,
whole-body handoff, output atomicity, and scratch reuse. Stress tests include
2,000 nested iteration blocks, 2,000 'do' loops, 2,000 invalid initializer-only
'do' loops, and 2,048 generated token streams. All published outputs cross
immutable syntax validation under allocation-free parsing checks. A driver test
decodes five loop/header/range literals through authentic raw origins into
independent caller buffers and checks them after source/tree/scratch destruction,
while keeping nested loop roles and a procedure-body region distinct.

Twenty-one original corpus additions include six runtime cases and fifteen
rejections bound to structured diagnostic locations. Runtime cases record header
evaluation, continue/post and break behavior, deferred effects at iteration exit,
numeric exclusive and inclusive bounds, iteration initializers, collection input
evaluation, address bindings, condition membership, and accepted newline forms.
Numeric upper bounds are reevaluated on each loop check in the reference case;
the lower bound is evaluated once. The collection-producing call in its case runs
once. Do not hoist range-bound effects or infer a universal iteration schedule.
Deferred effects run on continue/break before the next post or exit in the case.

Rejections record missing separators, initializer-only headers, statement
conditions, missing/count-invalid bindings, invalid post declarations, 'do' line
and block constraints, missing bodies, initializer scope, iteration shadowing,
and ungrouped 'not_in'. A literal-false loop body still diagnoses missing names.
Binding counts/shadowing, post declaration validity, iterable types, scopes,
branch targets, and effect timing remain semantic obligations rather than parser
inferences. All such checking must precede default reachability/DCE removal.

Installed-reference probes establish fixture expectations; the
[official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
provides primary grammar context. Implementation and fixtures are original.
Verification passes 18 component checks, 165 compiler tests, 23 tooling tests,
and 197 reference cases. Raw evidence stays under ignored artifacts. These are
reference and self-test results; candidate compatibility remains unmeasured.

## Next sequence

Switch headers and case grammar are covered in `switches.md`.
Label attachment and branch roles are covered in `labels.md`.
Polymorphic signatures and constraints are covered in `polymorphic-procedures.md`.
Record headers and unnamed fields are covered in `record-headers.md`.
Matrix/bit-set/bit-field syntax is covered in `specialized-types.md`.
Aggregate header tags are covered in `aggregate-tags.md`.
Procedure suffix tags are covered in `procedure-tags.md`.
Procedure parameter prefixes are covered in `parameter-prefixes.md`.
Shared signature names and prefix placement are covered in `shared-names.md`.
Local declaration attributes are covered in `local-attributes.md`.
Extend type directives, complex mixed fields, file attributes/directives, and file/package policy before full parse success.
Establish owned semantic values, name/type/control-flow checking, typed IR with
default first-class reachability/DCE, and an explicit target/ABI before direct
machine encoding.
