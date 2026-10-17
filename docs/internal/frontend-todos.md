# Frontend remaining work

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Required checking and compile-time
evaluation are separate from emission reachability. Preserve explicit roots,
dependencies, checking/selection/instantiation provenance, address escapes,
initialization, observable effects, and traps throughout this work.

Correctness is first, performance second, observability third.

## Scope and starting point

This checklist covers source selection through semantic checking and the validated
typed IR handoff. Machine instruction encoding, register allocation, object
writing, and linking are separate backend work. Target descriptions and ABI/layout
queries are shared contracts that the frontend must consume explicitly.

At checkpoint `5bf8e34`, source ownership, structured diagnostics, raw lexing,
normalization, exact literal decoding, immutable syntax storage, and substantial
expression/type/body grammar exist. File parsing is still outlining, with counted
grammar obligations. Semantic, lowering, and IR contracts do not constitute a
working checker or compiler command. Candidate compatibility remains unmeasured.
See [progress](progress.md), [syntax coverage](syntax-outlines.md), and the
[reachability plan](reachability.md) for evidence and historical milestones.

Unchecked items below are work to finish, including audits needed to establish
coverage. Syntax already recorded in the milestone notes needs integration and
semantic validation rather than wholesale reimplementation.

## Order and completion gates

| Milestone | Result required before closing it |
| --- | --- |
| 1. Complete grammar | Full-unit parsing explicitly discharges every required grammar/literal obligation; recovery never authorizes success. |
| 2. Package inputs | Deterministic selected files, imports, configuration, and external-input provenance cross owned seams. |
| 3. Semantic foundation | Owned scopes, symbols, types, constants, and checking obligations support independently testable resolution. |
| 4. Language checking | Expressions, declarations, procedures, statements, directives, and specialization match reference evidence. |
| 5. Liveness and IR handoff | Validated typed IR carries effects, roots, dependencies, and required checking provenance for default DCE. |
| 6. Frontend command and coverage | A distinct candidate check path exercises the integrated frontend and reports human-first diagnostics. |

Implement small complete paths through these milestones, expanding from minimal
packages to the full language. Design the semantic/liveness seam together before
implementing semantics; milestone 5 must not become a late optimization retrofit.
Start check-only driver integration once a minimal checked package exists, then
extend it with each semantic addition.

## 1. Finish grammar and full-unit authorization

- [x] Parse call-policy directives (`#force_inline`, `#force_no_inline`,
  `#must_tail`). Probe binding, attachment, combinations, newline boundaries,
  recovery, and eager versus deferred checking before defining node roles.
  Done in `call-policies.md`: ordered statement/value wrappers, same-line
  call/literal binding, accepted repeats and mixes, eager `PAR133`/`PAR134`
  findings, deferred convention/tail-call checking, driver literal composition,
  and eleven corpus regressions.
- [x] Parse procedure groups (`proc { ... }`) and their allowed entries and
  constraints, retaining source order for later overload resolution.
  Done in `procedure-groups.md`: ordered `Procedure_Group` nodes, same-line
  braces, identifier/selector entries, strict comma policy, eager
  `PAR135`/`PAR136` findings, deferred membership/duplicate checking, driver
  provenance, and nine corpus regressions.
- [x] Complete mixed shared-name/named/unnamed field, parameter, result, type,
  and default-value forms. Resolve the whole-group attribute handoffs caused by
  ambiguous commas or constraints without guessing declaration boundaries.
  Done in `attribute-groups.md`: audited names-first mixtures with lockdown
  tests and corpus regressions, plus a dedicated attribute-group entry that
  parses where-constrained groups into entries and values with grammar-decided
  comma ownership.
- [ ] Complete file-level declaration grammar, including conditional declarations
  and composition of imports, attributes, foreign regions, and directives. Reuse
  existing expression/type/body entries with explicit placement context.
- [ ] Inventory every remaining keyword/directive/production against reference
  probes. Include inline assembly syntax and its target-validation boundary;
  parsing it must not introduce an external assembler pipeline. Track each opaque
  handoff and distinguish valid syntax from intended rejection.
