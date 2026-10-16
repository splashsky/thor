# Procedure suffix tags and checking provenance

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Preserve written policy tags, required
diagnostics, generic declaration/instantiation provenance, effects, and traps.
Policy spelling does not authorize skipping semantic checks or removing work.

## Implemented boundary

Procedure signatures now retain ordered `Procedure_Tag_List` and `Procedure_Tag`
nodes after results and any constraints, before the body or '---' marker. Hash and
name tokens remain authentic source records. Recognized suffixes cover optional
boolean/allocator-error results, bounds checking, and type-assertion checking.
No argument grammar, semantic policy flag, implicit result type, or target default
is invented. Parameter prefixes are covered in `parameter-prefixes.md`; statement directives remain separate grammar.

Private frame-local recognition tracks duplicates and opposite checking policies.
`PAR093` through `PAR098` identify missing/unknown/repeated names, conflicts,
invalid '#require_results' spelling, and tags on procedure types. Human guidance
for '#require_results' names the declaration attribute without implementation
history. Optional-result arity/types and mutual optional-tag exclusion remain
semantic checks, as do foreign permission and checking-policy scope.

Tags can follow a completed constraint expression. Hash operand directives still
retain whole-selection handoff, rather than becoming missing operands or tags.
Single-result element and specialization types inherit the suffix boundary.
Ordinary signature tag newlines remain significant, while outer parentheses
permit them before constraints. Newlines after constraints remain significant
even inside outer grouping; grouped constraint operands have their own context.
A newline before a body is allowed. Tags after constraints remain before bodies,
and constraints cannot follow tags.

The existing iterative workspace retains its four explicit allocations, bounded
scratch, immutable call-only borrowed inputs, no retained source views, allocation-
free measurement/publication, and atomic output failure. No public API, component,
dependency allowance, hidden context, semantic cache, or target policy was added.
Body grammar obligations remain independently counted. Opaque nested syntax still
discards provisional findings and preserves prior errors in one whole-selection
region. Existing handoff regressions now contain actual opaque type/default
directives rather than ordinary suffix tags or parameter prefixes.

The driver test associates the original tagged signature with a separately owned
body artifact through source/span/full-stream range, never interchangeable IDs.
Workspace reuse does not implicitly transfer checking policy into body grammar.
Tag origins stay on the signature; body literal digits live in caller storage
after both trees, workspace, and source are released.

## Evidence and checking timing

Nine parser tests cover ordered layouts, every recognized family, invalid names,
duplicates/conflicts/types, nested single-result constructors, local newline and
constraint contexts, inherited errors, whole-selection handoff, atomic buffers,
and workspace reuse. Stress coverage includes 2,000 repeated tags, 2,000 nested
tagged default procedures, and 2,048 generated streams in both entry modes.
Published outputs cross immutable syntax storage validation; parser calls use a
panic allocator in the shared fixture. A separate driver test covers consumption.

Twenty-eight original corpus additions comprise four exact-output runtime cases,
three successful checks, and twenty-one intended rejections. They cover optional
single/multiple results and call effects, allocator-error values, safe checked and
unchecked accesses/assertions, constrained procedures, grouped newlines, foreign
markers, and diagnostic severity/position. LF source offsets are explicit; raw
reference streams remain available and are never normalized to hide differences.

An invalid optional-result arity is rejected on an unused generic signature.
The same invalid nested signature in an unused generic body is accepted, then
rejected when the outer procedure is instantiated. Required declaration checking
and deferred body checking must therefore have explicit provenance before default
reachability/DCE. Runtime fixtures preserve observable calls, but do not prove
trap behavior or emitted-code removal. Future lowering must establish policy scope
and effect/trap semantics before transforming any checked operation.

Local system-compiler probes and the
[official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
provide grammar evidence. No upstream implementation or fixtures were copied.
Verification passes 18 component checks, 245 compiler tests, 25 tooling tests,
and 368 reference cases. Evidence stays under ignored artifacts. Candidate
compatibility remains unmeasured; no compiler CLI or emitter is supplied here.

Statement checking policies and their separate artifact scope are covered in
`checking-directives.md`. Suffix spelling classification is shared; attachment
findings and semantic policy provenance remain distinct.

## Next sequence

Procedure parameter prefixes are covered in `parameter-prefixes.md`.
Shared signature names and prefix placement are covered in `shared-names.md`.
Local declaration attributes are covered in `local-attributes.md`.
Extend file attributes/directives, complex mixed field forms, and
file/package policy before complete parse success. Then establish owned semantic
values, name/type and checking-policy resolution, specialization dependencies,
typed IR with default first-class reachability/DCE, and explicit target/ABI input
before direct encoding. Keep grammar, checking timing, liveness, and observability
as separate, reviewable seams.
