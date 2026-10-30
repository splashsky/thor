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

- [x] Parse call-policy directives (`#force_inline`, `#force_no_inline`, `#must_tail`). Probe binding, attachment, combinations, newline boundaries, recovery, and eager versus deferred checking before defini... Done: see `call-policies.md`.
- [x] Parse procedure groups (`proc { ... }`) and their allowed entries and constraints, retaining source order for later overload resolution. Done: see `procedure-groups.md`.
- [x] Complete mixed shared-name/named/unnamed field, parameter, result, type, and default-value forms. Resolve the whole-group attribute handoffs caused by ambiguous commas or constraints without guessin... Done: see `attribute-groups.md`.
- [x] Complete file-level declaration grammar, including conditional declarations and composition of imports, attributes, foreign regions, and directives. Reuse exist... Done: see `file-composition.md`, `file-when.md`, `file-attributes.md`.
- [x] Inventory every remaining keyword/directive/production against reference
  probes, including inline assembly syntax and its target-validation boundary
  (no external assembler pipeline). Every opaque handoff is tracked with valid
  syntax distinguished from intended rejection.
  Done: see `unknown-directives.md` with `asm-boundary.md` and `asm-grammar.md`:
  33-name directive registry plus 40-spelling keyword table pinned by test,
  silent whole-selection handoffs for non-identifier `#`, type-position, and
  foreign-body directives with four corpus regressions.
- [x] Audit lexical, literal, and separator edge cases exposed by complete grammar:
  malformed encoding, comments/tags, continuations, line-sensitive attachment,
  delimiters, and configured syntax/style restrictions.
  Done: see `lexical-audit.md`: exit agreement on every probed edge with
  sixteen corpus regressions (nine original plus seven new), repository-worded
  messages on matching partitions, and a documented literal capacity cliff.
- [x] Add driver orchestration for nested grammar regions across all entry points. Associate independent artifacts by source and full-stream range; retain raw origins, independent literal storage, findings, and... Done: see `full-unit.md`.
- [x] Publish a distinct full-unit parse result. Require all applicable regions discharged, all literal findings accounted for, and no source errors before permitting semantic input. Test clean outlines, recover... Done: see `full-unit.md`.

## 2. Establish package and external-input composition

- [x] Define owned package/module inputs and IDs, source ordering, import collections/search paths, aliases, visibility, duplicate imports, and cycle behavior from reference evidence. Kee... Done: see `package-inputs.md`, `search-paths.md`.
- [x] Implement file/build-tag selection and configured feature/style policies. Record why each file/declaration is selected and which checking obligations remain for excluded or inactive input; do not infe... Done: see `file-selection.md`.
- [x] Route source discovery, import resolution, and compile-time file access through driver-injected platform capabilities. Record canonical identities, contents/digests, configuration, and deterministic... Done: see `source-discovery.md`.
- [x] Validate injected identity, source suffix, compiler/library metadata, and complete target/ABI/runtime policy before checking. Define source, configuration, I/O, cancellation, and internal failures... Done: see `request-validation.md`.

## 3. Build the semantic artifact and name/type foundation

Follow the [semantic contract](../../src/semantic/CONTRACT.md). Extend its small
vocabulary only when ownership, consumers, and failure behavior can be tested.

- [x] Define immutable owned semantic artifacts with artifact-scoped symbol, scope, type, constant, and checked-expression IDs. Specify allocation, queries, lifetimes, invalid IDs, partial failure,... Done: see `semantic-liveness-seam.md`.
- [x] Define explicit checking obligations and provenance for ordinary, generic, instantiated, selected/inactive, foreign, and unused declarations. Preserve reference checking timing and diagnostic or... Done: see `semantic-liveness-seam.md`.
- [x] Implement declaration collection and name lookup: package/local scopes, forward references, shadowing, duplicate names, blank identifiers, import visibility, `using`, selectors, and illegal declaration/d... Done: see `name-lookup.md`.
- [x] Implement semantic type identity and construction: built-in types, aliases, distinct types, pointers, collections, aggregates, procedure types, and recursive types. Keep target... Done: see `type-identity.md`, `operator-checking.md`.
- [x] Implement exact constants and contextual untyped-value conversion, including precision, rounding, overflow, shifts, division, comparisons, and diagnostics. Compose decoded literal values through the... Done: see `exact-constants.md`.
- [x] Implement aggregate/member checking, dimensions/counts, enum values, bit-set/bit-field rules, layout/alignment tags, and specialized storage policies. Test target-dependent results without inferri... Done: see `aggregate-checking.md`.

