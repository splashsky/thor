# driver contract

`Request` holds injected identity, explicit target description, source paths, and destination.

The caller owns all request strings/slices for the entire compilation call. The driver validates configuration, sequences stages, owns session cleanup, and aggregates ordered diagnostics. It injects platform and observation capabilities. Source errors, configuration failures, internal failures, and cancellation remain distinguishable. No behavior is delegated to the reference compiler. No stage may import this composition root.

Expression composition retains lexer/normalizer findings, structural results,
expression `region_count`, and literal value findings as separate obligations.
An expression leaf's normalized token refers to its authentic raw token through
`origin`; literal decoding uses that raw token while the snapshot is alive.
Decoded bytes/digits belong to distinct caller buffers, retained with source spans
for as long as value descriptors are used. Source/syntax/workspace cleanup cannot
invalidate those buffers. Grammar validity never substitutes for literal value or
semantic validation. Test-only `core:testing` exercises these cross-stage contracts
without adding dependencies between the grammar and literal components.

Basic directive operands preserve hash/name provenance separately from ordinary
call arguments, nested procedure-body regions, and literal findings. Signature
defaults and consumed bodies remain distinct immutable artifacts; decoded path/
configuration bytes belong to independent caller buffers after source/tree/scratch
cleanup. Grammar does not read files/directories, consult configuration, substitute
source/caller/branch metadata, or evaluate assertions. Semantic composition supplies
explicit input capabilities and dependency evidence, resolves argument/scope policy,
and retains ordinary/generic/selected-branch/foreign checking provenance. Required
compile-time checks and input reads remain distinct from runtime effects, emitted
roots, and default reachability/DCE; written directives alone decide none of them.

Checking wrappers retain ordered policy names, attachment context, applicability/
duplicate/conflict findings, and nested grammar obligations. Procedure suffix
policy stays with the signature while statement policy stays with its independent
body artifact; source/span/full-stream association links them without shared IDs
or scratch state. Literal digits remain in independent caller storage after
source/tree/workspace cleanup. The driver cannot treat a parsed wrapper as a
resolved check mode or use it to erase other findings. Semantic policy resolution
must account for nested overrides, selected branches, generic instantiation,
constant bound checks, compile-time assertions, effects/traps, and required checking
before lowering or default reachability/DCE. Placement, attribute applicability,
foreign declaration rules, and invalid defer targets remain independent constraints.

Control directives retain switch/iteration attachment and partial-literal roles,
including both label placements and nested checking wrappers. Signature default
literals and consumed body controls belong to independent artifacts with exact
source/span/full-stream associations. Decoded digits survive source/tree/scratch
cleanup in caller storage; literal findings remain independent of grammar success.
Semantic checking resolves enum/type coverage, omitted enum-array values,
collection capability, positional counts, all-or-none fields, generic/selected
checking, and return completion. A partial switch cannot establish exhaustive
control flow, and a reverse loop cannot erase input/body checking or dictate an
effect schedule from spelling alone. Preserve unmatched continuation, input/index/
initializer effects, labels, defer order, traps, and roots before default DCE.

