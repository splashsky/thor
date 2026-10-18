# Internal implementation notes

See [Frontend remaining work](frontend-todos.md) for the ordered checklist from
the remaining grammar obligations through semantic checking, default reachability/
DCE, and the validated typed IR handoff.

Reachability and dead-code elimination must be default, first-class compiler
capabilities in every normal build mode. Correctness remains first: explicit
roots, dependency graphs, effect/trap preservation, and reference-required checking
must guide the design from semantic analysis through linking. See
`reachability.md` for the implementation plan; no liveness analysis is implemented
yet. Lexical and syntax stages preserve all source information for those analyses.

The repository has component contracts, dependency enforcement, a differential
harness, and source/diagnostic foundations. No compiler command is provided, and
the repository never forwards compilation to the reference as an implementation.

The raw lexical milestone is implemented: measurement/scanning into caller-owned
arrays, complete source spans and trivia, keyword/symbol recognition, Unicode
identifiers, literal token forms, nested comments, encoding checks, and structured
lexical diagnostics. Lexer tests cover all byte values, repeatable mixed inputs,
buffer failure atomicity, and allocation freedom. See `lexing.md` for scope and
the parser/literal-decoding sequence.

Parser input normalization and exact literal decoding are implemented. Normalized
tokens preserve raw origins and synthesized separator provenance, with continuation
checks and atomic output sizing. A dedicated literal component owns text/rune
values and target-independent base/coefficient/exponent descriptors. Its numeric
representation avoids host integer/float rounding and retains caller-owned digits.
Value diagnostics, raw/multiline newline rules, exact indentation, surrogate
replacement, and header comment/tag behavior have focused tests and corpus cases.
See `parser-input.md` for scope and remaining parsing work.

Immutable syntax storage and structural declaration outlining are implemented.
Trees copy tokens/nodes behind opaque ownership, validate preorder/containment,
and expose allocation-free value queries and child/sibling traversal. Outlines
record package/import/name/type/value structure, preserve other regions and raw
origins, report deterministic structural errors, and propagate upstream errors.
All declarations and conditional bodies remain available for default, first-class
reachability/DCE. Outlining alone does not parse expression/type/statement grammar:
region presence or a structurally clean outline cannot authorize compilation. See
`syntax-outlines.md` for validation, scope, and the next grammar milestone.

Operator expression parsing now expands selected value ranges into preorder nodes
with explicit precedence/associativity, grouping, unary operators, implicit
selectors, contextual ranges, conditional forms, and `or_else`. Reusable opaque
scratch keeps parsing iterative and allocation-free, including 2,000 nested groups
or unary operators. Buffer/allocator failure and 512 generated token streams have
focused checks. Other expression grammar remains an explicit counted region, never
an acceptance signal or an unsupported-feature source error. Driver composition
tests verify raw-origin literal decoding, caller-owned digits/text lifetimes, and
value errors after grammar success. See `expressions.md` for scope and sequencing.

Postfix parsing now covers calls with positional/named/prefix-spread arguments,
dot/arrow selectors, index/slice/matrix subscripts, dereferences, inferred
assertions, and optional-result return/break/continue forms. Private frame context
isolates call newline rules and subscript range restrictions while preserving
iterative parsing, atomic outputs, and source/raw origins. Recovery remains valid
across immutable syntax storage. Reference fixtures record argument and subscript
effects, early exits, and malformed forms. See `postfix.md` for scope and evidence.

The type entry point now reuses the grammar workspace and publication contract for
pointers, slices, arrays, dynamic capacities, maps, distinct forms, and named or
type-producing expressions. Cast/transmute and typed assertions retain destination
syntax and unary/postfix binding without evaluating values. Frame-local newline
contexts distinguish annotations, bounds, groups, and destination parentheses.
Tests cover 2,000 pointer types, 1,000 casts, malformed inputs in both entry modes,
and declaration type-region provenance. See `types.md` for scope and evidence.

Basic struct/union/enum grammar and typed/bare composite literals now share the
iterative grammar workspace. Named fields, tags, variants, enum bases/cases, and
keyed/indexed/range elements retain source order and raw origins. Each list owns
comma/newline policy; type frames stop before literal bodies. Focused recovery,
capacity, ownership, provenance, deep-nesting, and generated-input tests cross the
immutable storage seam. The reference corpus records layout, initializer effects,
range values, file allocation policy, and intended rejections with source
positions. See `aggregates.md` for exact scope and remaining grammar obligations.
The aggregate milestone passed 18 component checks, 108 compiler tests, 23 tooling tests,
and 117 reference cases. Default first-class reachability/DCE still requires
semantic roots, dependency graphs, and effect/trap preservation before removal.

Procedure signatures now record named/unnamed parameters, defaults, variadics,
conventions, and result forms through the same explicit workspace. Procedure
literals retain parsed signatures and separately counted token-only body regions.
A nonzero handle with remaining regions cannot authorize compilation, and body
grammar must be validated in statement context. Signature errors survive partial
publication; complex signature productions retain whole-selection handoffs.
Driver tests verify convention/default decoding through raw origins and caller
storage lifetimes. See `procedures.md` for the seam, scope, and next body work.
The procedure milestone passed 18 component checks, 125 compiler tests, 23 tooling tests,
and 137 reference cases. Default first-class reachability/DCE remains an explicit
semantic/IR obligation before any removal or direct machine emission.

Statement-body entry points now consume exact braced regions into distinct owned
syntax artifacts. Blocks, declarations, assignment/value lists, exits, 'using',
and defer forms retain source order and scope boundaries. Region association uses
source/range provenance without patching tree-local handles. Nested procedure
bodies remain counted obligations. Deep nesting, generated inputs, recovery,
capacity failures, ownership, and literal decoding cross the public seams.
See `bodies.md` for scope and reference effects/checking evidence.
The body milestone passed 18 component checks, 141 compiler tests, 23 tooling tests,
and 158 reference cases. Default first-class reachability/DCE must preserve
unreachable-code diagnostics, deferred effects, and return-value timing.

Conditional statements now retain 'if' initializers, conditions, matching chains,
braced/'do' bodies, and every written branch. Frame-local header context prevents
branch braces from becoming literal suffixes while nested value contexts remain
independent. Recovery and deep/generated inputs cross immutable syntax storage;
driver tests preserve literal ownership and nested body obligations. Reference
cases distinguish effects, scope visibility, and inactive-branch checking.
See `conditionals.md` for exact scope and required semantic distinctions.
The conditional milestone passed 18 component checks, 154 compiler tests, 23 tooling tests,
and 176 reference cases. Default first-class reachability/DCE must preserve
runtime 'if' checking and selected 'when' semantics independently of syntax retention.

Loop statements now retain headerless/condition, three-part, and iteration forms,
including iteration initializers, explicit separators, and braced/'do' bodies.
Frame-local membership context distinguishes iteration bindings from nested value
expressions. Recovery, deep/generated inputs, buffer atomicity, and raw-origin
literal ownership cross immutable syntax and driver seams. Reference cases record
header/defer/continue/post/break effects, repeated numeric upper-bound evaluation,
collection input evaluation, binding rules, and checking of literal-false bodies.
See `loops.md` for scope and semantic obligations. The loop milestone passed 18 component
checks, 165 compiler tests, 23 tooling tests, and 197 reference cases. Default
first-class reachability/DCE must preserve required checking, bound effects, and
validated loop control flow before removing any syntax or typed operations.

Switch grammar now records value/type headers, value initializers, ordered cases,
defaults, case values, and unbraced bodies without selecting branches. Recovery
preserves case delimiters across incomplete expressions/calls/aggregates/signatures/
blocks and ensures failed type operands make progress. Deep/generated input checks,
immutable publication, nested obligations, and owned literal buffers cross the
parser/syntax/driver seams. Reference cases record case/default evaluation,
fallthrough/defer/loop effects, scope, coverage-related constraints, and checking
of unmatched cases. See `switches.md` for scope and evidence. The switch milestone passed
18 component checks, 178 compiler tests, 23 tooling tests, and 221 reference cases.
Default first-class reachability/DCE must preserve required checking, case effects,
and validated branch edges before selection or removal.

Labeled statements now retain explicit declarations, whole-construct attachments,
and independent branch-name provenance for blocks, 'if', loops, and switches.
Context keeps declaration/header roles distinct; recovery retains invalid names,
prefixes, and attachments with findings. Deep/generated input checks, output
atomicity, immutable queries, literal buffers, and nested obligations cross the
parser/syntax/driver seams. Reference cases record nested exits, deferred effects,
'do' separators, optional-result branches, and label scope/namespace constraints.
See `labels.md` for scope and evidence. The label milestone passed 18 component checks,
190 compiler tests, 23 tooling tests, and 245 reference cases. Default first-class
reachability/DCE must preserve required name/target checking, branch edges, and
deferred effects before retention or removal.

Polymorphic procedure syntax now retains type/bound patterns, compile-time names,
specialization syntax, and ordered 'where' constraints through the same iterative
workspace. Constraint context remains independent of nested value expressions;
defined bodies remain separately counted obligations. Recovery, deep/generated
inputs, buffer atomicity, immutable syntax, and owned literal values cross the
parser/syntax/driver seams. Reference cases distinguish declaration-time checks
from checks required after instantiation, including unused templates and false
constraints. See `polymorphic-procedures.md` for scope and evidence. This milestone
passed 18 component checks, 202 compiler tests, 23 tooling tests, and 268 reference
cases. Default first-class reachability/DCE must preserve required checking at
the correct time and retain specialization dependencies before removal.

Record headers now retain plain/'$' parameter lists, specialization syntax,
defaults, and constraints with explicit record-specific list rules. Unnamed
fields retain written types without fabricated names or colons. Bare composite
constraint operands remain distinct from suffix/body braces. Recovery advances
after invalid types; deep/generated inputs, atomic publication, immutable trees,
nested body regions, and independent decoded literal buffers cross the seams.
Reference cases distinguish declaration/default checks from instantiated field/
constraint checks and preserve unnamed-field initializer effects. See
`record-headers.md` for scope and evidence. This milestone passed 18 component checks,
213 compiler tests, 23 tooling tests, and 290 reference cases. Default first-class
reachability/DCE must preserve required checking timing, specialization edges,
all initializer effects, and explicit layout obligations before removal.

