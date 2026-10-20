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
  `PAR135` findings (`PAR136` only for shapes the checker never
  classifies), driver `SEM030` membership validation (empty groups,
  invalid entries, duplicates, undeclared members, illegal positions
  with duplicate collapse for routing), driver
  provenance, and corpus regressions.
- [x] Complete mixed shared-name/named/unnamed field, parameter, result, type,
  and default-value forms. Resolve the whole-group attribute handoffs caused by
  ambiguous commas or constraints without guessing declaration boundaries.
  Done in `attribute-groups.md`: audited names-first mixtures with lockdown
  tests and corpus regressions, plus a dedicated attribute-group entry that
  parses where-constrained groups into entries and values with grammar-decided
  comma ownership.
- [x] Complete file-level declaration grammar, including conditional declarations
  and composition of imports, attributes, foreign regions, and directives. Reuse
  existing expression/type/body entries with explicit placement context.
  Done in `file-composition.md` with `file-when.md`, `file-attributes.md`,
  `foreign-declarations.md`, and `foreign-bodies.md`: ordered `when`
  selections with branch bodies through the shared file-item rule,
  attribute attachment to declarations/imports/foreign regions,
  whole foreign regions with independent grammar obligations, and
  directive placement where known directives heading foreign forms,
  selections, imports, or declarations report `PAR146` at the
  directive name (assert/panic statements and unknown/operand
  directives keep their paths), stray expression statements take
  the shared `PAR117`, branch imports point `PAR137` at the path,
  and multi-line signatures keep trailing `where` clauses in the
  declaration region; eleven corpus regressions.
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
  and language checking. Procedure-signature follow-up done in
  `operator-checking.md` (`Procedure types`), `src/driver/resolve.odin`
  (`resolve_proc_type`), and `src/semantic/types.odin`
  (`proc_types_equal`): bodyless `proc` annotations resolve through the
  same path as struct/union aliases with results in the parameter scope;
  procedure identity is structural over parameter/result shapes plus
  normalized convention (the reference accepts separately declared `P`
  vs `Q` and treats bare `proc` as `proc "odin"`, while `"c"` stays
  distinct); conversion goals and mismatch pairs render nominally
  (`to 'P'`, `'P' and 'Q'`). Ten new tests (four resolver, one
  structural-identity, five driver) plus one reference-grounded
  contract update (bare `proc` equals `proc "odin"`), with four corpus regressions
  (`proc_type_alias_clean`, `proc_type_convert`,
  `proc_same_signature_clean`, `proc_convention_mismatch`; corpus
  1294/1294 reference, compare fail set identical at 750 pre-existing).
  Bit-set element forms stay open (no resolver case; `b == 1` silent).
  Reference shapes pinned against `dev-2026-10-nightly:84bc3fc`: `b == 1`
  converts toward structural `'bit_set[E]'` at the operand span (likewise
  `1.5` from `untyped float`), `S`-vs-`T` mismatches name both sides
  structurally at the whole span, and same-type equality, cross-alias
  same-element equality, and ordered `<` all check clean. Semantic already
  classifies, identifies (element/underlying/width), and deref-renders
  `.Bit_Set`; the missing pieces are the driver `.Bit_Set_Type` resolver
  case (thread the state's target description plus a scratch allocator
  through `resolve_type`/`resolve_pattern`, both allowlisted), a
  structural `bit_set[Elem]` arm in `assign_source_name`, and a clean-bool
  arm in `check_same_aggregate`. Backing (`;`) and range domains fail
  closed at first. Done: `resolve_bit_set_type` plus description/scratch
  threading through `resolve_type`/`resolve_pattern` (fifteen
  production sites, all with check-state or walker scratch; the
  generic signature path takes two new scratch parameters),
  `unify_bit_set` mirroring enum unification with
  arithmetic pairs keeping the legacy undefined shape, and the two
  semantic arms. Nine tests (four resolver, one operator, four
  driver) with six corpus regressions (`bitset_convert_int`,
  `bitset_convert_float`, `bitset_mismatch`, `bitset_same_clean`,
  `bitset_ordered_clean`, `bitset_nil_clean`; corpus 1300/1300
  reference). Out of scope left open: backing/range domains,
  bit-set arithmetic, constant folding, and `nil` initialization.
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
regressions (901 cases). `$N` length variables check through the
driver (recorded dependencies with call-time materialization;
twenty-two `poly_len_*` corpus regressions). Called generic bodies
check once per declaration through the driver (record parameters
and type variables, re-parse and walk inline at the first call,
`$N` placeholder indexing answers the element type; six
`poly_body_*` corpus regressions, 1089 cases). Polymorphic values
in those walks stay untyped (parameters, locals, and named
results mentioning a variable defer instead of misreporting; six
more `poly_body_*` regressions, 1095 cases). Each unique
instantiation checks with substituted types (per-span first-wins
dedup, recursion guards, sixteen-walk cap; four `subst_*`
regressions, 1099 cases). Single-member procedure groups route
to the member's call path under the group name (concrete members
through the direct path, generic members through inference and
per-instantiation body walks; three `group_single_*` reject and
one accepts regressions, 1103 cases, plus ten `group_*` membership
regressions, 1113 cases). Group membership validity
checks in the driver under `SEM030`: empty groups, invalid
entries with reference kind nouns, duplicates (which collapse for
routing), undeclared members, procedure-entity shapes, and
illegal positions with member validation skipped there.
Multi-member overload trials resolve concrete winners through the shared
direct-call value machinery: `check_call_group` answers the
winning member's procedure type (zero when none selected) and
the driver carries it as `call_proc`, with the no-match head
period removed to match the reference; three `group_multi_*`
regressions, 1116 cases). Member type spellings report the
reference `got <type>` shape for recorded variable types
(builtins, composites, nominals, unions, alias resolution;
three `group_member_*` regressions, 1119 cases). Composite goals
in calls done in `src/semantic/call.odin` (`convert_splat_argument`,
`goal_is_legacy_shape`, `call_goal_spelling`, `filter_display_members`),
`src/semantic/operator.odin` (`render_group_signature` with recorded
verbatim default spellings and composite types), and the driver
(`check_group_call` trials defaulted/composite members, scratch-stable
expanded folds): single-value splat toward fixed arrays (fractionals
fail, slices never splat, typed values equal array or element,
splat scores past element conversion), legacy shapes for enum/array/
slice/struct goals, display-filtered no-match candidates, and a fixed
garbage `got` tail on multi-argument string failures; seven semantic
and four driver tests with thirteen corpus regressions (1138 cases).
Generic member trials done in `src/driver/generic.odin`
(`trial_generic_member`, `group_generic_signature`,
`finish_group_generic` shared with the direct path) and
`src/semantic/call.odin` (`Group_Generic` classes, generic-aware
selection, several-hard-failures no-match): silent length-free
inference trials, clean-concrete supremacy, clean-generic wins
with instantiation walks, failed-generic cancellation, `$`
signature display; six semantic and six driver tests with fifteen
corpus regressions (1153 cases). Pointer-argument suggestions
done in `src/semantic/call.odin` (`group_pointer_suggestion`,
`pointer_arg_suggestible`, `group_param_at`,
`compose_pointer_suggestion`, `pointer_hint_note`) and the driver
(`check_arg_addressable`, per-argument addressability): first
positional pointer-convertible slot reports the mismatched-argument
head at the argument span with the `&`-prefixed suggestion block
(typed by identity, untyped by exact representability, untyped
bools toward integer goals included, named never triggering),
addressable direct arguments hint the backtick form, and
unevaluated arguments omit bullets and fall back to every member
instead of failing the pipeline; six semantic and five driver
tests with fourteen corpus regressions (1167 cases). Addressability,
prefix-`^` types-as-values, and dereference evaluation done in the
driver (`check_address_operand` with resolve-first type operands,
taken/undetermined shapes, and failed-operand propagation;
`check_caret_type_expr`/`check_caret_operand` with resolve-first
true-type values, misuse, reified invalids, and declaration
inference notes; `check_deref_expr` with pointee/Distinct/poly
walks, multi-pointer rejection with `[0]` notes, and nominal/proc/
bit-set rendering through the new public `render_deref_type`;
binary-invalid ambiguity with the equality short form; file-level
ambiguity; first-name count-mismatch points) and `src/semantic`
(new `Multi_Pointer` kind with element equality, extents,
slice-like indexing, nilability, member rendering, and
substitution; `render_deref_type`; pointer/multi-pointer
assign-source rendering with threaded descriptions; scratch-owned
`own_note` replacing dangling stack note slices in four emitters;
inferred-declaration inference notes with constant invalid
silence; the return-statement invalid tail): `&` takes addresses
of addressable values (composites accept, blank/undeclared reject,
params/loop vars reject by symbol with rune/string/map notes),
type operands report taken shapes without value lookup, `^T`
resolving as a type flows its true spelling (`^int`, `^^int`,
`^Foo`) through declaration/assignment/return/argument shapes
with inference notes on `:=` only, value operands report the
misuse with the note only as the direct declaration value,
undeclared operands keep their use error with `^invalid type`
downstream, `^T` in binary operands reports ambiguity at the
operand (short form for `==`/`!=`), multi-pointers index, and
`mp[0]`-style notes guide deref errors; single-proc strip/append
suggestions render real pointer spellings. Nine semantic and
twenty driver tests with seventeen corpus regressions (1184
cases). Deliberately out of scope: unannotated-composite
inference (blocking loop/slice probed silences), const-composite
folding (blocking composite-constant addresses), bit-set type
formation, dynamic literals, escape analysis, unused-expression
statements, bare (non-`^`) types as values, parser syntax-error
wording, and the group empty-note divergence the diagnostic
contract forbids.
Unrecorded composite/enum member
types, `$N` values as constants, recursion/cycle verdicts beyond
termination, builtins, foreign, and reflection stay open, plus
expected-result-type-directed resolution, non-leaf argument values
(conversions and composite literals take unchecked paths),
`^rune` member resolution, whole float literals,
distinct bullet spellings, `untyped rune` bullets, direct generic
non-arity silence, the operator string-concat operand shape/span,
and the redeclaration end-column nit with its recovery cascade.
Deferred-obligation accounting done in `src/driver/body.odin`,
`src/semantic/call.odin`, and `src/semantic/artifact.odin`:
missed callees report through the ordinary use entry instead of
stalling; body pre-recording hoists direct `::` names as untyped
constants (shared split with statement checking, same-scope
untyped-stub reuse in all three declarers) so earlier uses bind
and defer while `:=` names keep use-before-declaration reporting;
shadowing binds the inner constant; truly absent signature names
report once and stub to type 0 (parameters, results, and file-level
rows) so bodies still check around the finding; stub goals render
`invalid type` in argument and return positions with plain-assign
conversion; recursion checks and dependency cycles stay silent.
Eleven driver and one semantic test with nine corpus regressions
(1193 cases). Deliberately out of scope: the const invalid-decl
follow-on and for-induction shadowing (the redeclaration
point-span follow-up closed in the body-scope slice).
Stub uses conclude invalid in `src/driver/check.odin` and
`src/driver/body.odin`: reported-absent signature stubs mark
their symbols (polymorphic and forwarded names stay unmarked),
so later uses poison instead of deferring and arity counts them;
plain assignment count mismatches locate the first target name.
Two driver tests with six corpus regressions (1206 cases), closing
the stub-arity and composite-argument spans. Deliberately out of
scope: forward-const value flow across passes, which needs
multi-pass value forwarding.
Nested procedure typing done in `src/driver/body.odin`: a lone
procedure literal carries its own type row through the shared row
entry (extracted literal split; annotated declarations keep their
annotation), so direct calls, aliases, passed and returned
procedures, recursion, and forward signatures all check with
reference arity, conversion, and invalid-goal diagnostics; `:=`
literals keep use-before-declaration reporting and generics stay
on the existing machinery. Seven driver tests with seven corpus
regressions (1200 cases). Deliberately out of scope: conversions
toward procedure goals, which stay silent at file level too.
Procedure bodies walk in a direct block scope beneath the
signature scope in `src/driver/body.odin`, so body-level
declarations shadow parameters while named results keep their
binding: direct result shadows report SEM030 (`check_result_shadow`
in `src/semantic/lookup.odin`) at the name point instead of
declaring, with quiet pre-recording so each reports once and
rejected shadows never hoist; same-scope redeclarations locate a
point at the later name. Seven driver and two semantic tests with
six corpus regressions (1212 cases). A scope write placed ahead
of the walk's save/restore leaked stale scopes on early exits and
regressed twenty-five driver tests; the checker scope now moves
only under save/restore. Deliberately out of scope: multi-name
single-item results, const-alias type values, calling
non-procedure values, and forward-const value flow, all
pre-existing gaps proven against the clean tree.
Poisoned constant values skip the invalid-declaration follow-on
when their evaluation reported only undeclared names from the
value's own position (`only_undeclared` on `Declare_Value` in
`src/semantic/declare.odin`, `reported_only_undeclared` in
`src/semantic/lookup.odin`, per-value eval windows in
`src/driver/body.odin`): a leading undeclared name means the value
never got off the ground, while trailing ones and domain failures
keep the follow-on, and resolvable-but-poisoned stubs keep it too.
Eight driver and two semantic tests with six corpus regressions
(1218 cases). Deliberately out of scope: the const-visibility of
mutable locals and paren-wrapped value spans, both adjacent boxes
with identical messages.
Non-constant string concatenation locates a point at the operator
in `src/semantic/operator.odin`, closing the string-concat end
column. One semantic and two driver tests with two corpus
regressions (1220 cases). Deliberately out of scope:
trailing-operand concat failures, which locate the whole binary
with no follow-on and need their own failure-position rule.
Loop headers bind shadowed induction names in
`src/driver/body.odin`, closing the for-induction box: the
typed-name declarer no longer refuses names already seen in the
walk, so induction variables shadowing parameters declare fresh
in the header scope while same-header duplicates declare twice
and report SEM001 through `validate_names`, matching the
untyped-name entry; post-only `for ; ; post` headers walk through
the corrected separator split, and bare blocks walk like labeled
ones. Four driver tests with four corpus regressions (1224
cases). The typed duplicate-parameter double report is
pre-existing in the generic-name early-return path, which never
reaches the changed declarer. Deliberately out of scope:
composite- and slice-typed iterables, which never bind because
composite values stay gated (the composite box), mutable-local
const visibility, and paren value spans.
Constant values hide same-block variables in `src/driver/check.odin`
and `src/driver/body.odin`, closing the mutable-local const
visibility box: a new `scope_parent` reader in
`src/semantic/artifact.odin` lets identifier evaluation skip a
typed variable bound in the starting scope and fall through to
outer scopes, so each hidden use reports the ordinary undeclared
shape at its span while outer constants, params, and globals keep
resolving; concluded `::` names re-kind to `Constant` (even
procedure values), hoisted-but-untyped names keep deferring, and
file-level declarations never set the const-eval context. A
constant value using a concluded-but-invalid constant concludes
invalid instead of deferring, so the declaration checker reports
the invalid-declaration shape at the use. One semantic and four
driver tests with three corpus regressions (1227 cases).
Deliberately out of scope: composite- and slice-typed iterables,
paren value spans, and trailing-operand concat failures.
Constant value diagnostics locate the innermost expression in
`src/driver/body.odin`, closing the paren-span box: a
`body_unwrap_value` helper re-points parenthesized constant
values past every paren layer before evaluation, so the
invalid-declaration and not-a-constant follow-ons carry the
inner span while variable declarations keep the written span
(the evaluator already sees through parens, so only spans
move). Two driver tests with two corpus regressions (1229
cases). Deliberately out of scope: composite- and slice-typed
iterables, conversion wording (the maximum-value note and
paren source spellings), trailing-operand concat failures,
multi-name results, const-alias values, and non-procedure
calls.
Constant values that resolve as types declare type aliases in
`src/driver/body.odin`, closing the const-alias box: a
`body_try_type_alias` helper mirrors the file-level
`check_type_alias` order (procedure literals stay on the value
path) and resolves through the shared resolver, so `x :: int`
and chains declare through the shared alias entry with no
findings while undeclared names and variables keep their value
diagnostics; result-shadowing aliases still report the
direct-shadow shape and never declare. Constant-leading string
concatenation locates the whole binary in
`src/semantic/operator.odin` and `src/driver/check.odin`,
closing the trailing-concat box: `check_binary_wide` carries
both spans (existing `check_binary` callers delegate unchanged)
and the fold picks the whole span only for a constant leading
side, while a driver `trailing_concat` marker on the poisoned
value tells constant declarations to skip the
invalid-declaration follow-on. One semantic and two driver
tests with four corpus regressions (1233 cases). Deliberately
out of scope: composite- and slice-typed iterables, conversion
wording, multi-name results, and non-procedure calls.
Calls against non-procedure callees report the callee shape in
`src/semantic/call.odin` and `src/driver/generic.odin`, closing
the non-procedure-call box and the rejected-shadow value box with
it: a new `check_call_callee` entry names the callee with its
member spelling at the callee span (`render_member_type` with a
`render_deref_type` second try), so untyped constants keep their
domain (`untyped integer`) while annotated values keep their type
(`int`) and nominals keep their name (`Color`, `Handle`); direct
calls branch on the invalid-kind count before expanding arguments
(callee findings dominate, so `v(nosuch)` reports once), exempting
type names (conversions stay silent) and procedure groups (trials
continue), while indirect calls report typed and
constant-carrying callees (`Color.Red`, literals) and keep type
values and constant-free untyped values unchecked. Rejected result
shadows already declare their value type, so the shadow-junk call
reports through the same branch. Two semantic and five driver
tests with four corpus regressions (1237 cases). Deliberately out
of scope: builtin type names in value position, conversion
arguments through type names, proc-typed parameter conversions,
composite- and slice-typed iterables, conversion wording, and
multi-name results.
Whole-valued decimal literals record their domain in
`src/semantic/artifact.odin`, `src/semantic/constant.odin`, and
`src/driver/check.odin`, closing the scientific-notation pipeline
crash and the `3.0` domain box: dotted whole values (`3.0`,
`1.5e3`) record as `num/1` rationals so conversions report
`untyped float` with an integer-folded tail, while dotless
exponents (`1e3`, `0e5`) stay integers; a `const_unit_pair`
helper pairs only when fraction digits exist, validation still
rejects `0/5` and `3/0`, and the truncation renderer prints `3/1`
as `3`. One semantic and three driver tests with two corpus
regressions (1239 cases). Deliberately out of scope: builtin
type names in value position, conversion arguments through type
names, multi-name results, composite iterables, conversion
wording, and the sibling-declare cascade (only the first failing
declare in a body reports; pre-existing on the clean tree).
Builtin type names and non-procedure nominals convert call
arguments through the shared cast checker in `src/semantic/cast.odin`
and `src/driver/generic.odin`: arity verdicts (missing, too many,
lone `field = value`, mixed) precede evaluation at their reference
spans, single values gate void and multi-result calls at the value
span, and the cast quotes source spellings in heads with canonical
notes (no trailing period, nominal goals, bound/negative/suggestion
and truncation/whole-pair notes, enums without bound notes,
non-constants head-only). The literal decode buffers keep a floor
past the reference's lexable expansions, closing the big-exponent
pipeline crash. Four semantic and nine driver tests with five corpus
regressions (1244 cases). Deliberately out of scope: composite
conversions, type values in argument position, typed procedure and
pointer side domains, the uintptr guidance notes, file-level
big-constant defaulting, spread-argument wording, the typed
float-bits truncation text (reference prints unrelated text), and
the sibling-declare cascade.
Shared result declarations expand per name in `src/driver/body.odin`:
`-> (a, b: int)` records two result symbols, counts two results, and
fills two type slots, so shared returns, calls, and assignments check
clean while short returns report the pair arity. Three driver tests
with two corpus regressions (1246 cases). Deliberately out of scope:
generic multi-name results, composite iterables, conversion wording,
type values, and the sibling-declare cascade.
Parenthesized values spell as written in `src/driver/check.odin`:
the evaluation answers the inner value with the outer spelling, so
implicit-conversion `from` slots and return spellings quote `(300)`
and `-(1)` shapes with folds staying canonical. Two driver tests with
one corpus regression (1247 cases). Deliberately out of scope: the
binary-operator conversion direction, the implicit-conversion
note-embedding delta, composite iterables, type values, generic
multi-name results, and the sibling-declare cascade.
Annotated declarations cascade in `src/driver/body.odin`: only the
statement's own deferral or a tool failure skips its value, so every
finding surfaces, and missing annotation types still evaluate their
values for follow-on findings before declaring untyped. Three driver
tests with two corpus regressions (1249 cases). Deliberately out of
scope: the binary-operator conversion direction, the
implicit-conversion note-embedding delta, composite iterables, type
values, and generic multi-name results.
Binary operators convert toward the typed side (toward the right side
when both sides are untyped) in `src/semantic/operator.odin`: the
converting side keeps its written spelling and span, typed goals take
the `got` tail (except untyped booleans toward typed integers), and
bitwise operators convert exactly one string side like arithmetic.
Four semantic tests plus two driver tests with three corpus
regressions (1252 cases). Deliberately out of scope: the
binary numeric-overflow family (range/truncation shapes and notes),
the implicit-conversion note-embedding delta, composite iterables,
type values, and generic multi-name results.
Binary numeric overflow shares the declare shapes in
`src/semantic/operator.odin`: range failures take the numeric-value
head with bound/negative/suggestion notes for integer goals and
head-only for float goals, while fractions take the truncation
shape, all at the converting side's span. Four semantic tests plus
two driver tests with three corpus regressions (1255 cases).
Deliberately out of scope: the declare-position unsigned-negative
wording (reference uses the negative note where the checker keeps
the maximum), the implicit-conversion note-embedding delta,
composite iterables, type values, and generic multi-name results.
Operator-guard messages carry no trailing period in
`src/semantic/operator.odin` (division-by-zero, integer-only,
numeric-only, boolean-only/with, unary-defined, and
integers-booleans-bit-sets shapes), closing the Z/AA battery to
58/58 and 23/23 with one corpus regression (1256 cases).
Deliberately out of scope: the `!` suggestion notes, the
comparison-mismatch shapes, aggregate-goal conversions, the
declare-position unsigned-negative wording, the
implicit-conversion note-embedding delta, composite iterables,
type values, and generic multi-name results.
Comparison clashes report their own shapes in
`src/semantic/operator.odin`: typed pairs name both domains with
the mismatch wording across the whole binary, while ordered
booleans name the operator with both domains (untyped pairs keep
untyped names; any typed side lends its name). Two semantic tests
plus two driver tests with two corpus regressions (1258 cases).
Deliberately out of scope: the binary-mismatch expression shape
(`Mismatched types ... 'b + x' : ...`), the `!` suggestion notes,
aggregate-goal conversions, the declare-position
unsigned-negative wording, the implicit-conversion
note-embedding delta, composite iterables, type values, and
generic multi-name results.
Binary clashes name the written expression in
`src/semantic/operator.odin` (`Mismatched types in binary
expression 's % x' : 'string' vs 'int'`) at a point at the
operator, falling back to the plain wording when a spelling
is missing.
One semantic test plus one driver test with two corpus
regressions (1260 cases). Deliberately out of scope: the `!`
suggestion notes, aggregate-goal conversions, the
declare-position unsigned-negative wording, the
implicit-conversion note-embedding delta, composite iterables,
type values, and generic multi-name results.
Logical-not over an integer operand appends the reference
suggestion notes in `src/semantic/operator.odin` (`Did you mean
... '<spelling> == 0'`, the `~` hint); other operand kinds keep
the head alone. One semantic test plus one driver test with one
corpus regression (1261 cases). Deliberately out of scope:
unary operand-span pointing (reference points at the operator),
aggregate-goal conversions, the declare-position
unsigned-negative wording, the implicit-conversion
note-embedding delta, composite iterables, type values, and
generic multi-name results.
Aggregate-goal conversions report their shapes in
`src/semantic/operator.odin`: an untyped side converts toward
the nominal goal naming its declared spelling (`S`, `E`,
`map[string]int`, `^int`, `[]int`) at the converting span,
and every other valid typed pairing with an aggregate or enum
side mismatches in the caller's style. The strict compare gate
corrected compare mismatches to the whole binary and binary
mismatches to an operator point. One semantic test plus
one driver test with three corpus regressions (1264 cases).
Deliberately out of scope: transparent array arithmetic and
distinct transparency (the reference builds clean; type-system
gaps, not diagnostics), nil-compare folding, enum member
suggestions, shift-operand spans, switch-case compatibility,
the declare-position unsigned-negative wording, the
implicit-conversion note-embedding delta, composite iterables,
type values, and generic multi-name results.
Negative values toward unsigned goals take the negative wording
in `src/semantic/declare.odin`: the numeric head with the
negative note, plus the wrapped `~T(N)` suggestion from the
shared complement rule when the magnitude sits below the
maximum (`-1` suggests, `-300` stays silent). One semantic test
plus one driver test with two corpus regressions (1266 cases).
Deliberately out of scope: unchecked parameter defaults, alias
goal spellings (the reference resolves the base type), the
implicit-conversion note-embedding delta, composite iterables,
type values, switch-case compatibility, and generic multi-name
results.
Overflow details travel as notes after the head across all
seven numeric emitters (declare, composite, argument, index,
default, return, case): the embedding composer is gone,
replaced by the shared head plus a bound-note composer with
scratch-owned note storage. Fourteen pins migrated to the
head-plus-notes shape with no new tests needed (1266 cases).
Deliberately out of scope: the index-span delta, unchecked
parameter defaults and case numerics (Thor stays silent;
statement checking gaps), alias goal spellings, composite
iterables, type values, switch-case compatibility, and generic
multi-name results.
Switch cases check against runtime tags in `src/driver/body.odin`:
gated tags still convert cases when the operand type survived,
while typeless tags stay silent instead of cascading; typed
case mismatches name both declared domains in
`src/semantic/stmt.odin` (`'int'`, not the canonical width).
One semantic test plus one driver test with two corpus
regressions (1268 cases). Deliberately out of scope: empty
clause bodies (Thor skips clause walking; the reference still
checks), enum exhaustiveness, follow-up label rendering,
composite iterables, type values, and generic multi-name
results.
Follow-up labels render text-first in `src/thor/thor.odin`:
labels carrying text lead with it (`\t<text> at <location>`)
while bare labels keep the `\tat <location>` shape. The three
reachable switch emitters name their phrases in
`src/semantic/stmt.odin` (`previous case`, `previous type
case`, ` 'nil' was already previously seen`). One thor test
with one corpus regression (1269 cases). Deliberately out of
scope: unreachable label phrases (extra defaults, poly,
aggregate, namespace collision), the human-text label shape
(which keeps its own contract), composite iterables, type
values, and generic multi-name results.
Uncovered type-switch variants locate a point at the switch
start in `src/semantic/stmt.odin`, promoting the existing
`type_switch_unhandled` corpus case to a strict-compare pass.
One driver span pin, no new tests needed. Deliberately out of
scope: value-switch exhaustiveness (Thor stays silent),
variant type naming (`the operand type` vs `^int`), composite
iterables, type values, and generic multi-name results.
Duplicate parameters report once in `src/driver/body.odin`:
names already noted in the walk skip redeclaration in the
body scope, so the signature scope owns the single finding
while the first binding still resolves body uses. One driver
test with one corpus regression (1270 cases). Deliberately
out of scope: named-result shadowing wording (the reference
reports direct shadowing, Thor a redeclaration), composite
iterables, type values, and generic multi-name results.
Body-walk cleanup frees the walker's own array headers in
`src/driver/body.odin`: the walk appends names, blocks, cases,
and labels through its own headers, so freeing the
construction-time locals double-freed the original backing
past eight elements and crashed the checker on any ninth
parameter, local, block, case, or label. Five driver tests
with two corpus regressions (1274 cases). Deliberately out
of scope: procedure-type aliases (which never resolve at any
size), composite iterables, type values, and generic
multi-name results.
Wide shapes check past the old small caps: `$` detection in
`src/driver/resolve.odin` scans without a collection cap
(child collection still caps at sixty-four per node with the
unchecked path beyond), so nine-parameter procedures,
nine-member aggregates, and large enums no longer skip
silently; enum stepping and fit checks in
`src/semantic/aggregate.odin` run textually for small signed
decimals instead of burning big-arithmetic scratch per
member, and allocation failures propagate as errors rather
than misreporting `SEM004`. Three semantic tests with four
corpus regressions (1274 cases). Deliberately out of scope:
lists wider than sixty-four children in resolve-collected
positions, seventeen or more names in one declaration,
thirty-three or more signature declarations, procedure-type
aliases, the stricter huge-enum overflow, composite
iterables, type values, and generic multi-name results.
Untyped-string conversions toward enum goals suggest members
in `src/semantic/aggregate.odin`: declaration, assignment,
argument, return, and case emitters attach `Did you mean?`
notes listing members in declaration order (ten shown, then
`... and N more ...` once ten or more exist), while every
other source keeps its exact head-only shape. Two semantic
tests with three driver tests and one corpus regression
(1275 cases). Deliberately out of scope: large-enum member
order (the reference iterates its member table, so order
past eight members is nondeterministic and Thor lists
declaration order), assignment and case goal spellings (which
render the domain fallback instead of the nominal type),
value-switch exhaustiveness (Thor stays silent), casts
(which keep their representability shape), composite
iterables, type values, and generic multi-name results.
Index and slice findings locate at the offending part in
`src/semantic/select.odin`: bound findings at the bound
expression, base-target failures at the base expression, and
slice-order findings at the closing bracket (one before the
subscript end), with the whole subscript span kept as the
caller anchor only; the driver passes the already-owned
index, base, low, high, and base node spans, so no new
allocations enter the checking path. Byte-exact against
`odin check -file -json-errors`, including the call-arity
finding at the call followed by the order finding at the
bracket for `s[2:two(1)]`. Three driver span pins plus the
re-sequenced gate test; the existing index/slice corpus
cases (including `call_gate_slice_order` at the bracket and
`call_gate_slice_bounds` at the call) already pin the new
positions strictly. Deliberately out of scope: the second
`Invalid slice indices [3>2]` finding when a bound already
failed (Thor omits it), composite iterables, type values,
and generic multi-name results.
Non-struct composites check entries in `src/driver/select.odin`
with `SEM027` shapes from `src/semantic/aggregate.odin`: fixed
arrays convert positional values toward the element type with
per-entry bounds, whole-literal short counts, constant-integer
designators (wrapping sixty-four-bit key parse, entry-span
bounds, repeats naming the literal kind), and poisoned entries
filling their slots while later entries keep checking; slices
check the same without counts; maps convert keys and values
with positional entries rejected. Type-expression heads that
never evaluate as values resolve their type directly, and every
array, slice, and map literal keeps the unchecked result path,
so clean literals behave exactly as before. Variable
declarations report a type name used as a value (`SEM016` with
the inference note for `:=`, head-only when annotated) while
aliases and blank uses keep the established behavior; call
arguments carry the same mark into the existing `SEM015`
assign-a-type shape (`Cannot assign 'S', a type, to a procedure
argument`). One semantic test with twenty-one driver tests and
five corpus regressions (1280 cases). Deliberately out
of scope: the not-constant follow-on for bad composite constants
(Thor reports the entry error only; good array constants still
check clean), `int{1}`-style non-aggregate literals (Thor keeps
the undeclared-name shape), bare composite-literal `for`-`in`
headers (both reject at parse stage with the same count/line/
column, but Thor reports its `PAR049` house style at 25-26 while
the reference reports `Syntax Error: Expected 1 expression` at
the `}` point; parenthesized composite iterables match), the
dynamic-literals feature gate (Thor checks map literals
unconditionally), and generic multi-name results.
Shift failures locate at the offending operand in
`src/semantic/operator.odin`: count failures (negative,
unsigned, range, truncation) at the right-hand amount span and
left-hand failures at the left span, following the existing
`check_binary_wide` operand spans with no driver changes; only
result fitting keeps the operator span. One semantic routing
test with four driver span pins and two corpus regressions
(1282 cases). Deliberately out of scope: silent truncation of
untyped float counts in inferred positions (Thor range-errors
where the reference folds and accepts), const-decl float counts
(which need const-context strictness Thor cannot thread yet),
and index-position shifts (Thor's index evaluator never runs
shift checking, so it stays silent where the reference rejects).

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
  - Progress (file-scope `when` selection done; runtime `if` scopes still
    open): file `when` chains/`do`/nested selections check only the taken
    branch with reference-measured `ODIN_OS`/`ODIN_ARCH`/`ODIN_DEBUG`/
    `ODIN_ENDIAN` constants, non-constant/non-boolean wordings, and phased
    fixpoint selection. See
    [file-conditional-selection](file-conditional-selection.md).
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
  - Progress (file-scope block/import declaration checking done; library
    path resolution, attributes, ABI validation still open): named blocks
    match file foreign imports, signatures/vars check, rejected shapes
    report reference wordings, brace-list paths check to constant strings.
    Procedure-scope blocks check inline too (selection, signatures/vars,
    control wording, local import placement finding). See
    [file-conditional-selection](file-conditional-selection.md).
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