Procedure bodies check statement by statement through the driver. A non-generic
procedure literal with an unnamed single result re-parses its body range into a
walker-local statement list, declares its parameters and named result names in
a fresh body scope, and walks statements in order: single-name local
declarations, assignments, bare expressions, defers, returns, and
if/when conditionals. Body locals
declare through the file-level declaration entry with constant folding for
error text, and a walker-local duplicate set lets them shadow file-level names
without leaking across procedures; the body scope is restored when the walk
ends. Nested procedure literals walk through the same entry with a
boundary walker parented to the enclosing body scope: labels, loops,
results, and declarations start empty so branches and returns bind
inside; lookup past the nested members scope hides outer variables
while sibling and self procedures, other constants, and package
names keep resolving, and outer variables report undeclared; the
literal name itself still declares untyped in the enclosing walk. Deferred declarations report at the `defer` span while deferred calls
and assignments check through the ordinary entries; deferred blocks
walk in a child scope with loop and switch depth reset, so
unlabeled branches answer misplaced, labeled branches report,
and returns report; control statements and unresolvable callees
stay silent. Return values convert against the single result
type with arity checked first, while bare returns fill named
results and report against one unnamed result; void values
report with no results expected while unresolvable result
types keep the evaluation-only path. Struct composites resolve
their type and walk entries in order with the first entry setting
the keyed or positional mode: minority entries report mixture and
drop, positional entries after mixture report separately, and
accepted values evaluate and convert in order with positional
arity checked at the end; keyed call entries gate void and
multi-result calls at the value span without converting, while
positional call entries splice results in order; other composites
keep the unchecked path. Unresolvable field types still evaluate but skip conversion.
A valued return, or a bare
return outside unnamed results, diverges the walk: the next statement reports
the unreachable diagnostic at the return span and the rest stays unchecked.
Conditionals check their conditions and walk their branches. `if`
initializers declare in the statement scope for the condition and
both branches; branch blocks open child scopes while taken `when`
branches keep the enclosing one so their declarations stay visible.
Only the taken `when` branch walks; anything untaken stays
unchecked, and branch returns never diverge the outer walk. Loops
check headers in source order in the loop scope: initializers,
conditions, and posts, numeric-range bounds gated per bound with
integer names declared, stopping at the first failed bound, or
iteration bindings answered through the loop header with only
bound names declared. Void call iterables report once while
multi-result calls splat results into names; reported or poisoned
headers leave names undeclared while their bodies still walk. Bodies walk one scope
deeper with the loop depth held; unlabeled breaks and continues
validate against it and diverge, while anything labeled or
misplaced reports without diverging. Only unconditional loops
inherit completion. Switches check the header, unwrapped from
its value wrapper, in source order in a dedicated scope, then
walk each case body one scope deeper: case values convert
through the semantic switch entry with duplicates and extra
defaults reported there, and fallthrough keeps only non-final
cases open. A switch completes only with a default and every
case completing. Type switches check the header in source order
in a dedicated scope, then resolve each case item to a variant
type or `nil` through the semantic type-switch entry with
unknown variants, repeats, and uncovered variants reported
there; each case body walks one scope deeper with the binding
declared at its clause type, `fallthrough` reports, and the
statement never completes. `#partial` over a type switch walks
with exhaustiveness suppressed; other control directives keep
the unchecked path. Labeled statements
declare the label, report repeats and blank names, and walk the
attached loop, switch, type switch, conditional, or block with
the label pushed; other attachments keep the unchecked path. A labeled
block walks in a child scope, so its declarations stay inside,
and it never diverges the outer walk: statements after the block
always run again. Labeled breaks and continues resolve
against the enclosing labels first, then scope names, and
diverge on success. Branch statement trees accumulate in
walk-owned storage for completion.
The first statement outside the checked shapes aborts the walk with
no findings, so deeper control flow never misreports. Calls,
indexing, slicing, and selection inside bodies answer through the
same file-level entry points, and forward file references resolve
across fixpoint passes. Unlisted shapes keep the silent unchecked
path.

Call-policy directives retain hash/name/call provenance as statement or value
wrappers with exact source/span/full-stream association. Decoded call literals
use authentic origins into independent caller buffers that survive source/tree/
scratch cleanup; literal findings remain independent of grammar success. Semantic
checking resolves convention validity, tail-call applicability, call identity,
and evaluation timing. Directive spelling alone decides no inlining, retention,
effect, or removal permission before lowering or default DCE.

Unroll bodies retain argument, binding, input, body, and nested-region roles as a
distinct iteration artifact. The driver associates it with its original body range
without sharing tree-local IDs or inferring an expansion schedule. Argument/bound/
body literals decode through authentic origins into independent caller buffers
that survive source/tree/scratch cleanup. Grammar and literal findings remain
separate from amount/argument policy, constant intervals, collection capability,
generic instantiation, and unroll-specific branch validation. Required checking
of empty inputs/bodies, one-time input evaluation, iteration values/indices, defer
effects, traps, and roots must remain explicit before expansion or default DCE.

Foreign outline regions, including attributed attachments, can be consumed through
the explicit foreign-declaration entry using their exact source/span/full-stream
range. The result belongs to a separate immutable tree with its own IDs and
findings; the outline is never patched. Import paths retain ordered expression
syntax and authentic origins for separate literal decoding into caller-owned
bytes. Source, outline, grammar tree, and scratch lifetimes cannot invalidate those
buffers. Literal success does not prove constant-string or path-policy validity.