Specialized type grammar now retains matrix dimensions/elements, bit-set domains/
backing types, and bit-field backing types plus named fields/widths/tags. Local
newline/range/header context and explicit annotation omissions preserve checking
obligations without evaluating constants or choosing packing/layout. Recovery,
deep/generated inputs, atomic publication, immutable syntax, and independently
owned decoded literals cross the parser/syntax/driver seams. Reference fixtures
cover arithmetic/set/field behavior, initializer call order, unused ordinary type
checking, and checks deferred until generic instantiation. See
`specialized-types.md` for scope and evidence. This milestone passed 18 component
checks, 224 compiler tests, 23 tooling tests, and 315 reference cases. Default
first-class reachability/DCE must preserve required checking timing, omissions,
specialization dependencies, and all initializer effects before removal.

Aggregate header tags now retain ordered names/arguments between record parameters
and constraints/body. Per-frame recognition, alias/duplicate/conflict checks,
warning severity, and local hash/newline/brace boundaries preserve source roles
without choosing layout or evaluating alignment. Recovery, deep/generated inputs,
atomic warning capacities, immutable artifacts, raw-origin literals, and rendered
diagnostics cross the parser/syntax/driver seams. Corpus expectations bind severity,
message, and source position on successful warning checks as well as rejections.
Reference cases distinguish required generic-declaration alignment checks from
validation deferred until instantiation and preserve initializer effects. See
`aggregate-tags.md` for scope and evidence. Verification passes 18 component checks,
235 compiler tests, 25 tooling tests, and 340 reference cases. Default first-class
reachability/DCE must preserve required warnings/errors, checking provenance,
representation obligations, and all initializer effects before removal.

Procedure suffix tags now retain ordered names after constraints and before
independent bodies. Private frame-local recognition checks names, duplicates,
opposite checking policies, and procedure-type restrictions without binding result
types or selecting runtime policy. Single-result constructors, local newline/hash
boundaries, deep/generated recovery, atomic outputs, and immutable artifacts cross
the parser/syntax/driver seams. Reference cases cover optional calls, allocator
errors, checking tags, and required signature checks versus nested body checks
deferred until generic instantiation. See `procedure-tags.md` for scope and
evidence. Verification passes 18 component checks, 245 compiler tests, 25 tooling
tests, and 368 reference cases. Default first-class reachability/DCE must preserve
required diagnostics, checking-policy scope/provenance, all effects, and traps.

Procedure parameter prefixes now retain ordered hash/name entries before names or
unnamed types; signature 'using' shares that list layout. Private recognition and
per-list permission/repetition checks preserve type-directive obligations and
local newline rules. No alias/capture/constant/conversion/ABI policy is inferred
from syntax. Deep/generated recovery, atomic publication, immutable artifacts,
raw-origin prefixes, and independent default/body literals cross the seams.
Reference cases distinguish declaration checks on unused generics, nested checks
deferred until instantiation, and call-time constant-argument checks. See
`parameter-prefixes.md` for scope and evidence. Verification passes 18 component
checks, 255 compiler tests, 25 tooling tests, and 402 reference cases. Default
first-class reachability/DCE must preserve required diagnostics, checking
provenance, explicit policy/ABI obligations, effects/traps, and address escapes.

Shared signature names now retain later prefix lists in explicit binding wrappers,
separately from leading declaration prefixes and ordinary names. Private prefix
parsing returns explicit values; list-local repetition, permission placement,
missing bindings, subsequent-declaration restrictions, and unnamed 'using' checks
preserve reference behavior without establishing semantic policy. Deep/generated
recovery, atomic publication, immutable artifacts, binding/metadata raw origins,
and independent default/body digits cross the seams. Reference cases distinguish
leading constant/alias checks from ignored later prefixes and required generic
checking timing. See `shared-names.md` for scope and evidence. Verification passes
18 component checks, 263 compiler tests, 25 tooling tests, and 426 reference cases.
Default first-class reachability/DCE must preserve applicability/checking provenance,
required diagnostics, effects/traps, and address escapes before removal.

Attributes on local declarations now retain ordered shorthand/grouped chains,
named value entries, and explicit declaration attachment. Local newline/separator
rules, invalid attachment recovery, deep/generated inputs, atomic publication,
immutable artifacts, nested regions, and independent attribute/initializer literal
buffers cross the parser/syntax/driver seams. No semantic policy flags or roots
are inferred from metadata names. Reference cases distinguish required syntax
checking in unused generic bodies from checks deferred until instantiation, and
retain duplicate-processing provenance and call effects. See `local-attributes.md`
for scope and evidence. Verification passes 18 component checks, 272 compiler tests,
25 tooling tests, and 455 reference cases. Default first-class reachability/DCE
must preserve required checking/order/provenance, effects/traps, and address escapes
before any retention/removal decision.

File outlines now attach ordered attribute chains to ordinary value/import
declarations or whole foreign regions. Entry values retain independent grammar
ranges, avoiding accidental full-grammar claims or mixing metadata and bindings.
Synthetic/explicit separator boundaries, recovery, deep/generated inputs, atomic
publication, and allocation-free calls cross immutable syntax storage. Driver
tests compose separate expression artifacts and owned literal digits while keeping
nested body obligations. Reference cases distinguish configured metadata policy,
duplicate checking order, ignored metadata values, unused initializer omission,
and retained initializer effects. See `file-attributes.md` for scope and evidence.
Constraint commas retain whole attribute-group grammar handoffs before publication.
Verification passes 18 component checks, 282 compiler tests, 25 tooling tests, and
482 reference cases. Default first-class reachability/DCE must preserve required
checking provenance, explicit roots, effects/traps, and address escapes; apparent
file-level effects alone do not establish initialization roots.

Foreign declaration entry points now retain keyword/library roles, single literal
or braced expression paths, and counted foreign-body regions through the shared
grammar workspace. Recovery, exact/atomic capacities, opaque handoffs, upstream
errors, deep/generated input, and cross-entry reuse preserve immutable artifacts.
Driver tests compose attributed outline regions and owned decoded path bytes while
keeping literal diagnostics and body obligations independent. Reference cases
distinguish unused library omission from required unused path/signature checks and
inactive 'when' selection. See `foreign-declarations.md` for scope and evidence.
Verification passes 18 component checks, 291 compiler tests, 25 tooling tests, and
523 reference cases. Default first-class reachability/DCE must preserve checking/
selection provenance, explicit symbol-to-library edges and roots, address escapes,
effects, and traps before any retention or removal.

Foreign-body entry points now retain explicit file/procedure placement, ordered
foreign declarations, attributes, all 'when' branches, and independent nested
procedure regions. Private per-frame context distinguishes direct items from
conditional contents; grammar avoids eager selection-dependent foreign policies.
Recovery, atomic capacities, invalid scope, deep/generated input, cross-entry
reuse, immutable artifacts, and owned literal buffers cross the public seams.
Reference cases distinguish required syntax/placement from selected declaration
checks and ignored foreign conditional statements. See `foreign-bodies.md` for
scope and evidence. Verification passes 18 component checks, 300 compiler tests,
25 tooling tests, and 559 reference cases. Default first-class reachability/DCE
must preserve explicit checking/selection/placement provenance, symbol/library
dependencies, roots, effects/traps, and address escapes before removal.

Type directives now retain '#type', '#simd', '#soa', '#row_major', '#column_major',
and '#sparse' with ordered hash/name/operand roles; see `type-directives.md`.
Helper types form distinct boundaries, constructor-shape findings remain eager,
and semantic policy replacement/layout/element checks retain separate obligations.
Parameter prefixes, local newline rules, composite suffixes, nested body regions,
literal ownership, opaque handoffs, and failure-atomic publication remain explicit.
Eight parser and two driver tests add deep/generated stress and independent
artifact/value lifetime evidence. Forty-five original corpus additions bring
verification to 18 component packages, 310 compiler tests, 25 tooling tests, and
604 reference cases. Candidate compatibility remains unmeasured. Default first-class
reachability/DCE must preserve constructor-versus-instantiation checking provenance,
nested policy order, initializer effects, storage behavior, traps, and roots.

Basic directive operands now preserve seventeen query/assertion/input spellings
as hash/name nodes with ordinary call grammar; see `basic-directives.md`.
Direct '#assert'/'#panic' statements retain mandatory call boundaries and existing
foreign placement checks. Eight parser and two driver tests cover contexts,
handoffs, exact capacities, independent ownership, literal findings, 2,000 nested
calls, and 1,024 generated streams. Forty-seven original corpus additions bring
verification to 18 component packages, 320 compiler tests, 25 tooling tests, and
651 reference cases. Candidate compatibility remains unmeasured. Default first-class
reachability/DCE must retain required compile-time checks and external-input
dependencies separately from runtime roots/effects, including generic, selected
branch, and foreign conditional provenance.

Checking policies now retain the four bounds/type-assertion spellings through
statement/value wrappers; see `checking-directives.md`. Eager applicability,
duplicate/conflict findings, constant declarations, and empty/newline attachments
remain distinct from effective semantic policy. Label, attribute, foreign-item,
and defer consumers follow explicit target roles without bypassing constraints.
Eight parser and two driver tests cover ownership, exact capacities, scratch reuse,
2,000 nested policies/scopes, and 1,024 generated streams. Fifty-six original corpus
additions bring verification to 18 component packages, 330 compiler tests,
25 tooling tests, and 707 reference cases. Candidate compatibility remains
unmeasured. Default first-class reachability/DCE must preserve nested overrides,
required check suppression, generic/selection provenance, unrelated compile-time
assertions, literal findings, effects/traps, and explicit roots/dependencies.

Partial switch/literal and reverse iteration grammar now retain ordered directive
roles, both label placements, checking-wrapper traversal, and explicit attachment
findings; see `control-directives.md`. Eight parser and two driver tests add
ownership, exact capacities, scratch reuse, 2,000 nested statement/literal wrappers,
and 1,024 generated streams. Sixty-four original corpus additions bring verification
to 18 component packages, 340 compiler tests, 25 tooling tests, and 771 reference
cases. Candidate compatibility remains unmeasured. Default first-class reachability/
DCE must preserve unmatched continuation, reference return-completion rules,
enum-array zero initialization, required empty-loop checking, iteration/input
effects, labels, defer order, generic/selection provenance, traps, and explicit roots.

Unroll loop grammar now retains optional arguments, zero-to-two bindings, input,
and body in a distinct artifact; see `unroll-loops.md`. Eight parser and two driver
tests cover exact capacities, ownership, recovery, foreign/checking contexts,
'for'-anchored 'do' lines, 2,000 nested loops, and 1,024 generated streams. Seventy-one
original corpus additions bring verification to 18 component packages, 350 compiler
tests, 25 tooling tests, and 842 reference cases. Candidate compatibility remains
unmeasured. Default first-class reachability/DCE must retain required empty-loop
checking, explicit expansion/instantiation provenance, one-time input evaluation,
values/indices, branch restrictions, per-iteration defer effects, traps, and roots.