- [ ] Audit lexical, literal, and separator edge cases exposed by complete grammar:
  malformed encoding, comments/tags, continuations, line-sensitive attachment,
  delimiters, and configured syntax/style restrictions. Add minimized regressions
  for gaps rather than replacing the existing foundations.
- [x] Add driver orchestration for nested grammar regions across all entry points.
  Associate independent artifacts by source and full-stream range; retain raw
  origins, independent literal storage, findings, and unresolved obligations.
  Done in `full-unit.md`: `discharge_unit` walks outline and nested artifact
  regions through values, types, bodies, foreign headers and bodies, and
  constrained attribute groups with a caller-bounded worklist, per-region
  outcomes, and literal decoding into caller pools.
- [x] Publish a distinct full-unit parse result. Require all applicable regions
  discharged, all literal findings accounted for, and no source errors before
  permitting semantic input. Test clean outlines, recovered trees, and nonzero
  node handles that must still fail this gate.
  Done in `full-unit.md`: the `Unit_Result` completeness and error flags gate
  semantic input, with driver tests pinning clean, recovered, opaque,
  value-error, import-skipping, and capacity-exhaustion shapes.

## 2. Establish package and external-input composition

- [x] Define owned package/module inputs and IDs, source ordering, import
  collections/search paths, aliases, visibility, duplicate imports, and cycle
  behavior from reference evidence. Keep lookup separate from filesystem access.
  Done in `package-inputs.md`: `assemble_package` collects per-directory
  clauses, decoded imports, and lexical edges with deterministic ordering,
  certain-collision duplicate findings, and per-file cycle reports, without
  filesystem access. Done in `search-paths.md`: `resolve_imports` anchors
  relative and collection spellings at canonical bases with lexical
  dot-cleaning, reference-probed failure rules, and last-segment default
  names. Visibility is a Milestone 4 selector obligation, not resolution.
  File selection, build tags, discovery, and loading are done in the items
  below; feature/style policies beyond build tags stay open.
- [x] Implement file/build-tag selection and configured feature/style policies.
  Record why each file/declaration is selected and which checking obligations
  remain for excluded or inactive input; do not infer this from runtime liveness.
  Done in `file-selection.md`: `select_package_files` evaluates `#+build`
  lines with comma-OR and lines-AND semantics against injected os/arch,
  records per-file decisions with failing lines, and fails malformed tags
  closed. Feature/style policies stay open; configured selection covers
  build constraints only.
- [x] Route source discovery, import resolution, and compile-time file access
  through driver-injected platform capabilities. Record canonical identities,
  contents/digests, configuration, and deterministic ordering as dependencies.
  Done in `source-discovery.md`: `discover_sources` lists, canonicalizes,
  reads, and digests one package directory through the injected `File_System`
  into caller buffers with deterministic identity order, skip counts,
  truncation, and platform-failure evidence. Lookup stays pure inside
  `assemble_package`. Search paths, external targets, and compile-time reads
  outside the discovered set stay downstream.
- [x] Validate injected identity, source suffix, compiler/library metadata, and
  complete target/ABI/runtime policy before checking. Define source, configuration,
  I/O, cancellation, and internal failures separately, with deterministic cleanup.
  Done in `request-validation.md`: `validate_request` checks names, suffix,
  target completeness, and input usability under distinct codes with
  configuration precedence and a shared five-class failure taxonomy.
  Library metadata and runtime policy ride with the target description;
  allocation-free validation makes cleanup trivially deterministic.

## 3. Build the semantic artifact and name/type foundation

Follow the [semantic contract](../../src/semantic/CONTRACT.md). Extend its small
vocabulary only when ownership, consumers, and failure behavior can be tested.