`Foreign_Body_Region` carries a counted foreign-declaration grammar obligation,
including for an empty body. Ordinary body grammar cannot discharge its context,
permitted declarations, 'when' selection, attributes, or foreign-specific policy.
Whole-selection opaque path handoffs also remain counted, with no declaration ID.
Required checking of unused signatures and library paths remains distinct from
emission reachability. Imports can be omitted from linking when their symbols
are unused under the selected policy; the spelling 'foreign' supplies neither
unconditional retention nor permission to skip validation. Library/path resolution,
scope, conventions, target ABI, symbol names, address escapes, effects/traps, and
roots/dependencies must be explicit before lowering or default reachability/DCE.

The foreign-body entry consumes an exact header body range into a separate owned
artifact. The driver supplies enclosing file/procedure placement explicitly and
retains the returned scope along with header/library/source/range association.
Direct-item grammar, placement findings, selected 'when' semantics, declaration
policy, literal values, nested procedure-body regions, and symbol/library/ABI
obligations remain distinct. All branches retain syntax; a literal condition grants
no pruning or diagnostic permission. The reference can leave non-declaration items
inside foreign 'when' unchecked, even in an active branch; do not impose ordinary
statement semantics or infer executable effects from written syntax alone.

Attribute and body literals decode through authentic raw origins into caller-owned
buffers. Foreign-body and ordinary procedure-body artifacts keep independent IDs;
the ordinary body entry resets context instead of inheriting foreign placement.
Releasing header/body/source/scratch owners cannot change independent trees or
decoded buffers. Opaque whole-body handoffs retain placement and counted grammar
obligations. Zero regions cannot authorize semantic success, library retention,
root creation, or default DCE removal.

Procedure signatures can publish a nonzero expression/type handle with counted
token-only body regions. The driver retains signature findings and every body
obligation; only statement/body grammar can discharge those regions. A clean
signature never authorizes compilation of its body. Calling-convention strings
and parameter defaults retain raw origins for separate literal decoding into
caller-owned storage. ABI/convention validity, file feature policy, constness,
foreign body requirements, and result/control-flow checks remain distinct
obligations before semantic use or liveness analysis.

Parameter prefix entries retain written order, names/hash origins, and declaration
association across nested procedure types. 'using' is an entry in that same ordered
list; structure-field prefixes keep their separate field layout. The driver keeps
prefix diagnostics, literal defaults, body regions, and semantic obligations
independent. Source policy controls 'using'; semantic checking establishes pointer/
capture constraints, constant arguments, conversions/broadcasting, explicit ABI,
C variadic rules, and required checking timing. Prefix spelling cannot establish
purity, no-capture, address-escape roots, or DCE removal permission. Decoded defaults
and body literals remain in caller storage after artifact/source/scratch cleanup.

Shared-name prefix wrappers retain the distinction between declaration-leading
prefixes, later binding metadata, and the binding itself. Consumers traverse the
documented wrapper roles instead of flattening all name leaves or propagating
every prefix to semantic flags. The selected reference can ignore a later-name
prefix in the first declaration while rejecting it in a subsequent declaration.
Preserve source findings, applicability/checking provenance, independent body
regions, and literal ownership before lowering or default reachability/DCE.

