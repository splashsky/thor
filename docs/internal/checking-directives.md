# Checking policies and attachment provenance

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Preserve reference-required checking and
suppression, explicit policy scope, selection/instantiation provenance, initializer/
index effects, defer ordering, traps, roots, dependencies, and address escapes.

## Implemented boundary

'#bounds_check', '#no_bounds_check', '#type_assert', and '#no_type_assert' produce
ordered hash/name/attachment wrappers. `Checking_Statement` retains statement
entry; `Checking_Expression` retains value/type entry even when applicability
findings apply. No wrapper becomes a resolved semantic flag. The private spelling
classifier is shared with procedure suffix tags without combining their scopes.

Statement entry consumes one statement in its enclosing placement context; the
child owns its terminator. Blocks, conditionals, loops, switches, returns, defer,
assignments, and mutable declarations are permitted attachments. Constants, calls,
branch exits, empty statements, newlines, and missing attachments have findings.
Value/type entry consumes the full value expression at precedence one and reports
invalid applicability. Parentheses do not turn a value operand into a statement.

`PAR122` explains invalid attachments, `PAR123` repetition, and `PAR124` opposite
policies on one attachment. Different policy families coexist. A block's nested
statements form independent attachments; opposite policies in nested scopes are
retained for semantic resolution. Written wrappers, including invalid/repeated
ones, remain in source order. Unknown/opaque operands still hand off the entire
selection, discard provisional findings, and preserve prior errors.

Policy target traversal follows label and attribute roles explicitly. Attribute
declaration validation, foreign direct-item restrictions, and invalid defer-target
checking use the same private traversal. No wrapper can turn a return into a valid
defer operand or a call into a permitted foreign declaration. Inherited file
placement still checks the child. Label-before-checking-policy productions retain
their existing opaque obligations; policy-before-label attachments preserve labels.
Partial/reverse control wrappers and their label forms are covered in
`control-directives.md` and participate in the same target traversal.

The existing iterative workspace, four explicit allocations, count bounds,
call-only source borrows, failure-atomic node/message publication, exact sizing,
determinism, cancellation, and allocation-free calls remain intact. No public API,
owner, dependency allowance, host default, or global checking state was added.
Procedure body regions remain separate counted obligations; signature suffix
policy is associated by source/range rather than leaked through scratch reuse.

## Evidence and semantic obligations

Eight parser tests cover all four names and child roles, full expression binding,
permitted/rejected attachments, both conflict orders, repetition through attributes,
independent scopes, labels, foreign placement/items, defer constraints, handoffs,
upstream errors, nested bodies, exact capacities, and workspace reuse. Panic-
allocator calls parse 2,000 repeated policy wrappers, 2,000 nested policy scopes,
and 1,024 generated streams. Every result crosses immutable storage validation.

Two driver tests compose suffix-bearing signatures with independent body artifacts,
retain authentic raw origins and decoded digits after source/tree/scratch cleanup,
and preserve literal findings inside unchecked variable declarations. Grammar
success cannot discharge literal validity or determine effective semantic policy.

Fifty-six original corpus additions comprise twenty-three accepted checks, five
exact-output runtime cases, and twenty-eight intended rejections. Negative
expectations bind intended message, severity, and LF byte/line/column position on
the same diagnostic; complete streams remain strict comparison inputs. Runtime
cases preserve indexing effects, successful type assertions, returns, label scope,
and defer order. No invalid memory access is executed by these fixtures.

The reference rejects invalid applicability, constants, duplicates, and conflicts
inside inactive branches and unused generic procedures. It defers ordinary name/
bound checks in unused generic bodies and suppresses them under inactive 'when'.
An unused ordinary procedure still receives required checks under effective policy.

Disabled bounds checking accepts a constant out-of-range access in an unused
ordinary procedure; enabled checking rejects it. An inner enabled scope restores
the finding, while an inner disabled scope suppresses it. Disabled bounds checking
does not suppress a compile-time assertion. These distinctions require policy
resolution before semantic dependency/effect construction and default DCE, rather
than preserving every possible check or treating unchecked syntax as disposable.
Syntax cannot establish purity, roots, trap behavior, or removal permission.

## Checking semantics

Wrappers walk their attached statement under the resolved policy instead
of ending the walk. The check state carries the effective bounds policy
(default enabled): `#no_bounds_check` sets it around the walk, inner
wrappers resolve innermost-first, and siblings restore theirs, so
statements after a wrapper keep checking. Only bound findings answer
the policy (constant negativity, array limits, slice limits and order);
conversions, target failures, and map keys report regardless, and
disabled bounds still answer types so downstream checking continues.
Blocks walk in a child scope like bare blocks, so their declarations
stay inside; single statements carry their completion. Type-assertion
wrappers walk transparently: assertion checking itself has no
check-time policy observable yet. One semantic test, seven
driver tests, and five corpus regressions pin nesting, siblings,
continuation, single statements, and the conversion boundary.

Local probes and the
[official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
provide primary context. No upstream code or fixtures were copied. Verification
passes 18 component packages, 330 compiler tests, 25 tooling tests, and 707 reference
cases. Raw evidence stays ignored. Candidate compatibility remains unmeasured;
there is no compiler CLI, semantic checker, reachability implementation, or direct
machine emitter supplied by this milestone.

## Next sequence

Partial literals/switches and reverse iteration are covered in `control-directives.md`.
Expand other expression/statement directives, file declaration grammar, and
complex mixed fields before complete compilation-unit authorization. Establish
owned semantic values, explicit checking/input provenance, typed IR with default
first-class reachability/DCE, and a selected target/ABI before machine encoding.