- [x] Define immutable owned semantic artifacts with artifact-scoped symbol,
  scope, type, constant, and checked-expression IDs. Specify allocation, queries,
  lifetimes, invalid IDs, partial failure, and publication validation; retain no
  borrowed parser scratch or mutable syntax storage.
  Done in `semantic-liveness-seam.md` (seam proposal) and
  `src/semantic/artifact.odin`: opaque allocator-owned tables, offset-based
  name pooling, exist-before-reference ordering, fail-closed appends, and
  sealing publication validation, with ten focused tests.
- [x] Define explicit checking obligations and provenance for ordinary, generic,
  instantiated, selected/inactive, foreign, and unused declarations. Preserve
  reference checking timing and diagnostic order independently of emitted roots.
  Done in `src/semantic/obligation.odin`: ordered obligations with inline
  provenance and a referenced flag that never gates checking, validated at
  publish, with five focused tests. Unused declarations are obligations with
  referenced=false, not a separate kind.
- [x] Implement declaration collection and name lookup: package/local scopes,
  forward references, shadowing, duplicate names, blank identifiers, import
  visibility, `using`, selectors, and illegal declaration/dependency cycles.
  Done in `name-lookup.md` and `src/semantic/lookup.odin`: scope-chain
  lookup with shadowing and order independence, `using` edges with
  earlier-target ordering and foreign-private filtering, and `validate_names`
  reporting SEM001/SEM002/SEM003 with previous-location labels, with eight
  focused tests. Selector visibility and value dependency cycles belong to
  checking; transitive `using` stays open.
- [x] Implement semantic type identity and construction: built-in types, aliases,
  distinct types, pointers, collections, aggregates, procedure types, and recursive
  types. Keep target representation queries behind the explicit target contract.
  Done in `type-identity.md` and `src/semantic/types.odin`: builtins,
  aliases, distinct bindings, pointers, slices, arrays, and maps with
  canonical identity and structural equality, plus nominal aggregates over
  member scopes and procedure signatures with opaque conventions. Enums,
  bit sets, and assignability belong to constants, aggregate checking,
  and language checking.
- [x] Implement exact constants and contextual untyped-value conversion, including
  precision, rounding, overflow, shifts, division, comparisons, and diagnostics.
  Compose decoded literal values through the driver or a reviewed seam extension;
  do not duplicate decoding or use host arithmetic as language policy.
  Done in `exact-constants.md` and `src/semantic/constant.odin`: canonical
  text values with bigint scratch arithmetic, reference-probed division,
  modulo, shift, comparison, and conversion rules, plus truncation rendering
  and bit-pattern storage, with eight focused tests. Conversion diagnostics
  assemble at checking time; imaginary, string, and address constants stay
  open.
- [x] Implement aggregate/member checking, dimensions/counts, enum values,
  bit-set/bit-field rules, layout/alignment tags, and specialized storage policies.
  Test target-dependent results without inferring the compiler host's layout.
  Done in `aggregate-checking.md` and `src/semantic/aggregate.odin`: enum
  sequencing with base conversion (`SEM004`), blank-symbol union variants
  with duplicate (`SEM005`) and `#shared_nil` (`SEM006`) checking, bit-set
  widths with relative storage and capped default backing, tag policy
  validation (`SEM007`), split array-count errors (`SEM008`), and pure
  layout queries over explicit primitive extents. Thirteen aggregate tests;
  semantic suite 50/50. SIMD/SOA vectors, slice/map runtime layouts, and
  non-pointer nilables stay open for language checking and lowering.

## 4. Complete language checking and compile-time evaluation