Body attributes retain ordered metadata separately from the attached declaration
and its binding names. Attribute values decode through authentic raw origins into
independent caller buffers. Body artifacts retain exact source/span/full-stream
association and their own IDs; releasing the outer tree cannot alter them.
Semantic checking resolves applicability, value/type/constant requirements,
duplicate processing order, private/link/export/result-use policy, and required
generic checking provenance before lowering. Context checks such as deferred-
declaration restrictions must account for the attribute wrapper. Written metadata
cannot supply roots, retention, purity, or DCE permission. File outlines use the
same ordered metadata roles under an attachment wrapper, with ordinary outlined
value/import declarations or a whole foreign region. Attribute entry values remain
`Value_Region` children. The driver separately parses each in ordinary value
context with ranges disabled, preserving source/span/full-stream association and
its own findings, literal decoding, and counted body/opaque-region obligations.
It never reuses IDs across trees, patches the outline, flattens metadata names
into bindings, or treats structural success as full grammar success. Releasing
the outline/source/scratch leaves independent expression trees and decoded caller
buffers valid. Foreign grammar and complete file/package policy remain separate.
Whole attribute-group `Region` children caused by constraint/value ambiguity carry
independent attribute grammar obligations, including entry names, values, and
comma ownership. The driver discharges each through the attribute-group entry
into a separate artifact associated by source/span/full-stream range, never by
patching the outline or reusing tree-local IDs. Entry values there are parsed
expressions with authentic raw origins for literal decoding; nested body
regions, literal findings, policy, and semantic obligations stay independent. Traversing only attribute `Value_Region` nodes cannot discharge
file grammar. Required diagnostics, literal errors, nested body regions,
effects/traps, and address escapes
remain independent of apparent declaration use and observation settings.

Polymorphic names/patterns, typeid specializations, and constraint lists retain
source roles without resolved bindings or instances. The driver preserves every
body region and separates syntax/declaration diagnostics from checks required
when a generic procedure is instantiated. Required checking cannot be inferred
from liveness alone, and unused bodies must not automatically receive every
instantiation-dependent semantic check. Constraint/default literals decode through
raw origins into caller storage. Discharging a body region creates a distinct
artifact associated by source/range; it does not establish a valid specialization,
clear prior findings, or authorize default DCE removal.

Record headers retain parameter defaults, specialization syntax, and constraints;
unnamed fields retain types without fabricated source names. The driver preserves
their findings, nested body regions, raw origins, and independently owned decoded
literal buffers. Required declaration/default checks and instantiated field/type/
constraint checks remain separate from liveness and layout. Unused record syntax
and all written initializer effects must remain available until semantic analysis
establishes valid specializations, dependencies, and retention decisions.

Specialized type artifacts distinguish matrix dimensions, bit-set domains/backing
types, and bit-field types/widths/tags. The driver retains omitted annotation
operands as semantic obligations, alongside all source findings and nested regions.
Literal leaves decode through authentic raw origins into independent caller
storage. Constant evaluation, permitted types, packing/layout, instantiated checks,
and required declaration checks remain separate from default liveness; initializer
effects and invalid unused ordinary types cannot be discarded by apparent usage.

Procedure groups retain the `proc` operator and ordered entry expressions with
exact source/span/full-stream association and authentic raw origins. Overload
identity, membership validity, call mapping, and declaration/instantiation
checking timing remain separate semantic obligations; spelling alone grants no
retention or removal permission before lowering or default DCE.

File-level `when` selections retain conditions as `Value_Region` obligations
under `Condition` wrappers with exact source/span/full-stream association.
The driver discharges each condition through the ordinary expression entry
without range permission into a separate artifact with its own IDs and
findings, decoding leaves through authentic raw origins into caller-owned
buffers. Branch declaration regions, foreign regions, and nested selections
keep their existing entries and obligations. Required checking on every
branch, selection, initialization, and retention remain distinct from
emission reachability; a literal condition grants no pruning permission.

Owned package inputs assemble caller-supplied files without filesystem
access. `assemble_package` borrows snapshots, token streams, and outline
nodes, decodes import paths into a caller text pool, and records imports,
internal edges, and findings in caller arrays with caller trail and path
scratch. Clause consistency is enforced per directory, duplicates only on
locally certain collisions (repeated explicit aliases, repeated unnamed
paths), and cycles by deterministic per-file depth-first search over
lexically resolved relative imports. Unused and external imports are never
errors; derived-name collisions across distinct paths, path existence, and
loading stay downstream. Lookup is pure string matching over supplied paths.

File and build-tag selection evaluates `#+build` constraints against an
injected target configuration with no filesystem access.
`select_package_files` reads file-tag text through authentic token spans,
parses one comma-OR line after another with all-lines-AND semantics, and
records per-file decisions with build-line counts and the first failing
line. Words hold on equality with the configured operating system or
architecture, except `ignore`, which never holds even negated; unknown
words and malformed lines are hard errors with word-precise spans, while
excluded files vanish silently and non-build tags never select. Tag text,
decisions, and findings use caller buffers whose exhaustion fails closed.