## 4. Complete language checking and compile-time evaluation

- [x] Audit binary bitwise operand checking for the currently resolved
  scalar domains on the configured reference. Typed identity, untyped
  conversion, nominal types, constant folding, and diagnostics have
  focused regressions and a retained cross-domain audit. See
  [binary bitwise audit](binary-bitwise-audit.md). `rawptr` and `b32`
  remain with builtin type resolution; target and library coverage remain
  separate integration work.

Completed language-checking slices (full history in git; details live in the
per-topic notes, not here): operators/strings (`operator-checking.md`,
`SEM009`/`SEM010`), selection/slice/swizzle (`select-checking.md`,
`SEM011`/`SEM012`), casts (`cast-checking.md`, `SEM013`/`SEM014`), calls and
procedure groups (`call-checking.md`, `SEM015`/`SEM030`), declarations
(`declare-checking.md`, `SEM016`/`SEM025`), signatures (`signature-checking.md`,
`SEM017`), returns (`return-checking.md`, `SEM018`), conditions/loops/switches/
branches/defer/completion (`statement-checking.md`, `body-checking.md`,
`SEM019`–`SEM023`/`SEM026`), composites (`SEM027`), enums/unions/distinct/nil/
casts/conversions (`SEM004`–`SEM008`, `SEM024`, `SEM028`/`SEM029`/`SEM031`,
`any` acceptance (`any-conversion.md`)), and
polymorphism/instantiation (`polymorphism-checking.md`). Each slice landed with
reference probes, focused tests, corpus regressions, and a HEAD-baseline exit
differential; open deltas are tracked in their topic note.

- [x] Check expression types, operators, implicit conversions, selectors,
  addressability, dereference, index/slice/matrix operations, casts/transmutes,
  type assertions, optional results, and contextual composite literals.
  Done: see `select-checking.md`, `matrix-checking.md`,
  `type-assertion-checking.md`, `operator-checking.md`,
  `cast-checking.md`, `declare-checking.md`, and
  `len-cap-checking.md` for the slice details. Full history in git;
  headline evidence below.
  - Arrow-selector legality: a `->` selector directly under a call
    callee checks exactly like `.`, while every other `->` selector
    reports the reference outside-a-call shape with the
    dotted-spelling suggestion (2 corpus regressions).
  - Matrix type formation: `matrix[R, C]T` resolves with evaluated
    constant-integer dimensions, integer/float/complex element
    domain, the 64-cell cap, and pending-dependency deferral
    (21 corpus regressions).
  - Matrix indexing, operators, conversions, compound assignment,
    type assertions, comparison bare literals, and fixed-array
    arithmetic (30 + 16 + 2 + 11 corpus regressions; 51 matrix,
    18 assertion/comparison, 11 array cases).
  - Selector/cast rendering and spans: nominal and structural
    domains (`S`, `struct {x: int}`, `^^S`, `[^]S`, `[4]f32`,
    `^int`, `proc(^int) -> int`) with base-expression spans for
    missing fields (whole span kept for the procedure
    declared-by shape) and close-field `Did you mean?` suggestions
    for direct structs; cast goals/sources name nominally then
    structurally with declared `int`/`uint` preserved (17 corpus
    regressions).
  - Anonymous struct identity: identical shapes convert
    structurally (field order matters, nominal never mixes) in
    declarations, assignments, call arguments, and returns, and
    compare cleanly; same-shape mismatches suggest a direct cast.
  - `nil` call arguments convert through the nilable predicate
    instead of crashing the pipeline (regression:
    `nil_call_arg_clean`).
  - Remaining deltas: selector-over-failed-call cascade (calls box),
    `using`/embedded struct
    members (aggregates box), scalar float/struct bitwise domains
    (established shapes), and parser-level syntax-error wordings.