Call-policy directives now retain '#force_inline', '#force_no_inline', and
'#must_tail' as ordered statement/value wrappers around procedure calls and
procedure literals; see `call-policies.md`. Same-line binding, grouped and
trailing operands, stacked repeats and mixed policies, missing/empty/newline/
non-call attachments, and the opposite-inlining conflict carry eager findings,
while convention and tail-call applicability stay deferred to semantic checking.
Seven parser tests and one driver test add layout, binding, conflict, atomicity,
ownership, deep-nesting, and generated-input coverage; eleven original corpus
additions bring verification to 18 component packages, 358 compiler tests,
25 tooling tests, and 853 reference cases. Default
first-class reachability/DCE must preserve required checking, call effects,
and explicit roots independently of policy spelling.

Value-context `proc` followed by same-line braces now parses into ordered
`Procedure_Group` nodes; see `procedure-groups.md`. Entries keep source order
for later overload resolution, with strict comma separation, trailing-comma and
trailing-newline tolerance, and eager empty/separator/entry findings; duplicate
and membership checks stay deferred to semantic analysis. Seven parser tests
and one driver test add layout, provenance, atomicity, deep-input, and
generated-input coverage; nine original corpus additions bring verification
to 18 component packages, 367 compiler tests, 25 tooling tests, and 862
reference cases.

Mixed declaration forms keep the reference names-first reading across shared,
inferred, lone, and defaulted parameters, results, and fields; see
`attribute-groups.md`. Whole-group attribute regions with top-level 'where'
constraints now discharge through a dedicated entry into entries and parsed
values, with comma ownership decided by value grammar rather than structural
guesses. Lockdown tests, entry and driver composition tests, and new corpus
regressions cover both halves.

File-level `when` selections now outline into ordered `When_Statement` nodes
with condition regions and branch bodies instead of opaque regions; see
`file-when.md`. Else-`when` chains nest as alternatives, conditions stay
token-only obligations for the expression entry, and branch bodies reuse the
shared file-item rule for declarations, attributes, foreign regions, imports,
and nested selections. Placement findings cover imports in branches,
statements at file scope, missing conditions and bodies, and `do` line
policy; composite-literal conditions validate without guessed boundaries.
Ten parser tests and one driver test add structure, recovery, deep-nesting,
and literal-ownership coverage; seven original corpus additions bring
verification to 18 component packages, 389 compiler tests, 25 tooling tests,
and 876 reference cases. Default first-class reachability/DCE must preserve
required checking on every branch, selection provenance, effects/traps, and
explicit roots independently of which branch would be selected or emitted.

Full-unit grammar discharge now walks every region obligation of an outlined
file through its entry with an explicit caller-bounded worklist; see
`full-unit.md`. Values, types, bodies, foreign headers and bodies, and
constrained attribute groups keep their entries; import paths stay package
policy; directives, statements, and unrecognized regions stay opaque.
Literal leaves decode into caller pools, and caller buffer exhaustion fails
the gate without hiding findings. Seven driver tests cover clean, recovered,
and opaque units, foreign/attribute/selection composition, value errors,
import skipping, and capacity bounds, bringing verification to 18 component
packages, 396 compiler tests, 25 tooling tests, and 876 reference cases.
Semantic input requires a complete unit with no errors; the gate proves
grammar and decodability only.

Owned package inputs now assemble caller-supplied files without filesystem
access; see `package-inputs.md`. Clause consistency is per directory,
duplicates fail only on locally certain alias and path collisions, and
import cycles fail through deterministic depth-first search over lexically
resolved relative imports. Unused and external imports are never errors.
Eight driver tests add collection, collision, mismatch, cycle, and capacity
coverage; three original corpus additions bring verification to 18 component
packages, 404 compiler tests, 25 tooling tests, and 879 reference cases.
File selection, build tags, discovery, and loading remain open before
semantic checking.

File and build-tag selection now evaluates `#+build` constraints against an
injected target configuration; see `file-selection.md`. Comma-separated
words OR, lines AND, `!` negates platforms, and `ignore` never holds even
negated, all established by reference probes including the `!ignore`
exclusion. Unknown words and malformed lines are hard errors with
word-precise spans; excluded files vanish silently; misplaced tags are
rejected at outline time with `PAR141`. Six driver tests with injected
configs, two parser tests, and seven host-independent corpus additions
bring verification to 18 component packages, 412 compiler tests, 25 tooling
tests, and 886 reference cases. Discovery, loading, and validation remain
open before semantic checking.

Request validation now checks injected identity and target policy before
any checking; see `request-validation.md`. Display names, suffix shape,
target completeness, and input usability fail under distinct codes with
configuration taking precedence, while empty versions stay legal and output
policy stays with later commands. Six driver tests bring verification to
18 component packages, 418 compiler tests, 25 tooling tests, and 886
reference cases. Discovery and loading through platform capabilities remain
open before semantic checking.

Source snapshots own copied names/bytes and line indexes behind opaque handles.
They validate bounds and map offsets to scalar and byte columns, including EOF,
CRLF, BOM, combining marks, and malformed bytes. Allocation-failure injection
covers cleanup at every allocation point. Immutable queries do not allocate.

Structured messages validate their stable codes and source references, compare
by explicit deterministic keys, and render into caller-owned buffers without
allocation or I/O. Rendering includes secondary locations, notes, help, severity,
and control-byte escaping. Buffer or validation failure does not publish partial
output. The component text format is independently tested; it is not yet wired
to a compiler CLI or asserted as reference-compatible presentation.

Reference and self-test reports validate corpus expectations and harness behavior
only. Candidate compatibility remains unmeasured until a distinct compiler is
supplied. The corpus is a seed, not exhaustive evidence of language compliance.

Next compose the remaining file-level directives, settle expression-statement
policy at file scope, and publish a distinct full-unit parse result with
focused grammar and recovery tests before semantics and typed IR.
Choose and document the first explicit target/ABI before encoding machine code.
Extend the corpus with each semantic addition. Keep accepted public contracts
narrow; add APIs when their ownership and failure semantics are testable.

Platform filesystem capabilities now back source discovery and loading;
see `filesystem-capabilities.md`. `File_System` in `src/platform/files.odin`
exposes `list_directory` (one level, byte-sorted, caller buffers, symlinks
never followed), `read_file` (exact bytes, EOF as clean termination,
oversize as `Too_Large`), `canonicalize_path` (absolute identity, forward
separators, idempotent), and `hash_bytes` (FNV-1a 64 with known vectors).
Six-class `File_Error` fails closed; adapter-internal allocations release
before return. Eleven tests run the real adapter against per-test scratch
directories under the runner's memory tracker. The allowlist gains
`core:io` (EOF discriminant only) and `core:os` for platform, plus
`core:os` for driver tests.

Source discovery routes one package directory through the injected
capability; see `source-discovery.md`. `discover_sources` lists,
canonicalizes, reads, and digests regular files in deterministic identity
order into caller buffers, recording the canonical root, skip counts,
truncation, and the first platform failure. Lookup stays pure inside
`assemble_package`. Seven driver tests cover empty, mixed, missing, and
exhausted inputs. Verification stands at 18 component packages, 436
compiler tests, 25 tooling tests, and 886 reference cases. Search paths,
external targets, and compile-time reads outside the discovered set remain
open before semantic checking.

Import search paths resolve without filesystem access; see
`search-paths.md`. `resolve_imports` anchors relative spellings at the
package root and `collection:rest` spellings at configured directories,
cleans dot segments lexically, and fails absolute spellings, malformed
rests, unconfigured collections, and root escapes closed with `PKG008` /
`PKG009` findings on the import's own span. Fourteen reference probes pin
the rule table: absolute-before-collection precedence, last-segment
default names, per-directory clause consistency, unnamed-repeat
redeclares, and `@(private)` as a selector-level visibility check for
Milestone 4. Ten driver tests bring verification to 18 component
packages, 446 compiler tests, 25 tooling tests, and 886 reference cases.
Feature/style policies beyond build tags and backslash separator policy
stay open.

The semantic/liveness seam is designed before either side is implemented;
see `semantic-liveness-seam.md`. One package owns one opaque artifact with
artifact-scoped IDs; checking obligations, provenance, and liveness
evidence stay separate by construction; `lower` owns the only
semantic-to-IR translation against a published error-free artifact plus an
explicit retained set. The artifact foundation in
`src/semantic/artifact.odin` owns scope, symbol, type, constant, and
checked-expression tables with offset-based name pooling, exist-before-
reference ordering, fail-closed appends, and sealing publication
validation. Ten semantic tests bring verification to 18 component
packages, 456 compiler tests, and 25 tooling tests. Collection, lookup,
type identity, and constants build on these ownership rules next.

Checking obligations and provenance are explicit artifact records; see the
seam proposal. `artifact_obligation` files ordinary, generic,
instantiation, selected, inactive, and foreign checks in source order with
inline provenance (source text, instantiation site, selection branch,
import edge, configuration) and a referenced flag that never gates
checking. Table order is the diagnostic order, independent of roots. Five
more semantic tests bring verification to 18 component packages, 461
compiler tests, and 25 tooling tests. Declaration collection and name
lookup come next on the same ownership rules.

Declaration collection and name lookup resolve over the artifact; see
`name-lookup.md`. `lookup_name` walks scopes inside out with shadowing and
order-independent tables while blank names never resolve. `using` edges
contribute one level in edge order with earlier-target ordering (cycles
impossible by construction) and foreign-private filtering from reference
probes: collisions are never silent, so `validate_names` reports `SEM001`
direct, `SEM002` direct-against-using, and `SEM003` using-against-using
with previous locations as labels. Eight more semantic tests bring
verification to 18 component packages, 469 compiler tests, and 25 tooling
tests. Type identity and construction come next.

Type identity covers builtins, aliases, distinct bindings, pointers,
slices, arrays, and maps; see `type-identity.md`. Constructors mint fresh
IDs with exist-before-reference ordering; `type_identity` resolves alias
chains while `types_equal` compares canonical structure. Pointer-sized
integers resolve against the explicit target description. Four more
semantic tests bring verification to 18 component packages, 473 compiler
tests, and 25 tooling tests. Aggregates and procedure types need
member/signature storage next.

Aggregates and procedure types complete type identity; see
`type-identity.md`. Structs and unions build over member scopes with
fields as ordinary symbols (duplicates and lookup reuse `SEM001` and the
scope machinery), and procedure types carry parameter/result scopes with
opaque conventions. Identity stays nominal for separately declared
aggregates and signatures per a new reference probe, while aliases remain
transparent. Two more semantic tests bring verification to 18 component
packages, 475 compiler tests, and 25 tooling tests. Exact constants come
next.