Source discovery routes one package directory through the injected
platform capability. `discover_sources` lists, canonicalizes, reads, and
digests regular files in deterministic identity order into caller buffers,
recording the canonical root, per-file identities/contents/digests, skip
counts, truncation, and the first platform failure. Lookup stays pure
string matching inside `assemble_package`; discovery never resolves
imports, crosses directories, or allocates, so cleanup is caller buffer
reuse and I/O failures stay distinguishable from source and configuration
failures.

Import search-path resolution maps assembled spellings to directory
identities with no filesystem access. `resolve_imports` anchors relative
spellings at the importing package's canonical root and `collection:rest`
spellings at configured collection directories, cleaning `.`/`..`
lexically and failing absolute spellings, malformed rests, unconfigured
collections, and root escapes closed with findings on the import's own
span. Default names derive from the last path segment, never from the
target's package clause; visibility is not resolved here but checked where
selectors resolve. Existence is proven later by discovering the resolved
directory. Identities borrow the caller pool and names borrow alias or
identity bytes, so cleanup is caller buffer reuse.

Request validation checks injected identity and target policy before any
checking, loading, or lowering. `validate_request` requires display names
and a well-formed source suffix, a complete target description with a
positive byte-multiple pointer width, and a nonempty set of distinct input
paths, reporting identity, target, and input problems under distinct codes.
Failures classify as configuration or source; I/O, cancellation, and
internal classes exist for the stages that own them. Empty versions stay
legal, output policy belongs to later commands, and validation allocates
nothing, so cleanup on every path is trivially deterministic.

Full-unit discharge walks every region obligation of one outlined file
through its grammar entry and repeats for nested obligations exposed by
each parsed artifact. `discharge_unit` borrows the snapshot, token streams,
and outline nodes, reuses caller node/message scratch, records one outcome
per discharged region, and decodes literal leaves into caller pools.
Import paths are skipped as package policy, not grammar; directives,
statements, and unrecognized regions stay opaque. The result reports found,
discharged, opaque, and skipped regions, decoded literals and value errors,
aggregated diagnostics, error state, capacity exhaustion, and a `complete`
flag. Semantic input requires a complete unit with no errors. No stage but
the driver performs this composition; no allocation, I/O, semantic lookup,
or target policy is involved.

Type directives retain ordered hash/name/operand wrappers, with '#type' as a
distinct helper boundary. They remain separate from parameter prefixes and from
resolved layout/ABI policy. The driver keeps constructor findings, nested body
regions, and literal-value findings independent. Bounds decode through authentic
raw origins into caller buffers that survive source/tree/scratch cleanup. Semantic
checking resolves nested policy replacement, constructor applicability, element
types, dimensions, and instantiation timing with an explicit target. Required
constructor checks cannot be skipped because a generic body or branch is unused;
element checks can depend on instantiation. Initializer evaluation and storage
order, effects/traps, address escapes, and roots require explicit semantic evidence
before lowering or default reachability/DCE. Written tags supply no retention or
removal permission.

Aggregate header tags retain names, arguments, source order, and syntax warnings.
The driver publishes every warning even when grammar has no errors, preserves
prior errors independently, and applies explicit warning promotion/presentation
policy. Diagnostic rendering resolves live snapshots into caller-owned bytes;
decoded tag literals have independent caller storage. Constant alignment, layout,
nil policy, declaration/instantiation checking, and default liveness remain distinct
obligations. Required warnings/errors and initializer effects cannot disappear
because the tagged type or a containing generic declaration appears unused.

The body entry point consumes an exact statement-context region into separate
caller-owned nodes/messages, which can form a distinct immutable syntax tree.
The driver associates the original region with the new result by source identity,
full-stream token range, and span. It never interchanges tree-local IDs or mutates
the source artifact/result. A discharged outer region can expose nested procedure
regions that must remain counted. Body source findings, literal values, semantic
scope/arity/effect checks, and remaining grammar obligations all participate in
success. Decoded body literals retain caller storage independently of every tree,
workspace, and source lifetime. Statements after exits remain available for
reference-required diagnostics and later explicit reachability analysis.