- [ ] Check declaration and assignment arity, multi-valued expressions, constants,
  mutable storage, zero initialization, compound assignments, and evaluation order.
  Separate required declaration checking from initializer execution/retention.
  - Address-taking suggestions now match the measured declaration and
    plain-assignment cases, with 16 corpus regressions and explicit driver
    eligibility. See [declaration address hints](declaration-address-hints.md).
    The remaining declaration/assignment audit stays open.
- [ ] Resolve calls and procedure groups: overload choice/ambiguity, named and
  positional arguments, defaults, spread/variadic arguments, conversions,
  procedure values, result-use requirements, calling conventions, and call policy.
  - Progress (argument order, indirect callees, nil arguments,
    and failed-call value shapes done; remaining shapes stay open):
    a positional argument after a
    named one reports one dedicated diagnostic at the offending
    argument with every other argument finding skipped; failed
    selector callees propagate poison without retry duplication
    (deferred callees retry through the ordinary protocol); `nil`
    arguments convert through the nilable predicate instead of
    collapsing the pipeline; failed calls collapse to an
    undetermined single value on overflow while keeping result
    types (and call shape with silent void/select positions) for
    binding and conversion failures. See `call-checking.md` (13
    corpus regressions). Neighbor gaps:
    `foreign import` library wording, call-spelling separator
    normalization in multi-argument diagnostics, multi-result
    unary operator span width, and parser-level
    syntax-error wordings stay with their owning boxes.
- [ ] Check procedure signatures/bodies, parameter prefixes, result paths,
  context/capture rules, escapes, and foreign procedure restrictions. Derive
  no-capture, purity, or ABI claims from validated policy rather than spellings.
  - Progress (implicit `context` and capture rules done; signatures,
    prefixes, escapes remain): every default/`odin`-convention
    procedure carries the hidden `Context` value (eight runtime
    fields over hidden nominals) in value, target, callee, and
    signature-default positions with the file-scope, not-defined,
    and not-a-type shapes; nested literals see their own
    convention and never capture outer variables. See
    `context-checking.md` (32 corpus regressions). Untyped and
    non-constant selector defaults, the failed-runtime-default
    missing cascade, `rawptr` goals, nominal selection/index
    domains, aggregate member types, and declaration-name
    wordings stay with their owning boxes.
- [ ] Implement polymorphic inference, constraints, specialization identity,
  instantiation ownership, and recursion/cycle handling. Preserve which checks
  happen at declaration versus instantiation, including unused generic bodies.
- [x] Resolve attributes and procedure/type tags: applicability, values,
  constantness, duplicate processing order, visibility, linkage/export metadata,
  and configured policy. Do not turn arbitrary metadata into roots or flags.
  Done: see `attribute-checking.md` (`SEM032`/`SEM033`): wrapper traversal at
  file/branch/body scope, entry/value/applicability/duplicate policy with
  reference spans, result-use/deprecation call sites, optional-result
  arity/types/exclusion with single-value mapping, generic
  declaration/instantiation provenance, and foreign-region applicability;
  deferred-procedure matching,
  configured custom attributes, and full
  optional call mapping stay with their owning boxes.
