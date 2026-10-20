# Partial constructs and reverse iteration

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Preserve required shape/type/value
checking, return completion, unmatched continuation, generic/selection provenance,
initialization/input effects, iteration/defer order, traps, roots, dependencies,
retention reasons, and address escapes before removing work.

## Implemented boundary

Statement entry retains '#partial' before value/type switches and '#reverse'
before 'for in' loops through `Control_Directive_Statement`. Hash, name, and target
retain source order. `PAR125` reports mismatches, missing/empty/newline attachments;
`PAR126` reports repetition on the same valid target. Checking, label, and attribute
wrappers preserve their roles during target traversal; nested bodies begin distinct
attachments. Foreign placement/item, attribute, and defer constraints still apply.

Labels recognize exact 'name: #partial switch' and 'name: #reverse for' token forms,
as well as the reverse wrapper order. They retain names, colon, directive, and whole
target without binding or guessed branch edges. Plain-name/count/'using'/separator
rules remain intact, and simple-statement headers cannot introduce labels. Other
hash forms after a colon retain explicit opaque or declaration grammar obligations.
Internal statement helpers receive call-only source snapshots for classification;
no public API or persistent borrowed name was introduced.

Value/type entry consumes '#partial' plus a full expression at precedence one.
`Partial_Expression` retains hash/name/operand. Parentheses and repeated partial/
checking-expression wrappers are transparent only for composite-shape checking;
inner findings remain. `PAR127` identifies a non-composite terminal operand.
An ungrouped following operator/selector/index belongs to the operand and can make
it invalid; grouping a completed partial literal permits ordinary postfix/operator
grammar outside the directive. Repeated literal decoration does not receive the
statement-duplicate finding. '#reverse' stays opaque in value context.

All forms share existing iterative scratch, four explicit allocations, sizing
bounds, exact measurement, atomic node/message publication, call-only immutable
borrows, deterministic recovery, cancellation, and allocation-free calls. No owner,
dependency allowance, global policy, implicit context, or host default was added.
Unknown/opaque children discard provisional findings and return a counted whole-
selection obligation while preserving upstream errors. Nested procedure bodies
remain independent counted artifacts rather than inheriting scratch policy.

## Evidence and semantic obligations

Eight parser tests cover directive children, value/type entries, full expression
binding, local newlines, both label placements, permitted/rejected attachments,
repetition through checking/label wrappers, independent scopes, foreign/attribute/
defer constraints, opaque handoffs, prior errors, nested bodies, exact capacities,
and scratch reuse. Panic-allocator calls include 2,000 statement wrappers, 2,000
literal wrappers, and 1,024 generated streams. Every published result crosses
immutable syntax storage validation.

Two driver tests retain separate signature-default/body artifacts, directive and
label roles, authentic raw origins, and decoded digits after source/tree/scratch
cleanup. A malformed numeric initializer remains a separate literal finding after
clean partial-literal grammar. Zero regions cannot authorize semantic success.

Sixty-four original corpus additions comprise twenty-three accepted checks, seven
exact-output runtime cases, and thirty-four intended rejections. Negative
expectations bind intended message, severity, and LF byte/line/column position on
the same diagnostic; full streams remain strict comparison inputs. Runtime cases
preserve omitted enum-array zero values, reversed array order, collection evaluation,
per-iteration defer effects, unmatched value/type switches, labels, and empty loops.

The reference permits partial enum-indexed literals with omitted entries, but
still enforces ordinary positional array counts and '#all_or_none' record fields.
Reverse arrays, slices, and strings are accepted; numeric ranges, maps, and enum
types receive semantic capability errors. Parsing records 'for in' shape without
guessing those capabilities. Required semantic checks can be deferred in unused
generic bodies or skipped in inactive 'when', while invalid shape/repetition is
still rejected there.

A partial enum switch with every enum case written still receives a missing-return
finding if it ends a result-bearing procedure. Do not infer exhaustive control flow
from written coverage or discard unmatched continuation. An empty reverse loop
still receives required static body checks. Compile-time checking, actual loop
execution, and emission reachability remain distinct. Matching runtime output
alone cannot prove dead work was removed.

## Checking semantics

`#reverse` walks its loop with input and body checking intact. Range
headers report `#reverse for is not supported with ranges...` at the
`for` keyword over a clean header only (header findings suppress it
while bindings and the body still walk); classified map iterables
report `#reverse for is not supported for map types...` there;
arrays, slices, and strings iterate unchanged. `#partial` over a
value switch requires an enum tag (other tags report at the tag,
tagless switches at the body open) and otherwise checks like a plain
switch, so case findings still follow the restriction. Partial
literals and missing enum cases need no new machinery: no
exhaustiveness analysis exists, so suppression holds vacuously;
building that analysis (value-switch and enum-array coverage)
belongs to the loops/switches checking box, as does assertion
checking for the type-assert policy. Three semantic tests, six
driver tests, and five corpus regressions pin the restrictions,
their suppression rules, and transparent iteration.

Local probes and the
[official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
provide primary context. No upstream code or fixtures were copied. Verification
passes 18 component packages, 340 compiler tests, 25 tooling tests, and 771 reference
cases. Raw evidence stays ignored. Candidate compatibility remains unmeasured;
this milestone supplies no compiler CLI, semantic checker, reachability analysis,
or direct machine emitter.

## Next sequence

Unroll iteration is covered in `unroll-loops.md`.
Expand call-policy directives, file declaration grammar, and complex
mixed fields before complete compilation-unit authorization. Establish owned
semantic values, explicit checking/input provenance, typed IR with default
first-class reachability/DCE, and a selected target/ABI before machine encoding.