Procedure suffix tags stay on the original signature artifact when body grammar
is consumed into a separate tree. Associate policy with bodies through source
identity, full-stream range, and span; IDs remain artifact-local. Semantic analysis
must validate optional-result arity/types and exclusion, foreign markers, and
checking-policy scope before lowering. Required signature checking can precede
generic instantiation even when nested body checks are deferred. Default liveness
cannot suppress those diagnostics or discard effects/traps based on tag spelling.
Grammar workspace reuse never supplies hidden checking policy to body parsing.

Conditional body artifacts retain all written branches and nested grammar
obligations. A literal condition is not permission for the driver to discard a
branch. Required syntax checking, 'if' semantic checking, selected 'when' semantic
checking/visibility, configured style policy, and subsequent liveness remain
separate obligations. Header and branch literals decode through raw origins into
caller storage independently of artifact/source/scratch cleanup.

Loop body artifacts retain initializer, condition, post, iteration input/bindings,
and body roles without assigning an evaluation schedule. Nested procedure regions
and literal errors remain independent obligations. Numeric-range bound checking,
collection evaluation, defer/continue/post/break effects, branch targets, binding
scope/shadowing, and literal-false body checking require semantic validation before
lowering and default liveness. Decoded loop literals retain caller-owned buffers
independently of body artifacts, source snapshots, and grammar workspace reuse.

Switch artifacts retain all headers, bindings, cases/defaults, and written branch
statements. The driver keeps nested procedure-body regions and literal findings
independent of the outer body's grammar result. Duplicate/default/type-coverage
checks, unmatched-case checking, binding/scope rules, branch targets, case-value
evaluation, and fallthrough/defer/loop effects must be validated before lowering
and default liveness. A literal header or a written default does not authorize
discarding other cases. Switch and case literals decode through raw origins into
caller-owned buffers independently of artifact, source, and scratch lifetimes.

Labeled body artifacts retain declaration/attachment and branch-reference
provenance without binding names or creating control-flow edges. Label namespace,
scope/procedure boundaries, forward visibility, duplicate/blank names, use as a
value, break/continue applicability, and deferred effects require semantic
validation before lowering or default liveness. Nested body obligations remain
counted across labeled constructs. Immutable name/token queries survive source
and workspace release; resolving their bytes/raw origins still requires those
owners. Decoded literals retain independent caller-owned storage.

Reachability and dead-code elimination are default, first-class compiler capabilities in every normal build mode. The driver supplies explicit roots and sequences validated analyses before emission; debug output and optimization level cannot silently disable semantic liveness.

Resolution translates syntax trees into semantic type Handles without
invoking type checking. `resolve_type` matches reference operand spellings
for builtin, integer, and float widths, with `u128`, `i128`, and sized
floating-point forms supported. Poly bindings mint one fresh `Poly` per
`$` name per scope via `artifact_poly` and reuse it on later lookups, so
plain `T` and `$T` never collide and separately named variables stay
distinct. Composite spellings resolve recursively; fixed-array dimensions
come from literal `count` when direct, otherwise the resolution fails
closed. Resolution is memoryless across invocations, allocates and owns
only its own scratch, and borrows the caller's syntax nodes for the call
duration only. The count binding is additionally answerable by
`resolve_poly_count`. Undeclared, unbound, and composite-expression
failures return typed errors — not findings — with the callee's nodes
outliving this package's return by policy.