Exact constants evaluate over canonical text with bigint scratch
arithmetic; see `exact-constants.md`. Creation composes literal digit
values without re-lexing; add/sub/mul/div promote and normalize while quo
truncates, rem takes the dividend sign, mod floors, and shifts are
arithmetic with guarded counts. Comparisons cross-multiply exactly;
conversions constrain integers to target widths with overflow errors,
report rationals as truncation in the reference shape, and round floats
to nearest even with subnormals. Eight more semantic tests bring
verification to 18 component packages, 483 compiler tests, and 25 tooling
tests. Aggregate and member checking comes next.

Aggregate and member checking closes Milestone 3: enums sequence from the last good value with base conversion (`SEM004`), union variants record as blank symbols with duplicate (`SEM005`) and `#shared_nil` (`SEM006`) checking, bit sets store relative widths with a 128-bit default cap, tag policies validate once (`SEM007`), array counts split negative from shape errors (`SEM008`), and layout answers from explicit primitive extents plus the target description, never the host. Thirteen aggregate tests bring the semantic suite to 50 passing with the full gate and all 25 tooling tests green. Language checking (Milestone 4) comes next.

Milestone 4 operator slice probed: typed operands never convert implicitly (`Mismatched types in binary expression`), untyped values convert on use, constant division by zero and typed overflow are errors, shifts take any integer count but reject negatives, `%` and shifts are integer-only (constant `1.5 << 1` crashes the reference backend, so our checker will reject float shifts), strings compare lexicographically, and typed float arithmetic constant-folds with correctly-rounded exact semantics (verified `f32(0.1)+f32(0.2)` to the bit). Overflow folds to infinity. Implementation next.

Milestone 4 operator slice implemented in `src/semantic/operator.odin` (`check_binary`/`check_unary`, seventeen tests, semantic suite 66/66 with the full gate green). Probes corrected two early readings: finite typed-float overflow rounds to a signed infinity (`big + big` reads back `0x7F800000`) while untyped overflow fails at the typed conversion, and booleans unify by typedness (pairs take numeric/integer-only errors or fold equality; typed-against-untyped converts the untyped side; typed clashes mismatch; shifts convert untyped boolean sides). `inf - inf` folds to the reference's negative quiet NaN (`0xFFC00000`), and `1.5 << 1` stays rejected since it crashes the reference backend. Wording that quotes reference source or type spellings is a documented delta in `operator-checking.md`; failure partitions match in every probed case. Selectors, indexing, casts, calls, and statements come next.

Milestone 4 string slice implemented: `Constant_Kind.String` with raw-byte pool storage, `Untyped_String` classification, constant-only concatenation with typed-side-wins results, byte-wise comparison folding, and boolean-identical unification with quoted value rendering (`'"a"'`). Bitwise `&`/`|` on strings take the integers/booleans/bit-sets diagnostic, and `&&`/`||` use a dedicated `with boolean expressions` message while exactly-one-boolean sides convert. Five string tests bring the operator suite to 22 with the semantic suite at 71/71 and the full gate green. Selectors, indexing, casts, calls, and statements come next.

Milestone 4 selection slice implemented in `src/semantic/select.odin` (`check_select`/`check_index`, six tests, semantic suite 77/77). Struct fields resolve through one pointer dereference with `using` promotion in edge order and external-private hiding; unions, double pointers, and scalars report the missing field. Index conversion targets `int` with overflow failures, rationals fail as truncation in the reference rendering, and constant bounds check negativity always and length for arrays only, since string and slice overruns trap at runtime. Maps convert untyped keys toward the key type and require equality when typed. Array swizzles and slice expressions stay deferred with probe evidence in `select-checking.md`. Casts, calls, and statements come next.

Milestone 4 slice-expression slice implemented in `src/semantic/select.odin` (`check_slice`, two tests, semantic suite 79/79). Optional bounds convert like indices with inclusive limits against known lengths, each failing bound reports independently, constant bounds check order with `Invalid slice indices: [low > high].`, and constant strings fold in range while out-of-range slices stay for the runtime trap. Order cascades after failed bounds are intentionally not reproduced. Swizzles, casts, calls, and statements come next.

Milestone 4 cast slice implemented in `src/semantic/cast.odin` (`check_cast`/`check_transmute`, five tests, semantic suite 84/84). Numeric casts fold representable constants and reject overflow, fractional, and mistargeted values; booleans pass runtime integers only; strings convert from u8 slices; enums convert through their base unchecked; pointers route through unsigned pointer-sized integers with `uint` accepted as a documented structural delta. Transmutes check explicit sizes with fat-pointer headers and never fold. Calls, declarations, and statements come next.

Milestone 4 call slice implemented in `src/semantic/call.odin` (`check_call`/`check_call_group`, twelve tests, semantic suite 96/96). Positional and named arguments bind in order with exact-count overflow, per-name unknown/duplicate errors, first-missing reporting, and multiple diagnostics per call; defaults fill missing trailing parameters with a score penalty. Typed arguments must equal the parameter type while untyped constants convert with representability enforced, scoring exact defaults before same-domain before cross-domain conversion. Groups flatten in declaration order, trial silently with diagnostic rollback, and take the unique lowest score; empty and tied groups fail with the group diagnostic. Call conversions needed their own `SEM015` emitter rather than the operator slice's `SEM009` one, and truncation renders decimals (`'3.0/2'`). Swizzles, declarations, and statements come next.

Milestone 4 declaration slice implemented in `src/semantic/declare.odin` (`check_declare`/`check_assign`, twelve tests, semantic suite 108/108). Arity compares counts once with per-name follow-ups for expanded calls; declared types convert with the shared call rules while `:=` infers defaults and empty lists zero-initialize. Constants require constant values and immutable targets reject assignment. Compounds check validity with compound spellings (no `^=` or `&^=` forms exist) and reuse the operator slice's shift-count and constant-concatenation rules. Two shipped behaviors corrected under new probes: string `+` is constant-only, and shift diagnostics name values against the `[0, 1024]` range with unsigned-only typed counts. Swizzles and statements come next.

Milestone 4 signature slice implemented in `src/semantic/sig.odin` (`check_signature`, six tests, semantic suite 114/114). Bare default identifiers may name anything but another parameter while compound defaults must be constant; every default converts toward its binding type with the shared rules and infers missing types. Result defaults follow the parameter rules word for word, and conventions stay syntax-owned. Signature probes also corrected two shipped wordings: the missing-parameter diagnostic has no trailing period, and the assign family keeps the word value.

Milestone 4 swizzle slice implemented in `src/semantic/select.odin` (`check_swizzle_letters`, three tests, semantic suite 117/117). Arrays swizzle by xyzw/rgba letters bounded by length after the same one-pointer dereference as fields, answering the element type for one letter and a fresh array beyond; bad letters, overlong indices, uppercase, and non-array bases report the missing field with the whole selector quoted. SIMD vectors stay deferred with the vector types.

Milestone 4 return slice implemented in `src/semantic/stmt.odin` (`check_return`, five tests, semantic suite 122/122). Bare returns fill named results while unnamed results, void values, and count mismatches report once; a single value names its domain. Matched values convert pairwise with per-position diagnostics, and mismatched counts skip conversion entirely. The void-call-as-value rule stays with expression checking.

Milestone 4 condition and loop slice implemented in `src/semantic/stmt.odin` (`check_if`/`check_when`/`check_for_in`/`check_for_cond`, six tests, semantic suite 128/128). `if` and `for` take any boolean while `when` takes constant booleans with constantness first. Loops iterate arrays, slices, strings, and maps behind one dereference, answering value/index or key/value types with `rune` for strings; arity reports before iterability. Ranges wait on an expression representation.

Milestone 4 switch and branch slice implemented in `src/semantic/stmt.odin` (`check_switch`/`check_branch`, five tests, semantic suite 133/133). Valued cases convert or match identically with per-value diagnostics; untyped operands infer defaults while tagless switches validate only untyped cases toward boolean. Constant duplicates compare by value category with the first case labeled, and branches validate placement from nesting flags with inline loops counting as outside. Labeled branches stay with name lookup.

Milestone 4 defer slice implemented in `src/semantic/stmt.odin` (`check_defer`, one test, semantic suite 134/134). Anything but a bare value expression may defer; the diagnostic quotes the driver-rendered spelling. Bare values pass as ordinary statements, so the rule is defer-specific.

Milestone 4 body-completion slice implemented in `src/semantic/body.odin` (`check_proc_body`/`body_completes`, four tests, semantic suite 138/138). Sequential bodies complete on any returning or diverging statement; `if` needs an else with both sides completing and never folds constants while `when` folds on the driver's constant; only unconditional loops inherit completion; switches need a default with every case completing. `panic` and no-return calls diverge, `fallthrough` completes in every position, and named-result or void procedures are exempt. Missing returns report `SEM023` at the closing brace with no trailing period. Polymorphism, builtins, and foreign come next.


Milestone 4 declaration correction in `src/semantic/declare.odin` (sixteen tests, semantic suite 142/142). Byte-exact `-json-errors` probes corrected every wording: no trailing periods anywhere, position tails (variable/constant declaration vs assignment), `got` shapes quoting the source spelling with the folded constant, the numeric overflow shape with the violated bound, spelling-rendered constant requirements with the identifier name-site note, poisoned-value suppression with `Invalid declaration value`, and conversion-before-domain compounds. Values now carry driver spellings, folded text, identifier names, and poisoned flags. Two corpus regressions pin the variable tail and the constant requirement. Residual risk: sibling slices' terminal punctuation still rests on plain-text probes.

Milestone 4 value-shape alignment across every value-position slice (seventeen declaration, six return, six switch tests, semantic suite 145/145, corpus 892/892). Shared `-json-errors` probes (`/tmp/refconv3`–`/tmp/refconv11`) replaced the plain-text readings with a quadrichotomy: untyped failures take the `got` shape with no site tail, integer overflow quotes the folded value before the source spelling with the maximum detail, enum goals take the legacy shape quoting the source spelling, and typed mismatches take the `Cannot assign` shape with the position tail (`in a procedure argument`, `in a variable declaration`, `in return statement`, `in assignment`, `in a constant declaration` with the name-site lead note, `in parameter value`, `in a map index`). Bounds carry `, got N`, slice order drops its period, switch mismatch gains its period, slice bounds take driver spellings, and string folds render quoted from unquoted pool text. Named-enum pins cover declare, call, return, switch, and signature defaults; four corpus regressions pin the bound tail, the mismatch period, the map-key tail, and the order wording. Deliberate deltas left open: suggestion second lines, negative-slice wraparound cascades, and the `the operand type` fallback when drivers omit spellings. Polymorphism, builtins, foreign, and reflection come next.