Operator slice done in `operator-checking.md` and
`src/semantic/operator.odin`: binary/unary checking with exact folding,
reference-probed boolean routing, conversion diagnostics, typed-float
overflow to signed infinity, and `SEM009`/`SEM010` violations with
documented wording deltas. String slice done: raw-byte constants,
concatenation, byte-wise comparison folding, and string unification
with quoted value rendering. Twenty-two operator tests; semantic suite
71/71. Selection slice done in `select-checking.md` and
`src/semantic/select.odin`: struct fields with one-level dereference
and `using` promotion plus external privacy, and indexing over arrays,
slices, strings, pointers to arrays, and maps with constant bounds and
key conversion (`SEM011`/`SEM012`). Six selection tests; semantic suite
77/77. Slice-expression slice done: optional bounds with index
conversion, inclusive limits, per-bound diagnostics, order checking,
and constant string folding. Eight selection tests; semantic suite
79/79. Cast/transmute slice done in `cast-checking.md` and
`src/semantic/cast.odin`: domain conversion with constant folding,
representability errors, uintptr routing, and size-checked transmutes
(`SEM013`/`SEM014`). Five cast tests; semantic suite 84/84. Call
slice done in `call-checking.md` and `src/semantic/call.odin`:
positional/named matching with exact counts, typed-exact and
untyped-convertible arguments with scoring, parameter defaults,
silent group trials with rollback, unique-best resolution, and
`SEM015` violations with documented wording deltas. Twelve call
tests; semantic suite 96/96. Declaration/assignment slice done in
`declare-checking.md` and `src/semantic/declare.odin`: arity with
expanded follow-ups, default inference, zero initialization,
constant requirements, plain conversion, compound validity with
shared shift and string rules, and `SEM016` violations. Twelve
declaration tests; semantic suite 108/108. Signature slice done in
`signature-checking.md` and `src/semantic/sig.odin`: bare and
compound defaults with conversion, default inference, symmetric
result defaults, and `SEM017` violations. Six signature tests;
semantic suite 114/114. Swizzle slice done in `select.odin`: array
`x`/`y`/`z`/`w` and `r`/`g`/`b`/`a` letters bounded by length with
element or fresh-array results under `SEM011`. Three swizzle tests;
semantic suite 117/117. Return slice done in `return-checking.md`
and `src/semantic/stmt.odin`: arity with the single-value tail, bare
returns for named results, and pairwise conversion with `SEM018`
violations. Five return tests; semantic suite 122/122. Condition
and loop slice done in `statement-checking.md` and
`src/semantic/stmt.odin`: boolean `if`/`for` conditions, constant
`when` conditions, iteration types with `rune`, ordered header
diagnostics, and `SEM019`/`SEM020` violations. Six statement tests;
semantic suite 128/128. Switch and branch slice done in
`statement-checking.md` and `src/semantic/stmt.odin`: case
conversion with mismatch, duplicates with labels, tagless quirks,
branch placement, and `SEM021` violations. Five switch tests;
semantic suite 133/133. Defer slice done in `statement-checking.md`
and `src/semantic/stmt.odin`: bare values rejected with quoted
spelling under `SEM022`. One defer test; semantic suite 134/134.
Body-completion slice done in `body-checking.md` and
`src/semantic/body.odin`: return-completion folding over
driver-classified control flow with `if`/`when`/loop/`switch` rules,
divergence, `fallthrough` chains, named-result exemption, and
`SEM023` violations. Four body tests; semantic suite 138/138.
Declaration correction done in `declare-checking.md` and
`src/semantic/declare.odin`: byte-exact wordings from `-json-errors`
evidence, position tails, `got` and numeric-overflow shapes,
constant spellings with the name-site note, poisoned-value
suppression, conversion-before-domain compounds, and two corpus
regressions. Sixteen declaration tests plus one operator expectation
update; semantic suite 142/142. Value-shape alignment done across
all value-position slices under shared `-json-errors` probes
(`/tmp/refconv3`–`/tmp/refconv11`): untyped failures take the `got`
shape with no site tail, integer overflow quotes the folded value
first with the source spelling second, enum goals take the legacy
shape quoting the source spelling, typed mismatches take the
`Cannot assign` shape with the position tail, bounds carry `, got
N`, slice order drops its period, switch mismatch gains its period,
and slice bounds take driver spellings. Seventeen declaration,
six return, and six switch tests with named-enum pins; semantic
suite 145/145 with four new corpus regressions (892 cases). Whole
floats convert silently wherever integers convert via exact rational
division, with canonical integer folds in bounds and shifts, float
shift folding, and driver-quoted shift diagnostics; semantic suite
147/147 with one new corpus regression (894 cases). Procedure-group
multi-line diagnostics done in `call-checking.md` and
`src/semantic/call.odin` under thirty-one `/tmp/refgrp` probes:
driver-supplied members, binding elimination, (hard, close, score)
ranking with untyped-bool toward integer goals close, ambiguous and
no-match multi-line notes with bullets and aligned candidates, and
the bool legacy shape in every value position; semantic suite 160/160
with three new corpus regressions (897 cases). Polymorphism core
done in `polymorphism-checking.md` and `src/semantic/poly.odin`
under thirty-five `/tmp/refpoly` probes: Poly type variables with
Type_ID identity, declaration-reference checks, call-site inference
with first-binding winning, specialization matching, substitution,
and where-clause failure diagnostics; semantic suite with sixteen
new tests and two new corpus regressions (899 cases). Concrete
array-length enforcement done in `src/semantic/poly.odin` under
fifteen `/tmp/refpoly2` probes: matching lengths bind, plain
patterns report `Cannot determine polymorphic type from
parameter`, and fixed-length specializations reuse the constraint
diagnostic; semantic suite with four new tests and two new corpus
regressions (901 cases). `$N` length variables, generic bodies,
builtins, foreign, and reflection stay open.

