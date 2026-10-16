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
comma ownership. Traversing only attribute `Value_Region` nodes cannot discharge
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

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