Milestone 4 whole-float acceptance (`const_whole_value` exact division, suite 147/147). Reference probes show whole rationals convert silently everywhere an integer converts: declarations, calls, bounds with canonical integer folds (`a[9.0]` fails as `Index '9.0' is out of bounds range 0..<3, got 9`), casts, and shift counts. Binary fractional shifts fail the range quoting the driver spelling while compound shifts truncate (`'1.5' truncated to 'uint', got 3.0/2`); float left-hand sides shift by scaling the numerator exactly (`1.5 << 1` folds to `6/2`); typed float counts and shifted operands quote their spellings without periods. Rational pool texts stay integer pairs with denominators above one; drivers normalize decimals to lowest-terms pairs. Fixed along the way: a callee-stack lifetime bug in canonical bound text (now borrowed from the diagnostic buffer) and period drops across call arity and shift diagnostics. Reference files with several constant float shifts flip verdicts across identical runs, so the checker deterministically range-checks and the corpus avoids multi-shift fixtures. Follow-ups left open: cast failure multi-line shapes (`Cannot cast ...` plus detail), suggestion lines, and the polymorphism remainder.

Milestone 4 procedure-group multi-line diagnostics in `src/semantic/call.odin` (ten new call tests plus one direct bool pin, four bool-legacy pins across declare/return/switch/signature-default, semantic suite 160/160, corpus 897/897). Thirty-one `/tmp/refgrp` probes establish a two-round model: binding-blocked candidates eliminate, survivors rank by hard failures, then close failures, then score. Untyped bools toward integer goals (aliases resolved, distinct bindings unwrapped) report the legacy shape in every value position and rank close: a unique survivor rechecks with errors surfacing, clean ties report the ambiguous diagnostic, and zero survivors or hard ties report the no-match diagnostic. Continuation lines travel in diagnostic notes for verbatim structured rendering: argument-type bullets in call order (named, empty-call, canonical typed spellings), bare-name ambiguous candidates, and qualified `at`-aligned no-match candidates under `Did you mean one of the following overloads?`. Group members arrive explicitly from the driver with rendered signatures, qualified names, declaration sites, and parameter spellings; nested-group flattening and duplicate-signature errors stay driver responsibilities. Three corpus regressions pin the ambiguous head, the no-match head, and the bool close winner. Deliberate deltas left open: the probed-only closeness table, hard-count ordering among several failing survivors, enum-goal bools in ranking, nil operands, and suggestion second lines. Next: polymorphism (generics, `where`-clauses, instantiation, builtins, foreign, reflection), then M5 liveness/IR and M6 command/coverage.

Bridge P4 declaration checking wired through `thor check` (`src/driver/check.odin`, `check_unit`/`check_one`, twelve driver tests, driver suite 103/103, semantic 182/182, thor 13/13, diagnostic 8/8, corpus 908/908, `thor check` exits clean on the former crash repros). Single-name file-level `:=`/`::`/typed/zero declarations with literal/identifier/binary/unary values check through `check_declare` with `check_use` reporting SEM025 at use sites and SEM001 (with previous-site label) on redeclaration; calls, selectors, composites, and multi-value shapes stay unchecked with no findings. Seven `declare_*` corpus fixtures pin the covered shapes. Two load-bearing allocator fixes: every scratch-taking `big` entry point pins `context.allocator` to scratch (the library frees through the ambient allocator), and checker scratch rides a declaration-local 64KB stack arena that fails closed as capacity on exhaustion. The `check_unit` declaration buffers' cleanup defers sit at function scope after a use-after-free that zeroed recorded symbols and crashed process exit (a defer in the counting conditional fires at block exit). Location-only diagnostic labels carry empty text per probed reference shape (`\tat` with no trailing message in `-json-errors`, verified byte-exact against upstream `odin`), so `diagnostic.validate` and the text renderer accept and render bare locations. Next: Bridge P5 call checking.


Bridge P5 call checking wires recorded generics through `thor check` (`src/driver/generic.odin`, three driver tests, driver suite 106/106, corpus 910/910 with two new fixtures). Procedure literals whose signatures declare `$` variables record ordered call parameters, first-appearance variables, the single result type, and the procedure type; calls resolving to a record evaluate arguments in order and answer through `check_poly_call`, so arity and conversion findings surface at the call span (SEM015 wording matches the reference byte-for-byte on the arity probe). Untyped callees defer across fixpoint passes (forward references resolve), unresolvable callees and non-generic shapes keep the silent unchecked path. Two load-bearing fixes along the way: this toolchain's `append` answers an element count (1 appended, 0 on allocation failure), so the prior `!= nil` check in `resolve_poly` is now `!= 1`; and deferred/poisoned `Check_Value` results must carry `ok = true` per the binary/unary propagation convention, otherwise the `!value.ok` gate in `check_one` converts every deferral into a silent skip. Exit-differential over 743 check-mode corpus cases (reference `odin check` on case directories vs thor candidate): 524 match, 204 pre-existing gaps byte-identical to the pre-change baseline, zero crashes, zero false positives. Known gaps left open: the reference rejects file-level calls to context-carrying procedures while the driver does not model implicit context yet, and `thor` has no `version` command so `corpus.py compare` cannot fingerprint it (manual differential substitutes). Next: selectors, composites, and procedure bodies.

Index expressions check through `thor check` (`src/driver/select.odin`, four driver tests, driver suite 111/111, corpus 912/912 with two new fixtures). Single-subscript `base[index]` evaluates both sides in order and answers through `check_index`, so bounds, negativity, and cannot-index findings surface at the subscript span with reference-identical messages (SEM012); matrix indices, slices, and other subscript shapes stay unchecked, and deferred or poisoned sides propagate. Checker batches carrying error findings now poison the value after draining while warnings keep it, applied to index and generic-call answers alike so reported failures no longer declare names with zero operands. Exit-differential over 745 check-mode corpus cases: 526 match, 204 pre-existing gaps byte-identical to baseline, zero crashes. The remaining odin-1/thor-0 index gaps are procedure-body cases, which need the body-checking slice. Next: selectors (need struct-type resolution), slices, then procedure bodies.


Struct types and selections check through `thor check` (struct resolution in `src/driver/resolve.odin`, selection in `src/driver/select.odin`, six driver tests, driver suite 117/117, corpus 914/914 with two new fixtures). `struct {...}` literals resolve to an aggregate over one member scope with a variable symbol per named field and recursively resolved field types; parameterized, where-claused, and tagged aggregates, `using` and unnamed fields, defaulted fields, duplicate names, and `$` variables fail closed without findings. Dotted `base.field` selections answer through `check_select`, so missing fields report SEM011 at the selection span with the reference message shape (the domain renders as `the operand type` until a type printer exists). Forward references and nested and pointer-dereferenced selections resolve. Exit-differential over 747 check-mode corpus cases: 528 match, 204 pre-existing gaps byte-identical to baseline, zero crashes. Named struct types still need the `Type_Name` flow before `Vec :: struct {...}` declares a usable type. Next: slices, then procedure bodies.

Slice expressions check through `thor check` (selection/index file `src/driver/select.odin`, three driver tests, driver suite 120/120, corpus 916/916 with two new fixtures). `base[low:high]` with one colon and at most one bound per side evaluates the base and each written bound in order and answers through `check_slice`, so bound findings surface at the subscript span with the reference message shape (SEM012, inclusive upper range); matrix indices and other subscript shapes stay unchecked, and deferred or poisoned sides propagate. Exit-differential over 749 check-mode corpus cases: 530 match, 204 pre-existing gaps byte-identical to baseline, zero crashes. Remaining slice gaps are procedure-body cases. Next: the named-type `Type_Name` flow, then procedure bodies.

Named types declare usable types through `thor check` (semantic `artifact_assign_symbol_kind` plus driver alias branch, one semantic test and five driver tests, driver suite 125/125, semantic 183/183, corpus 918/918 with two new fixtures). A `::` value resolving cleanly as a type rekindles its symbol to a type name and assigns the type, so named aggregates and builtin aliases work backward and forward; value constants, unresolvable names, and `$` variables fall through to the previous paths. Undeclared type names defer when the name is declared but still untyped (self-references excluded) and report otherwise, so forward type references resolve instead of misreporting. Exit-differential over 751 check-mode corpus cases: 532 match, 204 pre-existing gaps byte-identical to baseline, zero crashes. Known corner: a value-typed name used as a type defers while untyped, then reports once typed. Next: procedure bodies.

Return completion checks through `thor check` (new `src/driver/body.odin`, four driver tests, driver suite 129/129, corpus 920/920 with two new fixtures). Non-generic procedure literals with unnamed single results classify straight-line body statements into the semantic completion tree, so missing returns report SEM023 at the closing brace with the reference message; void, named-result, and multi-result signatures conclude without examining the body, as do bodies holding anything outside plain statements and returns. Exit-differential over 753 check-mode corpus cases: 535 match, 203 gaps (the `missing_return` gap closed: thor now agrees with the reference), zero crashes. Next: statement-level checking inside bodies (calls, assignments, declarations).

Body statements check through `thor check` (`src/driver/body.odin`, eight driver tests, driver suite 137/137, corpus 924/924 with four new fixtures). Non-generic procedures with unnamed single results walk straight-line bodies statement by statement: single-name locals (inferred, typed, and constant), assignments including compound forms, bare expressions, and returns, answering through the file-level declare/assign/use/call/index/slice/select entries so undeclared names (SEM025), bad conversions and constant assignment (SEM016), and generic arity (SEM015) report with reference-identical messages. Locals declare in a body scope with a walker-local duplicate set so shadowing file names is clean and nothing leaks across procedures; the first control-flow shape aborts the walk silently, forward file references resolve across fixpoint passes, and unlisted shapes keep the unchecked path. Exit-differential over 757 check-mode corpus cases: 544 match (nine more than baseline: the four new fixtures plus five newly agreeing body cases), 198 remaining gaps, zero crashes. Remaining body gaps are defer statements, multi-target compound arity, and unreachable-statement detection. Next: control-flow statement checking inside bodies.

Defer statements check through `thor check` (semantic `check_defer_declaration` plus driver `body_check_defer`, one semantic test and six driver tests, semantic suite 186/186, driver suite 143/143, corpus 925/925 with one new fixture). Deferred declarations report `You cannot defer a declaration` (SEM022) at the `defer` span while deferred calls (grouped calls included) and assignments check through the ordinary entries and conclude cleanly; bare values evaluate for findings, then report the unused expression with the value spelling. Deferred blocks, control statements, and unresolvable callees stay silent: plain-procedure callee types are never recorded, so those calls defer to the fixpoint end, and reporting undeclared callees waits on the builtins inventory. Exit-differential: the `body_defer_declaration` gap closed, zero crashes.