- [x] Check runtime `if` scopes separately from compile-time `when` selection and
  selected declaration visibility. Preserve required syntax and deferred semantic
  obligations across every branch.
  Done: see `conditionals.md` (grammar/headers) and the corpus pins below.
  Runtime `if` initializers (including multi-value) stay visible to the
  condition and all branches without leaking; `else if` chains scope each
  init to their branch; branch bodies scope independently; proc-scope and
  block-scope `when` select with reference visibility (taken names usable,
  untaken names undeclared); file `when` chains/`do`/nested selections check
  only the taken branch with reference-measured `ODIN_OS`/`ODIN_ARCH`/
  `ODIN_DEBUG`/`ODIN_ENDIAN` constants. Control keywords in value-operand
  position (`defer`/`return`/`break`/`continue`/`fallthrough`/`if`/`when`/
  `for`/`switch`) report `PAR013` instead of failing silently with no
  finding; type context keeps the opaque handoff. 8 corpus additions
  (4 rejections, 4 scope/selection accepts) with exact LF byte offsets.
  Remaining with owning boxes: `ODIN_OPTIMIZATION_MODE`/other unmapped
  config builtins (directives inventory), `size_of`-family builtins
  (directives inventory), generic-`when` instantiation conditions
  (polymorphism), and recovery-cascade wording (documented parser delta).
  - Progress (prior state kept for history): file `when` chains/`do`/nested selections check only the taken
  branch with reference-measured `ODIN_OS`/`ODIN_ARCH`/`ODIN_DEBUG`/
  `ODIN_ENDIAN` constants, non-constant/non-boolean wordings, and phased
  fixpoint selection. See
  [file-conditional-selection](file-conditional-selection.md).
- [x] Check loops, value/type switches, labels, branch targets, fallthrough,
  return completion, unreachable-code rules, `defer`, and optional-result exits.
  Establish explicit control-flow and evaluation/defer ordering rather than
  interpreting syntax child order as an execution schedule.
  Done: see `statement-checking.md` (`SEM020`/`SEM021`/`SEM034`), `body-checking.md`
  (`SEM023`), `declare-checking.md` (blank targets), `unroll-loops.md` (input
  rules), and `aggregate-checking.md` (bit-set literals): empty case bodies walk
  as empty, single type-switch bindings, `for`-post simplicity, type-matched loop
  shadowing, bit-set iteration with one-binding maximum, `#unroll` array/string/
  enum inputs with splat rejection and invalid-input body skipping, bare-type
  iteration rejection with paren-stripped header spellings, unresolved-branch
  divergence, last-based completion without the named-results exemption, blank
  assignment discard, and full two-result optional exits with walker-mirrored
  containment; 3+-valued or-exit operands, missing-return cascades after other
  errors, composite literals as iteration inputs (the parser drops element lists
  in for-headers), implicit enum members in composites, the int-to-enum
  nil-suggestion note, `not_in` headers, and file-scope context calls stay with
  their owning boxes.
- [x] Resolve effective bounds/type-assertion policy through nested wrappers;
  implement partial literal/switch and reverse-iteration semantics. Preserve
  unrelated checks and selected-policy trap/effect behavior.
  Done: see `checking-directives.md` and `control-directives.md`: wrappers walk
  under innermost-first bounds policy (conversions still report, siblings keep
  theirs), `#reverse` refuses ranges/maps with header-clean suppression,
  `#partial` requires enum tags and otherwise checks normally; exhaustiveness
  analysis and assertion checking stay with their own boxes.
- [x] Implement unroll arguments, expansion, iteration values/indices, branch
  restrictions, and per-instance defer/checking provenance. Check required empty
  iteration bodies and preserve one-time input evaluation.
  Done: see `unroll-loops.md`: const>=1 amounts, single/named argument rules,
  shared header checking, inline break/continue restrictions with labeled
  escapes; expansion itself stays lowering work.
