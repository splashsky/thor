# Call-policy directives and call provenance

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Preserve written call policies,
required diagnostics, generic declaration/instantiation provenance, effects,
and traps. Policy spelling does not authorize skipping semantic checks,
choosing conventions, or removing work.

## Implemented boundary

Statement and value/type grammar now retain `#force_inline`,
`#force_no_inline`, and `#must_tail` through ordered `Call_Policy_Statement`
and `Call_Policy_Expression` nodes. Each wrapper keeps hash `Operator`, policy
`Name`, and attachment in written order with authentic source spans and raw
origins. Statement entry consumes one following statement in the enclosing
placement context; value entry consumes one full precedence-one expression on
the same source line, without inheriting outer newline permission. No argument
grammar, semantic policy flag, convention default, tail-call edge, or inlining
decision is invented.

Attachments must be procedure calls or procedure literals. Grouped, checking,
and partial wrappers are transparent to operand lookup, as is the left spine of
binary, fallback, range, optional-result, dereference, selector, subscript, and
assertion expressions, so trailing operators after a call stay inside the
operand. Stacked directives nest explicitly and keep every written entry;
only the opposite inlining pair conflicts, while repeats and mixed policies
remain ordered syntax. `PAR133` identifies missing, empty, newline, non-call,
or non-literal attachments; `PAR134` identifies the opposite-policy conflict.
Directive spelling never establishes convention validity, tail-call
applicability, purity, roots, or removal permission.

The existing iterative workspace retains its four explicit allocations, bounded
scratch, immutable call-only borrowed inputs, no retained source views,
allocation-free measurement/publication, and atomic output failure. No public
API, component, dependency allowance, hidden context, semantic cache, or target
policy was added. Body grammar obligations remain independently counted. Opaque
operands still discard provisional findings and preserve prior errors in one
whole-selection region. The driver composes call literals through authentic raw
origins into caller-owned buffers that outlive source, tree, and scratch owners.

## Evidence and checking timing

Seven parser tests cover statement/value layouts, grouped and trailing operands,
procedure literals, repeats and mixed stacks, invalid bindings, conflicts,
newline boundaries, inherited errors, whole-selection handoff, atomic buffers,
and workspace reuse. Stress coverage includes 2,000 stacked directives and
2,048 generated streams in both entry modes. Published outputs cross immutable
syntax storage validation. A separate driver test covers literal decoding
independence through call-policy wrappers.

Eleven original corpus additions comprise six successful checks, one runtime
case printing the inlined call result, and four intended rejections. They cover
inline/no-inline calls, tail calls under a matching calling convention, grouped
and trailing operands, repeated directives, bare/newline/non-call attachments,
and the opposite-policy conflict. LF source offsets are explicit; raw reference
streams remain available and are never normalized to hide differences.

Reference probes establish the boundary: same-line binding, procedure
literal/call operands, accepted repeats and mixed policies, the eager opposite
conflict, and deferred convention/signature checks. Local system-compiler
probes and the
[official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
provide grammar evidence. No upstream implementation or fixtures were copied.
Reference identity is `dev-2026-10-nightly:84bc3fc` (binary SHA-256
`140E3801…5753BE49`). Verification passes 18 component checks, 358 compiler
tests, 25 tooling tests, and 853 reference cases. Evidence stays under ignored
artifacts. Candidate compatibility remains unmeasured; no compiler CLI or
emitter is supplied here.

Convention validity, tail-call applicability, and call resolution stay deferred
to semantic checking with explicit declaration/instantiation provenance, as do
effects, traps, roots, and default reachability/DCE decisions.

## Next sequence

Procedure groups (`proc { ... }`) are covered next, then mixed
shared-name/named/unnamed field forms and file-level declaration grammar.
Keep grammar, checking timing, liveness, and observability as separate,
reviewable seams.