Compound assignment needs single-valued operands (`src/semantic/declare.odin`, one semantic test and one driver test, semantic suite 185/185 at the time). `check_assign` reports `Assignment operator '<op>' requires single-valued operands` (SEM016) at the operator span before arity or conversion whenever a compound operator sees anything but one target and one value; ordering probes confirm it wins over conversion and immutability in both compilers. The `body_compound_arity` gap closed with byte-exact positions.

Unreachable statements report through `thor check` (semantic `check_unreachable_return` plus walker divergence, one semantic test and four driver tests, driver suite 148/148, corpus 926/926 with one new fixture). A valued return, or a bare return outside unnamed results, diverges the walk: the next statement reports `Statements after this 'return' are never executed` (SEM026) at the return span and the rest stays unchecked, so earlier findings (e.g. a bad conversion) still surface while unreachable code never produces follow-ons. Bare returns with unnamed results never diverge (reference reports arity plus missing-return instead). Named result names now declare in the body scope, fixing a live SEM025 false positive on result assignment. The `body_unreachable_statement` gap closed with the reference position; no body gaps remain in the differential. Exit-differential over 759 check-mode corpus cases: 549 match, 195 remaining gaps, zero crashes. Deliberate deltas left open: return arity in bodies (thor reports missing-return where the reference reports arity), `panic`/no-return divergence (waits on builtins/callee types), and the `&^=` operator. Next: `if`/`when` statement checking inside bodies.

`if` and `when` statements check through `thor check` (semantic `check_when_taken` plus driver branch walking, one semantic test, six driver `if` tests and seven driver `when` tests, semantic suite 187/187, driver suite 160/160, corpus 929/929 with three new fixtures). `if` initializers declare in the statement scope for the condition and both branches; conditions answer `check_if` (SEM019) at the value span; branch blocks and do-bodies open child scopes (single statements recurse for `else if` chains); missing `else` folds through completion to SEM023. `when` conditions answer `check_when` and fold to the taken branch; only the taken branch walks, in the enclosing scope so its declarations stay visible, while anything untaken stays unchecked and branch returns never diverge the outer walk. Branch trees accumulate in walk-owned block storage freed with the walk. Two load-bearing details: expression evaluation reads `state.scope`, so every opened scope syncs it, and bare returns with unnamed results still never diverge. Exit-differential over 762 check-mode corpus cases: 553 match, 194 remaining gaps, zero crashes. The `basic_directive_caller_default` odin-0/thor-1 pair predates this slice (verified identical on the stashed baseline). Next: loop statement checking inside bodies.

Loop statements check through `thor check` (semantic `loop_target` defaulting plus driver header/body walking, corpus 933/933 with four new fixtures: `body_for_bad_condition`, `body_loop_clean`, `body_range_arity`, `body_range_uniterable`). Three-part headers check initializer, condition, and post in source order in the loop scope while iteration headers answer bindings through the loop header with only bound names declared; untyped iterables default through `infer_default_type` before iteration. Bodies walk one scope deeper with the loop depth held: unlabeled `break`/`continue` validate against it and diverge while labeled or misplaced branches report placement without diverging, and only unconditional loops inherit completion. Exit-differential over the check-mode corpus cases gained matches with zero crashes.

`switch` statements check through `thor check` (semantic `check_switch_default`/`check_unreachable_branch` plus driver `body_check_switch`/`body_walk_case`, one semantic test and driver `body_switch_*` tests, semantic suite 190/190, driver suite 177/177, corpus 937/937 with four new fixtures: `body_switch_duplicate`, `body_switch_case_mismatch`, `body_switch_extra_default`, `body_switch_clean`). The tag unwraps from its `Switch_Value` wrapper and checks in source order in a dedicated scope; each case body walks one scope deeper with values converted through the semantic entry, so duplicates label the first case and extra defaults report against it (SEM021), untyped mismatches keep the conversion wording while typed mismatches keep the `Cannot compare` shape, and fallthrough keeps only non-final cases open. Completion needs a default with every case completing; type switches stay silent. Probes agree byte-for-byte, including the SEM025 tag case and the SEM026 break case. Exit-differential over 770 check-mode corpus cases: 565 match (seven more than the loop slice), 190 remaining gaps, zero crashes. The `import_package_mismatch_reject` full-run flake predates this slice (passes in isolation, fails intermittently on the clean tree too). Next: Bridge P5 selectors/composites/bodies through `thor check` per the remaining frontend items.

Labeled statements and branches check through `thor check` (semantic `check_labeled_branch`/`check_duplicate_label` plus driver `body_check_labeled`/`body_check_labeled_branch` under nineteen `/tmp/thor_p4` probes, two semantic tests and six driver `body_label_*` tests, semantic suite 192/192, driver suite 183/183, corpus 941/941 with four new fixtures: `body_label_clean`, `body_label_undeclared`, `body_label_not_a_label`, `body_label_duplicate`). Labels resolve against the enclosing label stack first, then scope names: resolved loop labels break and continue, resolved switch/if/block labels break only (`Label 'x' can only be used with 'break'`), scope names without labels report `'x' is not a label`, and anything else reports `Undeclared name` through the ordinary use entry all at the label span; repeats report `Duplicate label with the name 'x'` at the second declaration. Labels are visible only within their statement with no forward references, and label/variable collisions coexist with the branch preferring the label. Labeled loops, switches, and conditionals walk with the label pushed and classify completion from the inner statement; other attachments keep the unchecked path. Exit-differential over 774 check-mode corpus cases: 573 match (eight more than the switch slice), 186 remaining gaps, zero crashes. The `tools/check.py` nonzero exit predates this slice (leak-tracker noise, identical on the stashed baseline with `Repository checks passed` in both logs). Next: type switches, deferred blocks, and the remaining body gaps.

Deferred blocks check through `thor check` (semantic `check_defer_return` plus driver `body_check_defer_block` under thirteen `/tmp/thor_p4` `D` probes, two semantic tests and six driver `body_defer_block_*` tests, semantic suite 194/194, driver suite 189/189, corpus 945/945 with four new fixtures: `body_defer_block_clean`, `body_defer_block_return`, `body_defer_block_labeled`, `body_defer_block_undeclared`). Deferred blocks walk in a child scope with loop and switch depth reset: declarations stay inside, unlabeled branches answer misplaced, labeled branches report `A labelled 'x' cannot be used within a 'defer'` whether the label sits inside or outside, and returns report `'return' cannot be used within a defer statement`; nested loops break cleanly and nothing diverges or completes outward. Exit-differential over 778 check-mode corpus cases: 577 match (the four new fixtures), 186 remaining gaps, zero crashes. Next: type switches and the remaining body gaps.

Return values check through `thor check` (semantic `check_bare_arity` plus driver `body_check_return`/`body_check_void_values`/`body_check_bare_arity` with result-type resolution, one semantic test and four driver `body_return_*` tests plus a flipped bare-return expectation, semantic suite 195/195, driver suite 193/193, corpus 949/949 with four new fixtures: `body_return_clean`, `body_return_bare_arity`, `body_return_count_mismatch`, `body_return_conversion`). Values convert against the single result type with arity first and byte-identical positions and messages (`Expected 1 return values, got 0/2`, `Cannot convert`, `No return values expected` verified against `R1`–`R4`/`A2` probes); bare returns fill named results and report against one unnamed result without types, void values report on the first value, and unresolvable result types keep the evaluation-only path. The `&^=` compound needs no work: the reference rejects it as a syntax error. Exit-differential over 782 check-mode corpus cases: 581 match (the four new fixtures), 186 remaining gaps, zero crashes. One process note: the semantic/implementation split commit was blocked by the `import_package_mismatch_reject` hook flake and landed combined as `cc3a640`; history was left intact per the no-rewrite rule. Next: type switches (needs union resolution first) and the remaining body gaps.

Struct composite literals check through `thor check` (semantic `composite_fields`/`check_composite_field`/`check_composite_value`/`check_composite_mixture`/`check_composite_after`/`check_composite_arity` in `aggregate.odin` plus driver `check_composite_expr` under thirty-two `/tmp/thor_p4` `C`/`P`/`Q`/`E` probes, four semantic tests and nine driver `composite_*` tests, semantic suite 200/200, driver suite 203/203, corpus 953/953 with four new fixtures: `body_composite_clean`, `body_composite_unknown`, `body_composite_arity`, `body_composite_conversion`). The first entry sets the keyed or positional mode: minority entries report mixture and drop without evaluating, positional entries after mixture report separately, keyed entries check names (unknown skips the value, duplicates still convert after a probe showed conversion first) then evaluate and convert in order, and excess positionals stop the walk while the closing brace carries too-few; keyed mode needs no count and empty literals stay clean. Findings accumulate across entries in reference order. Thirty-one of thirty-two probes agree byte-for-byte including the numeric bound note; the exception is enum-typed fields, which need driver enum resolution first. Exposing the slice required a pre-existing root-cause fix (`5a489ae`): poisoned values classified before the poison skip in `check_declare`/`check_assign`, and body declares assigned type zero unconditionally, so any poisoned body declaration (even `v := nowhere`) failed the pipeline; poisoned values now skip classification/conversion and zero types skip the symbol assign, with `body_poisoned_declare_reports` pinning it. Exit-differential over 786 check-mode corpus cases: 586 match (the four new fixtures plus pre-existing `composite_mixed_elements`), 185 remaining gaps, zero crashes. Process note: the nine composite driver tests rode into `5a489ae` with the fix (staged together); history left intact. Next: driver enum/union resolution, type switches, and the remaining body gaps.

Labeled blocks and blank labels check through `thor check` (semantic `check_blank_label`/`check_blank_branch` in `884c878` plus the driver block attachment in `body_check_labeled` and `break _` handling, one semantic test and eight driver `body_block_*`/`body_blank_*` tests, semantic suite 201/201, driver suite 211/211, corpus 959/959 with six new fixtures: `body_block_clean`, `body_block_return`, `body_block_outer_break`, `body_block_scoped`, `body_block_unreachable`, `body_blank_label`). Reference probes overturned the first transparent-block design halfway through: labeled blocks walk in a child scope, so block declarations stay inside (`Undeclared name: x` after the block), and never diverge the outer walk, so break-self, `return`, and breaks escaping to an outer label all leave following statements reachable; statements inside the block still report unreachable at the diverger span. A depth-scoped clearing scheme was designed, probed against, and then deleted in favor of the plain scoped walk once the reference showed unconditional absorption. Blank label declarations report `A label's name cannot be a blank identifier` once with the second declaration silent, and `break _` reports `'_' cannot be used as a value`. Test sources must use the single-colon label form (`exit:`); the double-colon form declares a constant and silently exercises nothing. Exit-differential over 792 check-mode corpus cases: 597 match (the six new fixtures plus `label_name_blank`, `label_duplicate`, `label_nested_duplicate`, `label_continue_block`, and `label_as_value`), 180 remaining gaps, zero crashes. Open: `label_procedure_scope` (a break across a nested procedure boundary needs a proc-boundary rule), enum-typed composite fields, and type switches. Next: driver enum/union resolution, then type switches.