- [ ] Check expression types, operators, implicit conversions, selectors,
  addressability, dereference, index/slice/matrix operations, casts/transmutes,
  type assertions, optional results, and contextual composite literals.
- [ ] Check declaration and assignment arity, multi-valued expressions, constants,
  mutable storage, zero initialization, compound assignments, and evaluation order.
  Separate required declaration checking from initializer execution/retention.
- [ ] Resolve calls and procedure groups: overload choice/ambiguity, named and
  positional arguments, defaults, spread/variadic arguments, conversions,
  procedure values, result-use requirements, calling conventions, and call policy.
- [ ] Check procedure signatures/bodies, parameter prefixes, result paths,
  context/capture rules, escapes, and foreign procedure restrictions. Derive
  no-capture, purity, or ABI claims from validated policy rather than spellings.
- [ ] Implement polymorphic inference, constraints, specialization identity,
  instantiation ownership, and recursion/cycle handling. Preserve which checks
  happen at declaration versus instantiation, including unused generic bodies.
- [ ] Resolve attributes and procedure/type tags: applicability, values,
  constantness, duplicate processing order, visibility, linkage/export metadata,
  and configured policy. Do not turn arbitrary metadata into roots or flags.
- [ ] Check runtime `if` scopes separately from compile-time `when` selection and
  selected declaration visibility. Preserve required syntax and deferred semantic
  obligations across every branch.
- [ ] Check loops, value/type switches, labels, branch targets, fallthrough,
  return completion, unreachable-code rules, `defer`, and optional-result exits.
  Establish explicit control-flow and evaluation/defer ordering rather than
  interpreting syntax child order as an execution schedule.
- [ ] Resolve effective bounds/type-assertion policy through nested wrappers;
  implement partial literal/switch and reverse-iteration semantics. Preserve
  unrelated checks and selected-policy trap/effect behavior.
- [ ] Implement unroll arguments, expansion, iteration values/indices, branch
  restrictions, and per-instance defer/checking provenance. Check required empty
  iteration bodies and preserve one-time input evaluation.
- [ ] Implement basic directives and all remaining built-ins from an audited
  inventory, including source/caller/branch metadata, configuration queries,
  assertions, compile-time panic, file/directory inputs, hashes, and type queries.
  Inject external inputs; record dependencies and checking timing explicitly.
- [ ] Complete foreign library/path/symbol resolution, selected declaration
  checking, attributes, and ABI validation. Preserve the distinction between
  required unused-declaration checks and actual symbol-to-library link needs.
- [ ] Check runtime/library interface requirements and reflection/type-information
  generation using configured libraries. Expand package-level integration coverage
  with original examples; review provenance/licensing before importing fixtures.