- [ ] Implement basic directives and all remaining built-ins from an audited
  inventory, including source/caller/branch metadata, configuration queries,
  assertions, compile-time panic, file/directory inputs, hashes, and type queries.
  Inject external inputs; record dependencies and checking timing explicitly.
  - Progress (configuration constants, assertion builtins,
    `size_of`/`align_of`, `len`/`cap`, `offset_of`, and
    `type_info_of` done; other builtin procedures and
    installation-determined names remain): all `ODIN_*`
    configuration values the reference accepts in check mode now resolve
    with host/target-correct types, members, values, and selection —
    5 new enums (`OPTIMIZATION_MODE`, `WINDOWS_SUBSYSTEM`,
    `BUILD_MODE`, `PLATFORM_SUBTARGET`, `ERROR_POS_STYLE`), 12 boolean
    flags, 6 string constants, and `ODIN_MINIMUM_OS_VERSION`; explicit
    exclusions are installation version/root/project/microarch/timestamp
    strings (need build metadata), sanitizer bit-sets (need bit-set
    constants), calling-convention introspection (compiler internals),
    `-define` values (need flags), and non-assertion builtin procedures
    (follow-up round: `ensure`/`unimplemented` landed with 3 driver
    tests and 4 corpus regressions; `type_of` with 3 driver tests
    and 4 corpus regressions; `min`/`max`/`clamp`/`abs` with 10
    driver tests and 34 corpus regressions; allocation, container,
    copy, complex, swizzle/expand/card, soa, and
    installation-determined names remain). Assertion builtins
    `assert`/`panic`/`unreachable`/`ensure`/`unimplemented`
    check through hidden procedure types with recorded defaults via the
    shared call entry — full arity/named/conversion/divergence/
    completion semantics with 22 corpus regressions, plus the
    `or_else` diverging-fallback fallout (bridge removed, pair-form
    statement/defer unused reporting) with 11 more. Type-layout
    queries `size_of`/`align_of`, length/capacity queries
    `len`/`cap`, and field-offset queries `offset_of`/
    `offset_of_by_string` check through hidden dispatch with
    target-measured extents and per-domain answers (the offset
    family adds nominal `uintptr` with pointer-only conversions)
    — 18 plus 30 plus 38 plus 22 corpus regressions. See
    `assertion-checking.md`, `sizeof-checking.md`,
    `len-cap-checking.md`, `offset-checking.md`, and
    `typeinfo-checking.md` (measured signatures and shapes) as
    well as `file-conditional-selection.md` (measured tables).
- [x] Complete foreign library/path/symbol resolution, selected declaration
  checking, attributes, and ABI validation. Preserve the distinction between
  required unused-declaration checks and actual symbol-to-library link needs.
  Done: see `attribute-checking.md` (foreign-region closure): foreign
  attribute policy (linkage/link_name/export/thread_local/static/
  private/require/init/fini/test/deprecated/disabled/cold with
  reference spans and entry/value/duplicate rules), empty-path
  statement-span reporting, post-type init/fini/require validation
  with resolved-signature rendering, foreign `"c"` convention default,
  value-position convention vocabulary, and type-position convention
  vocabulary across all pure type positions (shared subtree walk,
  alias/annotation/parameter/result/field/composite/cast/nested/
  generic, escape decoding); 26 corpus additions,
  19 driver + 2 semantic tests, exit differential 4 fixed / 0
  regressed. Remaining with owning boxes: bare-`linkage`
  null-position grumble, follow-on errors after poisoned conventions
  (recovery delta shared with value positions), nested-`$` traversal
  (polymorphism), and `-custom-attribute` flags.
  - Progress (prior state kept for history): named blocks
  match file foreign imports, signatures/vars check, rejected shapes
  report reference wordings, brace-list paths check to constant strings.
  Procedure-scope blocks check inline too (selection, signatures/vars,
  control wording, local import placement finding). See
  [file-conditional-selection](file-conditional-selection.md).
  - Progress (file-placement wording): `PAR117` carries the
    reference's per-kind nouns at zero-width points in both the
    foreign grammar and the file outline (return at operand, simple
    statements at the operator, outermost-only suppression); 7
    pre-existing foreign cases plus the file `when`-branch case now
    compare byte-exact, 2 new outline regressions, parser suite +2,
    full-compare differential 7 fixed / 0 regressed. Remaining with
    owning boxes: `do`-head wording and EOF cascade, directive and
    label follow-ons, dual `PAR116`, and `using`/`else`/expression
    file-scope wordings.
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