Union value conversion checks through `thor check` (semantic `convert_union_argument`/`goal_is_nilable` plus the `Untyped_Nil` value class in `call.odin`/`declare.odin`/`operator.odin`, thirteen semantic tests and nine driver tests, semantic suite 219/219, driver suite 231/231, corpus 969/969 with four new fixtures: `union_declare_clean`, `union_declare_unlisted`, `union_declare_ambiguous`, `union_declare_bool_close`). Forty reference probes pinned the rule: typed values must equal a variant, `nil` fits every union, and untyped constants score each variant with the shared rules, where the unique best score wins (so `int` beats `u8` and `f64` beats `f32` with no special default rule), tied fits and multiple close matches report ambiguous over the tied variants only, a lone close match reports with the variant spelling, and anything else lists every variant; a lone untyped `bool` against integer variants reports the plain bool-to-variant shape, and single-variant truncation/overflow still takes the union message, never the numeric shape. Tails render as two notes (header plus one tabbed quoted list). `nil` travels as a value flag since it carries no operand: untyped `nil` reports SEM025 zero-width at the name point in both walkers (the file-scope pre-check moved into `check_declare`, which also owns constant `nil` via the not-constant shape), while typed `nil` converts, fitting pointers, procedures, maps, slices, and unions and taking the legacy shape elsewhere; the same channel fixed `p = nil` assignments. Bodies now pass the annotation spelling into `check_declare` so failures name `Value` instead of the canonical rendering. Two load-bearing fixes along the way: the union branch initially skipped the same-type fast path, so every union-typed use (`_ = a`) failed conversion until `types_equal` ran first; and `match_union_variant` signals no-match with index `-1`, not `matched == false`. Exit-differential over 802 check-mode corpus cases: 608 match, 179 remaining gaps, zero crashes. The `control_directive_partial_type_switch` false positive is fixed (`u: U = 1` converts); `switch_type_binding_count` now mismatches because the corrected conversion accepts the declaration and exposes the out-of-scope two-binding parser gap (the old match was an accidental conversion failure). Open: `return nil` still takes the pre-existing unchecked path, and distinct-wrapped nilable goals stay conservative. Next: the remaining frontend items per `frontend-todos.md`.

Return `nil` converts through `thor check` (semantic `check_return` nil sides plus `emit_return_union` sharing the union-notes builder, eight statement tests, three driver tests, driver suite 241/241 with result-spelling threading so tails name the result type). Reference probes pinned the shapes: `return nil` takes the legacy conversion shape, union failures take the same tails as declarations, and single-value arity names `untyped nil`. Fixtures `body_return_nil_clean` and `body_return_nil_mismatch` pass reference. Calls to result-bearing procedures still defer (pre-existing gap), so return tests avoid call statements.

Distinct types resolve (`Distinct_Type` in `resolve_node` via `artifact_distinct`) with nominal typed conversion and unwrapped untyped conversion (`unwrap_distinct` in `call.odin`, also feeding `goal_is_nilable` and `int_goal_bits`, so `nil`, union scoring, and numeric bounds all see through). Seven semantic tests and three driver tests; suites 234/234 and 241/241. Fixtures `distinct_declare_clean`, `distinct_declare_nil_mismatch`, and `distinct_declare_overflow` pass reference; the pre-existing `distinct_types` corpus mismatch is fixed too. Typed mismatches toward distinct goals still lack the reference's cast-suggestion note (open). The `distinct` keyword bit twice as a local name (tests, resolve); convention is `made`.

Nested procedure literals walk with a boundary walker (`check_proc_body_walk` shared core, `body_walk_nested_proc` hook on unevaluated declaration values): fresh labels, loops, results, and declarations with the enclosing body scope parented, so branches and returns bind inside while lookup hides outer variables; inner findings mark the outer walk reported and inner deferral propagates, preserving the findings-conclude-the-pass invariant. Name lookup hides outer variables past `Nested` body scopes while constants, sibling and self procedures, and package names keep resolving (`lookup_visible`); body-level `::` names now record `.Constant` like file level so siblings stay visible. One lookup test and three driver tests; the pre-existing `label_procedure_scope` corpus mismatch now reports exactly `Undeclared name: exit`, with new fixture `label_procedure_nested_clean`. Reference probes confirmed no closures: outer variables, parameters, and the entry-point quirk aside, only constants cross. Calls to untyped nested procedures still defer (pre-existing gap). Exit-differential over 808 check-mode cases: 616 match, 177 remaining gaps, zero crashes; the only swap is the known `switch_type_binding_count` two-binding parser gap. Open: `return nil` in void position is covered; distinct suggestion notes; enum type resolution; the generic-int `i64` rendering in typed-assign messages. Next: the remaining frontend items per `frontend-todos.md`.

Distinct goals now carry the reference cast suggestion (`assign_cast_note` in `call.odin`, threaded through `emit_assign_value` in `declare.odin`, `emit_assign_arg` in `call.odin`, `emit_return_assign` in `stmt.odin`): when a typed-assign failure unwraps both sides to the same type, the diagnostic gains the tabbed `Suggestion: The expression may be directly casted to type D` note naming the goal spelling, with empty notes elsewhere so existing zero-note assertions still hold. Four new semantic tests (assign/return/call same-base pins plus a different-base no-note pin) and one extended declare pin, with two driver tests (declare, return); suites 239/239 and 243/243. Twenty reference probes confirmed the note fires in all four positions with identical wording; bare-identifier assign targets keep the pre-existing `the operand type` goal fallback (zero corpus impact) and typed call arguments stay unchecked in the driver, so the call/assign plumbing is unit-pinned only. Fixtures `distinct_declare_cast_note` and `distinct_return_cast_note` pin the note text at corpus level via `diagnostic_contains`. Four reference probes confirmed the note fires in all four positions with identical wording and that unwrapped conversions (untyped constants, same-type fast path) stay silent. Exit-differential over 810 check-mode cases: 618 match, 177 remaining gaps, zero crashes, no regressions. Deliberately out of scope: bare-identifier assign targets carry no goal spelling (`the operand type` fallback, a general pre-existing gap also affecting union goals with zero corpus impact), and typed call arguments stay unchecked in the driver (pre-existing gap), so the call/assign plumbing is unit-pinned only.

Enum types resolve through `thor check` (`check_enum_type` in `check.odin`, sharing the file `::` alias path and a body-local hook gated on `::` since `:=` enum bindings are a reference error): integer base (explicit, else default `int`) with forward-reference deferral, member scope, evaluated explicit values, duplicate-member (`SEM028`) and non-integer-base (`SEM029`) findings with byte-exact reference wording, and checked entries drained through `check_enum_values`. Values naming sibling members defer (member constants record at conclusion; no false positive, fixpoint gives up silently), and anything outside plain identifier names with constant values keeps the unchecked path. Selection through a type name answers enum members with their recorded constants via `check_select_type` (`SEM011` `Type 'T' has no field 'f'` otherwise, uniformly for struct/union too, which fixes the silent `S.x` acceptance); value-position selection keeps the existing shape. Two semantic changes: `nil` fits enum goals as the zero value (`goal_is_nilable`, probed at runtime: `x: C = nil` reads `0`), and the type-position entry; untyped/typed goal mismatches already reported reference-identical shapes through the shared conversion paths. Two semantic tests and eleven driver tests; suites 241/241 and 254/254. Nine fixtures (`enum_declare_clean`, `enum_declare_unlisted`, `enum_declare_typed_mismatch`, `enum_declare_nil`, `enum_return_value`, `enum_return_unlisted`, `enum_declare_duplicate`, `enum_base_mismatch`, `enum_select_missing`) all pass reference. Exit-differential over 819 check-mode cases: 627 match, the identical 177 remaining gaps, zero crashes. Deliberately out of scope: enum-typed sources render `the operand type` (no reverse type-name map; same class as the assign-spelling gap), value-position domains keep that fallback, missing-field suggestion notes (shared struct/enum gap), `E := enum{}` diagnostics, non-constant explicit values, package-qualified selection, and anonymous enum annotations; whole-float `1.0` literals fail the pipeline even for `u8` goals on the clean tree (pre-existing literal gap, fixtures use integers). New codes `SEM028`/`SEM029` are a documented compatibility decision (reference carries no codes; codes are repository taxonomy normalized in corpus comparison). A shadowing strict-style failure (`for node` over `node`) was caught by the commit hook's `-vet` gate, not by `odin test`/`build`.

Generic-integer sources render `int`/`uint` in typed-assign diagnostics (`assign_source_name` in `operator.odin`, swapped into the five `Cannot assign` sites covering declare, assign, constant-identifier, call argument, return, and signature default positions): the canonical type keeps its declared spelling instead of the target-resolved width that classification records for folding. Aliases resolve through type identity (reference renders alias sources as `int`); distinct and enum sources keep the existing `the operand type` fallback. Four new semantic tests plus an updated `signatures_convert_defaults` expectation (it had pinned the buggy `i64`), and four driver tests; suites 245/245 and 258/258. Five fixtures (`int_declare_generic_source`, `int_declare_uint_source`, `int_return_generic_source`, `int_assign_generic_source`, `int_declare_alias_source`) all pass reference. Exit-differential over 824 check-mode cases: 632 match, the identical 177 remaining gaps, zero crashes. Deliberately out of scope: non-assign positions (operators, switches, casts keep domain rendering), and `uintptr` (unresolved name, pre-existing).