## 5. Deliver default reachability/DCE and the typed IR handoff

Use the [reachability plan](reachability.md),
[lowering contract](../../src/lower/CONTRACT.md), and
[IR contract](../../src/ir/CONTRACT.md) together.

- [ ] Publish semantic dependency edges and root reasons for entry/export/runtime
  policy, initialization/finalization, foreign interfaces, reflection, callbacks,
  and address escapes. Model conditional and specialization dependencies explicitly.
- [ ] Establish the dedicated reachability analysis contract and allowlisted
  dependencies before implementation. Compute deterministic retained sets scoped
  to the owning artifact; keep required checking/evaluation distinct from retention.
- [ ] Establish initialization scheduling and cycle rules from reference evidence.
  Do not make every written effect a root or discard an initializer solely because
  its value is unused. Retain unknown external effects conservatively.
- [ ] Lower successful semantic artifacts into owned typed IR with explicit blocks,
  values, calls, memory operations, effects, traps, target representation, source
  locations, and defer/branch behavior. Reject erroneous or incomplete input.
- [ ] Validate IR at publication and after transformations. Implement dead symbol,
  block, and value removal only where dependency/effect rules prove it safe, in
  every normal build mode. Keep analysis results separate from transformations.
- [ ] Test rooted/unrooted recursive cycles, escapes, reflection, foreign library
  omission, required unused checks, selected branches, initialization, and traps.
  Inspect retained semantic/IR sets; runtime equivalence alone does not prove DCE.
  Carry emitted-symbol/byte verification into the backend handoff acceptance tests.

## 6. Integrate a frontend command and close coverage gaps

- [ ] Provide a driver/command path for checking packages without code generation.
  Keep configuration validation, stage composition, cleanup, and injected services
  in the driver; never delegate candidate behavior to the reference compiler.
- [ ] Connect structured diagnostics to human-first errors, warnings, and requested
  information. Verify severity, primary/secondary locations, ordering, streams,
  warning policy, exit codes, and rendering without progress/status messages.
- [ ] Define and test a check-only differential protocol for a distinct candidate,
  with measured reference metadata and raw evidence. Keep runtime comparisons
  pending until the backend can execute them; never substitute reference output
  or silently skip cases to claim frontend compatibility.
- [ ] Map the grammar and semantic inventory to accepted/rejected/warning cases,
  package integration cases, selected targets/flags/libraries, and checking-timing
  cases. Expand the existing corpus with each behavior; investigate every mismatch.
- [ ] Add bounded generated/differential inputs and minimize discovered failures.
  Verify termination, recovery progress, deep inputs, ownership, allocation failure,
  cancellation boundaries, deterministic repeated runs, and cross-artifact misuse.
  Crashes/timeouts must never count as valid source rejection.
- [ ] Once correctness gates pass, measure representative frontend time/memory and
  retain reproducers before optimizing. Add opt-in immutable observation events
  and root/dependency explanations without changing diagnostics or semantics.

## Definition of done for each item

An item closes when its public contract and necessary import allowlist changes,
producer/consumer integration, original reference probes/corpus regressions, and
focused ownership/failure tests are reviewed together. Specify units, ranges,
allocation, cancellation, failure behavior, and determinism at every new seam.
Keep implementation helpers private and avoid hidden shared compiler contexts.

Run `python tools/check.py` for every change and
`python tools/corpus.py reference` for fixture/protocol changes. Once the distinct
candidate path exists, run applicable candidate-versus-reference comparisons for
behavior changes. Preserve exact runtime streams/status and the documented
diagnostic comparison policy; do not weaken normalization to hide mismatches.

The frontend is complete only when the full grammar and semantic inventory has
evidence, successful packages have no unresolved required obligations, the typed
IR handoff validates, and default reachability/DCE preserves required checking and
behavior. Corpus passes establish tested coverage, never universal compatibility.
Record remaining gaps and completion evidence here or in other internal notes;
keep implementation status out of code, tests, public messages, and comments.