Declaration checking owns one semantic artifact per `check_unit` call,
which is why this package imports `core:mem`: the artifact, its
declaration descriptors, and the checker scratch all allocate from the
caller allocator and destroy before return on every path, including
tool failures. The caller retains the outline nodes (discharge reuses
its own buffers) and lends parse, decode, message, label, note,
and text pools; findings copy out in source order per the
diagnostics contract
and the pass never retains them. Checker scratch rides a
declaration-local 64KB stack arena rather than the shared heap:
constant folding runs `big` temporaries, and sharing the heap lets
those temporaries collide with checker-owned blocks (a use-after-free
that zeroes recorded symbols and crashes cleanup). One small rational
fold needs several kilobytes, so the budget covers roughly ten chained
folds; exhaustion fails the declaration as a capacity error, never as
corruption. Cleanup defers sit at `check_unit` function scope: a defer
inside the counting conditional would fire at block exit, freeing the
buffers before use. Names record with uninferred types before values
so forward references resolve across fixpoint passes; inferred types
assign back once values check. Stalled declarations (dependency
cycles, unknowable types), non-generic calls, selectors,
composites, and other unevaluated shapes stay unchecked with no
findings. The nil initializer travels as a value flag into the
semantic declaration checker, which owns the untyped, constant, and
conversion findings. Procedure literals whose signatures declare `$`
variables record one generic each: ordered call parameters with
resolved patterns, declared variables in first-appearance order,
the single result type, and the procedure type, all allocated from
the caller allocator and freed with the unit. Calls resolving to a
recorded generic evaluate their arguments in order and answer the
instantiated result through the semantic poly call checker, so
arity and conversion findings surface at the call span; calls whose
callee is still untyped defer to a later fixpoint pass. Calls
resolving to a concrete procedure type (including procedure values
held in variables and aliases) evaluate their arguments the same
way and answer the single result through the semantic call
checker; non-procedure, polymorphic, and otherwise uncountable
callees keep the unchecked path, as do clean void and
multi-result calls, whose value positions belong to later work.
Non-generic procedure literals record constant parameter defaults
evaluated in the parameter scope, so omitted arguments fill them;
unevaluated and non-constant defaults record nothing and keep
the type.
Index expressions with a single subscript evaluate the base and
the index in order and answer through the semantic index checker,
so bounds and key findings surface at the subscript span; matrix
indices, slices, and other subscript shapes stay unchecked, and
deferred or poisoned sides propagate without invoking the checker.
Checker batches carrying error findings poison the value after
draining, while warnings keep it. Struct literals resolve to an
aggregate over one member scope holding a variable symbol per
named field, with field types resolved recursively; parameterized,
where-claused, and tagged aggregates, `using` and unnamed fields,
defaulted fields, duplicate names, and `$` variables fail the
shape without findings. Union literals resolve to an aggregate
over one member scope holding a blank variable symbol per
variant type, with variant types resolved recursively;
parameterized, where-claused, and tagged unions fail the shape
without findings. Dotted selections with one base and one
name answer through the semantic field checker, so missing-field
findings surface at the selection span; a base naming a type
answers through the type-position checker instead, so enum values
resolve with their constants and other types report the
type-position shape; arrow selections and other shapes stay
unchecked. Slices with one colon and at most one bound
per side evaluate the base and each written bound in order and
answer through the semantic slice checker, so bound findings
surface at the subscript span; failed bases stop before the bounds
evaluate, both bounds gate in source order with reported bounds
continuing as zero for order checking, and poisoned bounds abandon
the slice; matrix indices and other subscript shapes stay
unchecked. A `::` value resolving cleanly as a type
rekindles its symbol to a type name and assigns the type, so named
aggregates and aliases declare usable types; `enum {...}` values
resolve through the enum entry with an integer base (explicit, else
the default `int`), evaluated explicit values, duplicate-member
(`SEM028`) and non-integer-base (`SEM029`) findings, and checked
entries, deferring values that name sibling members; anything else
falls through to value checking. Body `::` enum values declare
through the same entry in the body scope. A colon between a typed
declaration's type and value regions binds a typed constant, which
checks with constant requirements. Bare procedure names conclude
as procedure bindings when untyped or when the typed goal matches
the procedure type, and otherwise check through the normal typed
paths with the signature rendered as the mismatch source.
Concluded constants record their value by
symbol, so later uses answer the constant (untyped ones staying
untyped), with shadowing safe through unique symbols. Undeclared type names defer when the
name is declared but still untyped, and report otherwise.
Non-generic procedure literals record their procedure type over
parameter and result scopes, with results resolved with the
parameters in scope; up to 32 results read in order with distinct
member names, while polymorphic, unresolvable, where-claused, and
tagged shapes stay untyped without findings. Non-generic
procedure literals check return completion: valued
procedures with unnamed single results must return on every
straight-line path, while void, named-result, and multi-result
signatures conclude without examining the body, as do bodies
holding anything outside plain statements and returns. The
provisional check-only target is 64-bit little-endian by explicit
default, never inferred from the host; target flags ride with later
driver work.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