Typed constants bind through `thor check`: a colon between a typed declaration's type and value regions promotes the file form to `Constant` (`check_const_colon`, gap-only scan so compound-type colons never match), and concluded constants record their value by symbol (`check_record_const`: declared type for typed, zero for untyped which stay untyped at every use), so later names answer the constant with its fold. Symbols are unique per declaration, so shadowing needs no invalidation, and fixpoint retries fill the map in order. Bare procedure names keep the unchecked variable path with kind restored (procedure bindings have no constant form yet; checking there would false-positive on valid programs). Typed constants with non-constant identifier values now also report the name-site shape before the not-constant one (semantic, untyped `::` unchanged per reference). One semantic test and eight driver tests (including forward-order declarations, chained constants, and the proc carve-out); suites 246/246 and 266/266. Seven fixtures (`const_typed_clean`, `const_typed_mismatch`, `const_propagates`, `const_chained`, `const_proc_binding`, `const_nonconstant`, `const_untyped_into_typed`) all pass reference, with thor output reference-identical modulo code/help presentation. Exit-differential over 831 check-mode cases: 639 match, the identical 177 remaining gaps, zero crashes. Deliberately out of scope: the body `X: T : y` undeclared-variable quirk (reference hides body locals in constant values; exits match), body declare/assign statement spans (pre-existing gap class; returns are precise), procedure-as-constant bindings (`F: T : apply` needs proc-type rendering plus an alias path), and constant-indexed shapes beyond the covered folding. This slice also fixed the pre-existing named-constant false positive (`Y :: 5` used as `u8`). Open: the remaining frontend items per `frontend-todos.md`.

Procedure aliases conclude and signatures render through `thor check`, closing the procedure-as-constant binding gap: semantic `render_proc_source` in `operator.odin` (with `proc_source_members` scanning parameter/result scopes in symbol order, `proc_source_element` for bool/int/uint/float/string spellings, and `proc_source_head` with the probed convention table) threads through a scratch-taking `assign_source_name` at all six typed-assign sites (declare, assign, call argument, return, signature default, plus the constant name-site path), so `x: int = apply` reports `of type 'proc(int) -> (int, bool)'` instead of the operand fallback, while unrenderable elements (pointers and beyond) keep the fallback. Typed constants bound to procedure values report only the name-site shape with no not-constant follow-up (`side_is_proc_value`), and the contract records both rules. The driver builds multi-result types: `Sig_Info` gains ordered `results`/`result_count` (the reader generalizes from exactly-one while `generic_declare` keeps its single-result shape through an equivalent `result_count != 1` guard), `check_proc_type` declares each result with source names or collision-skipped `result{i}` syntheses (`check_proc_result_name` over a caller buffer plus a seam-local `check_proc_digits`, so no new imports), and the const-flip in `check_one` is gone so mismatched typed goals check through the normal paths. Three semantic tests and six driver tests pin multi/single/void/convention renderings, the const single shape, the fallback, alias-carried types (single, multi, named-results), void-alias calls, and both mismatch tails; suites 249/249 and 272/272 with `check.py` green. Eight fixtures (`proc_alias_clean`, `proc_alias_void_clean`, `proc_alias_variable_mismatch`, `proc_alias_multi_mismatch`, `proc_alias_named_results_mismatch`, `proc_alias_const_mismatch`, `proc_alias_const_multi_mismatch`, `proc_alias_convention_mismatch`) all pass reference (corpus 1006/1006). Exit-differential over 839 check-mode cases: 647 match (the eight new fixtures), the identical 177 remaining gaps, zero crashes. One known swap: direct misapplied calls (`F("s")`) previously matched through the coincidental SEM030 inference on the unconcluded alias, and concluding the alias correctly exposes the direct-call argument gap, which belongs to the calls item. Deliberately out of scope: direct-call checking, procedure-literal type goals (`F: proc(int) -> int : apply` stays silently unconcluded since resolution builds no literal types; the committed `const_proc_binding` clean pin holds), procedure values used as types (`F: P : apply`; type-position slice), the typed-equal conclude branch (unreachable via source spellings today, kept defensive), unnamed procedure parameters (`proc(int)`), result counts past 32, and convention escapes rendering raw. Commits split semantic (`dba421b`), driver (`06858ae`), fixtures (`dbf619e`). Next: the remaining frontend items per `frontend-todos.md`.

Direct calls check against concrete procedure types through `thor check`: the semantic `check_call` entry (already covering positional/named binding, defaults, conversions, groups) now serves identifier calls whose callee type counts as a procedure via the new `proc_result_count` query, with extra positionals failing once without converting bound arguments (reference probe: overflow reports only the arity error) and binding failures spanning the whole named argument through a new `Call_Argument.arg_span` while value failures keep the value span (both entries updated, including the poly path, whose generic named-argument spans now match too). The driver shares one `check_eval_call_args` batch between generic and direct calls (named spans cover `name = value`; folds copy out of the shared scratch buffer so every argument keeps its own `got` rendering, fixing a latent aliasing bug that showed the last argument's value in all `got` slots). Concrete procedure literals record constant parameter defaults evaluated in the parameter scope, so omitted arguments fill them; unevaluated and non-constant defaults record nothing and keep the type. Single-result calls answer their result type; clean void and multi-result calls answer nothing (their value positions belong to the expansion work), non-procedure and polymorphic callees stay silent, and findings poison. Three semantic tests and ten driver tests pin result counts, the suppression, span shapes, conversions, arity, named order/duplicates, defaults, aliases, and the silent void/multi bare paths; suites 252/252 and 282/282 with `check.py` green. Thirteen fixtures (`direct_call_argument_mismatch`, `direct_call_arity_missing`, `direct_call_arity_overflow`, `direct_call_named_unknown`, `direct_call_named_duplicate`, `direct_call_alias_argument`, `direct_call_overflow_suppresses`, `direct_call_missing_converts`, `direct_call_numeric_overflow`, plus `direct_call_named_clean`, `direct_call_default_clean`, `direct_call_nested_clean`, `direct_call_forward_clean`) all pass reference (corpus 1019/1019). Exit-differential over 852 check-mode cases: 661 match (thirteen new fixtures plus the pre-existing `call_too_many_arguments` gap now closed), the identical remaining 176 gaps, zero crashes, zero new gaps. Deliberately out of scope: multi-value expansion (`a, b := f()`, single-name multi assignment, blank multi), void calls used as values, non-procedure calls (the semantic wording differs from the reference trailing detail), positional-after-named order (semantic accepts; shared with generics), declaration-time default validation (`Default parameter cannot be another parameter`), nominal parameter goal spellings in calls (render canonically; architecture has no type-to-name map), file-global context rejection (known implicit-context gap), and undeclared default names possibly reporting once per retry pass. Commits split semantic (`99da0f2`, `ea61c70`), driver (`2fb76af`), fixtures (`35d05e3`). Next: the remaining frontend items per `frontend-todos.md`.

Single-slot call gates check through `thor check` (semantic `join_result_spellings`/`check_select_call_field` result lists plus driver `check_gate_call_value`/`check_gate_compound_value`/`check_gate_select_base` with finding dedup, sixteen driver tests in `call_gate_test.odin`, semantic suite 261/261, driver suite 309/309, `check.py` green). Fresh void and multi-result calls report once at the value span and skip their checks once reported: conditions, for-conditions, if-conditions, switch tags, callees, and keyed composite entries take the call shape (`call does not return a value`, N-valued), while indices, slice bounds, range bounds, case items, compound-assignment values, and non-comparison binary operands take the compound value-use shape (`used as a value`, N-valued). Comparison operators gate per side with the call shape; unary multi-result operands report the operator shape and propagate gated width so assignments still count mismatch while later single positions stay silent, and binary applications carry no operand with only a left multi keeping its arity (right-only multis count single, verified against `1 + two(1)`). Selectors report the 0-value and joined-field shapes for call bases and propagate width; positional composites splice results silently while keyed entries gate. Four fixtures (`call_gate_cond_multi`, `call_gate_binary_width`, `call_gate_select_multi`, `call_gate_composite_splice`) all pass reference (corpus 1027/1027). Exit-differential over 860 check-mode cases: 672 match with the gap set identical to baseline, zero crashes, zero new gaps. Deliberately out of scope: postfix dereference (no driver evaluation exists; stays silent), the multi-in-slice-high `Invalid slice indices` zero-continuation follow-on, `when`-clause void calls, typed-goal binary cascades beyond the probed shapes, and the pre-existing operator/i64 convert wording. Commits split implementation (`8431e63`), tests (`d8636b6`), with the operator-class and propagation corrections folded into the slice. Next: the remaining frontend items per `frontend-todos.md`.

For-in splat and numeric-range headers check through `thor check` (semantic `check_loop_max_names`/`check_loop_splat_rhs`/`check_loop_final_bool` under `SEM020` with driver-joined result spellings, one semantic test and eleven driver tests, semantic suite 261/261, driver suite 309/309). Multi-result call iterables splat: one name takes the first result behind a boolean final, several names take leading results behind matching counts, count mismatches report the max-identifier and rhs-valued shapes yet still bind what fits, and final-type failures bind nothing while bodies still walk. Void call iterables report once with names undeclared; gated operands bind from the carried type (binary propagation carries none, so those names stay undeclared) and poisoned headers walk their bodies. Range headers gate both bounds with the compound shape and declare integer names with overlong bindings reporting max-2. Four fixtures (`for_splat_clean`, `for_splat_final`, `for_range_multi`, `for_range_clean`) all pass reference (corpus 1027/1027). Exit-differential over 860 check-mode cases: 672 match (the eight new fixtures across both slices), the identical 173 remaining gaps, zero crashes. Deliberately out of scope: 2-name splat final-type failure binding (unbound, unprobed), gated multi-name binding beyond the probed max-1 shape, non-integer range bound types (bound silently as int), and the `Invalid slice indices` continuation noted above. Commits split semantic (`dade941`), driver (`2208825`), fixtures (`5755c39`). Next: the remaining frontend items per `frontend-todos.md`.

Bound follow-ons for index, slice, and range gates check through `thor check` (driver `check_zero_bound` plus bound/base short-circuiting, five driver tests, driver suite 314/314, `check.py` green). Failed index and slice bases stop before their subexpressions evaluate; both slice bounds gate in source order with reported bounds continuing as constant zero for order checking (`Invalid slice indices` follows, e.g. `[2 > 0]`), while poisoned bounds abandon the slice without order checking; range headers stop at the first failed bound. Diagnostic sets now match the reference across the probed bound combinations. Deliberately out of scope: gate-before-argument ordering for poisoned-call multis (ours emits inner findings first; same set, reference order differs) and the order-diagnostic span (subscript start, matching the existing clean-order shape). Four fixtures (`call_gate_slice_order`, `call_gate_index_base`, `for_range_stop`, `call_gate_slice_bounds`) all pass reference (corpus 1031/1031). Exit-differential over 864 check-mode cases: 676 match (the four new fixtures), the identical 173 remaining gaps, zero crashes. Commits split implementation (`3d37d0d`), tests (`4004d84`), fixtures (`1ea471a`). Next: the remaining frontend items per `frontend-todos.md`.
