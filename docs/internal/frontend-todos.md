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
- [ ] Complete mixed shared-name/named/unnamed field, parameter, result, type,
  and default-value forms. Resolve the whole-group attribute handoffs caused by
  ambiguous commas or constraints without guessing declaration boundaries.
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
- [ ] Add driver orchestration for nested grammar regions across all entry points.
  Associate independent artifacts by source and full-stream range; retain raw
  origins, independent literal storage, findings, and unresolved obligations.
- [ ] Publish a distinct full-unit parse result. Require all applicable regions
  discharged, all literal findings accounted for, and no source errors before
  permitting semantic input. Test clean outlines, recovered trees, and nonzero
  node handles that must still fail this gate.

## 2. Establish package and external-input composition

- [ ] Define owned package/module inputs and IDs, source ordering, import
  collections/search paths, aliases, visibility, duplicate imports, and cycle
  behavior from reference evidence. Keep lookup separate from filesystem access.
- [ ] Implement file/build-tag selection and configured feature/style policies.
  Record why each file/declaration is selected and which checking obligations
  remain for excluded or inactive input; do not infer this from runtime liveness.
- [ ] Route source discovery, import resolution, and compile-time file access
  through driver-injected platform capabilities. Record canonical identities,
  contents/digests, configuration, and deterministic ordering as dependencies.
- [ ] Validate injected identity, source suffix, compiler/library metadata, and
  complete target/ABI/runtime policy before checking. Define source, configuration,
  I/O, cancellation, and internal failures separately, with deterministic cleanup.

## 3. Build the semantic artifact and name/type foundation

Follow the [semantic contract](../../src/semantic/CONTRACT.md). Extend its small
vocabulary only when ownership, consumers, and failure behavior can be tested.

- [ ] Define immutable owned semantic artifacts with artifact-scoped symbol,
  scope, type, constant, and checked-expression IDs. Specify allocation, queries,
  lifetimes, invalid IDs, partial failure, and publication validation; retain no
  borrowed parser scratch or mutable syntax storage.
- [ ] Define explicit checking obligations and provenance for ordinary, generic,
  instantiated, selected/inactive, foreign, and unused declarations. Preserve
  reference checking timing and diagnostic order independently of emitted roots.
- [ ] Implement declaration collection and name lookup: package/local scopes,
  forward references, shadowing, duplicate names, blank identifiers, import
  visibility, `using`, selectors, and illegal declaration/dependency cycles.
- [ ] Implement semantic type identity and construction: built-in types, aliases,
  distinct types, pointers, collections, aggregates, procedure types, and recursive
  types. Keep target representation queries behind the explicit target contract.
- [ ] Implement exact constants and contextual untyped-value conversion, including
  precision, rounding, overflow, shifts, division, comparisons, and diagnostics.
  Compose decoded literal values through the driver or a reviewed seam extension;
  do not duplicate decoding or use host arithmetic as language policy.
- [ ] Implement aggregate/member checking, dimensions/counts, enum values,
  bit-set/bit-field rules, layout/alignment tags, and specialized storage policies.
  Test target-dependent results without inferring the compiler host's layout.

## 4. Complete language checking and compile-time evaluation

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
