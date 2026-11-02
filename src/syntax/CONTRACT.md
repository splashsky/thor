# syntax contract

`Tree` is an opaque owner of immutable copied `Token` and `Node` records.
`create_tree(snapshot, tokens, nodes, allocator)` validates before allocating and
returns an owner only on success. `destroy_tree` frees through the stored explicit
allocator and zeros the handle; nil handles/pointers are safe. Never forge a handle
or use aliases after destruction. Mutation/destruction requires exclusive ownership;
cancellation is between calls. Source text and raw trivia remain with their source
and lexical owners, not the tree. Those owners are required only when consumers
resolve source bytes or raw token origins; tree value queries do not borrow them.

`Node_ID` is one-based within a tree; zero is invalid and root is one.
`Node_Ref` pairs an ID with a source span. IDs from different trees are never
interchangeable. `Token_Index` is a zero-based normalized token index, distinct from
the raw `lexer.Token_Index` carried by `Token.origin`. `Token_Range` uses half-open
token indices. `Token` carries kind, byte span, raw origin, and synthetic marker;
`parser.Input_Token` is an alias of this shared immutable vocabulary. This dependency
keeps the storage seam independent of parser algorithms and prevents duplicate
token representations. `Kind` and `Node` describe file structure, parent, source
span, and token range, never resolved types, values, layouts, or semantic liveness.

`validate_tokens` allocates nothing. It checks source identity/bounds, ordered
nonoverlapping spans, nondecreasing raw origins, one terminal empty EOF at source
length, and normalized token forms. Only synthetic semicolons have empty non-EOF
spans. Trivia other than file tags and all backslashes are excluded. Authentic
normalizer output is required; validation does not re-lex spellings, authenticate
origins, or prove that no input tokens were omitted. Source and arrays are borrowed
and unchanged during validation/creation; they must not alias output storage.

Nodes must appear in depth-first preorder with parents before children. Root covers
the entire source and all tokens including EOF. Other nodes exclude EOF and have
source spans derived from their token endpoints (empty ranges use the start point).
Parents contain children; sibling ranges are ordered and nonoverlapping. Creation
rejects invalid kinds, topology, ranges, and allocation-size overflow. Counts fit
u32 IDs and host allocation sizes. `Error` separates invalid source/tokens/nodes,
allocator and allocation failures, size overflow, and invalid query handles/indices.
Every failure returns a nil tree and releases partial allocations. The `core:mem`
dependency supplies only explicit allocation and cleanup; no context allocator or
external services are used implicitly.

`node` and `token` return records by value. `first_child` and `next_sibling` return
zero at the end of traversal, or a distinct query error for an invalid owner/ID.
Queries allocate nothing and expose no mutable slices or internal storage.
Traversal order is source/preorder, independent of allocator or scheduling.
Immutable queries may run concurrently while the owner remains alive. Consumers
retain their owning tree with all IDs.

`Package_Clause`, `Import_Declaration`, `Value_Declaration`, and `Name` record
declaration structure. `Type_Region`, `Value_Region`, and `Region` retain token
ranges whose grammar must be validated before semantic use. A tree is a storage
artifact: its existence proves neither grammatical nor semantic correctness.
`Invalid` can carry recovered syntax. Source-error authorization belongs to the
producer's separate result and diagnostics, never to a nonzero node ID.
An import path `Value_Region` may contain its written `Literal_Expression`;
path decoding and package resolution remain separate obligations.

`Declaration_Region` wraps an explicitly selected declaration range in a separate
grammar artifact. `Foreign_Import_Declaration` contains 'foreign' and 'import'
operators, an optional written library `Name`, and `Foreign_Path_List`. The list
contains value-expression children in written order; its range includes braces
for a braced list or the literal token for a single path. An absent library name
has no fabricated leaf; derivation and binding policy remain separate.
In a complete file tree a file-level `Region` can contain a parsed foreign
declaration, rather than representing an unparsed obligation.
`Foreign_Block_Declaration` contains 'foreign', an optional written library name,
and `Foreign_Body_Region` spanning its braces. In a separate foreign header
artifact this body is token-only and is a foreign-
declaration grammar obligation, including when empty, distinct from an ordinary
statement-body artifact. Missing children may be omitted with producer findings.
These nodes retain full-stream origins and artifact-local IDs without decoded
paths, library resolution, scope, ABI, target, effects, roots, or liveness policy.
Generic storage validation cannot authorize foreign body or path semantics.

A token-only `Foreign_Body_Region` in a foreign header is an independent grammar
obligation. In a foreign-body artifact or complete file tree the same range kind wraps a parsed
`Foreign_Declaration_Block`. That block includes braces and ordered direct items.
`Foreign_Value_Declaration` shares the local declaration's prefix/name-list/colon/
type/initializer/value-list layout, with foreign scope retained as a distinct role.
Attribute wrappers can attach to these declarations. Conditional branch blocks
retain ordinary `Block_Statement` layouts and all written branches, with foreign
declaration children; direct-item restrictions do not flatten into every branch.
Recovered blocks can contain invalid direct items with separate producer findings.
Enclosing file/procedure placement is retained in the parser result, and library
association in driver-owned provenance, not inferred from node shape or names.
Nested procedure-body regions remain independent ordinary-body obligations.

`Type_Directive` and `Helper_Type` contain the hash `Operator`, directive `Name`,
and type operand in that order. '#type' uses `Helper_Type`; other recognized type
directives use `Type_Directive`. Nested wrappers preserve every written policy and
its source order rather than flattening them into layout flags. Parentheses and
type-directive wrappers preserve distinct roles; a helper type is not a transparent
constructor wrapper. Missing operands can be absent with producer findings.
Tokens retain their full-stream ranges and authentic raw origins. Storage validity
does not establish a valid type, resolved policy, target layout, or liveness proof.

`Basic_Directive` has hash `Operator` then directive `Name`, retaining its exact
range and raw origins without fabricated identifier bindings or literal values.
Calls use ordinary `Call_Expression` and `Argument_List` roles; direct assertion/
panic statements use `Expression_Statement`. Recovery can retain a bare directive
with producer findings. These nodes neither authorize external reads nor resolve
source/caller metadata, compile-time evaluation, checking timing, or liveness.

`Checking_Statement` and `Checking_Expression` have hash `Operator`, policy `Name`,
then attachment, preserving written order, exact ranges, and raw origins. Their
kinds retain entry context rather than resolved checking flags. Missing operands
can be absent with producer findings. Nested policy, label, and attribute wrappers
remain explicit; consumers follow their target roles without flattening names or
propagating flags across parentheses, nested bodies, or independent artifacts.
These nodes supply neither an effective checking mode nor proof of purity, roots,
trap suppression, retention, or removal permission.

`Control_Directive_Statement` has hash `Operator`, directive `Name`, then attached
statement. `Partial_Expression` has hash, name, then value expression. All written
wrappers retain order and provenance; recovery can omit an attachment with
producer findings. A label can precede or follow a control directive through
explicit `Labeled_Statement`/directive nesting. Separate kinds preserve entry
context without resolved coverage, collection capability, initialization values,
checking flags, control-flow edges, or retention/removal permission. Nested bodies
and independent artifacts do not share policy state.

`Call_Policy_Statement` has hash `Operator`, policy `Name`, then attached
statement. `Call_Policy_Expression` has hash, name, then value expression. All
written wrappers retain order and provenance; recovery can omit an attachment
with producer findings. Separate kinds preserve entry context without resolved
inlining decisions, calling-convention validity, tail-call applicability, or
retention/removal permission.

`Unroll_For_Statement` has hash `Operator`, directive `Name`, optional
`Argument_List`, 'for' operator, optional binding `Name_List`, 'in' operator,
iteration input, and body. Its argument list is independent of call syntax;
named entries use ordinary `Named_Argument` roles. An empty explicit list can
remain with producer findings, distinct from absent parentheses. Bindings contain
written names without fabricated discards. Recovery can omit missing children.
The node retains raw origins and artifact-local roles without an expansion amount,
iteration instances, evaluated bounds, branch edges, or liveness decisions.

Expression nodes preserve written operand order. `Identifier_Expression` and
`Literal_Expression` are leaves; their tokens retain raw origins and spelling.
`Operator` holds exactly the operator token selected by the parser.
`Unary_Expression` has operator then operand; `Binary_Expression`,
`Or_Else_Expression`, and `Range_Expression` have left operand, operator, then right
operand. `Parenthesized_Expression` retains its child and enclosing token range.
`Implicit_Selector_Expression` has dot operator then name. `Conditional_Expression`
has first expression, operator, middle expression, separator operator, and final
expression in source order. Inspect operator kinds to distinguish condition/value
roles for `?`, `if`, and `when`; written order is not an evaluation schedule.
Recovery may omit missing children, so consumers retain the producer's findings.
Storage validation checks generic topology/ranges, not these grammar arities.
Expression nodes perform no type checking, literal decoding, folding, or liveness
decisions. An opaque region still carries a grammar-validation obligation.

`Selector_Expression` has base, dot/arrow operator, then name. The operator
distinguishes ordinary selection from arrow-call syntax without resolving a
receiver. `Call_Expression` has callee and `Argument_List`; the list range includes
parentheses and retains argument children in source order. `Named_Argument` has
name expression, '=' operator, then value. `Spread_Argument` has '..' operator then
value. Commas and closing delimiters remain in token ranges. Lists can be empty.
`Index_Expression`, `Slice_Expression`, and `Matrix_Index_Expression` have base and
`Subscript`. The subscript includes brackets and has lower/index expression,
separator operator (':' or ','), then upper/column expression, omitting absent
bounds. Absence and separator position retain bound roles without sentinel nodes.
`Dereference_Expression` and `Or_Return_Expression` have operand then operator.
`Or_Branch_Expression` adds an optional label name. `Type_Assertion_Expression`
records operand, '.' operator, and either '?' operator for an inferred assertion
or a `Type_Argument` for a typed assertion.
All layouts allow missing children during recovery and require producer findings.
These nodes preserve effects/control provenance; they do not resolve calls,
reorder arguments, check types, or authorize dead-code elimination.

`Pointer_Type` and `Distinct_Type` have prefix operator then element/type child.
`Multi_Pointer_Type`, `Slice_Type`, `Array_Type`, `Dynamic_Array_Type`, and
`Fixed_Dynamic_Array_Type` have `Type_Parameters` then element type. The parameter
range includes brackets and contains any pointer/inference/dynamic marker,
explicit capacity separator, and bound/capacity expression, in written order.
`Map_Type` has 'map' operator, bracketed `Type_Parameters` containing the key, then
value type. Missing parameter/element children can remain absent during recovery.
`Type_Argument` includes destination parentheses and its parsed child.
`Cast_Expression` has cast/transmute operator, `Type_Argument`, then operand.
Named and type-producing expressions retain existing identifier/selector/call
node vocabulary; only semantic resolution decides whether they denote types.
`Type_Region` can contain parsed type children as well as token-only obligations;
consumers retain the parser's separate error/region result. These nodes retain
source provenance and do not select sizes, evaluate bounds, convert bits, or prune
declarations.

`Matrix_Type` has keyword operator, bracketed `Type_Parameters`, then element type.
Its parameters retain row expression, comma operator, and column expression.
`Bit_Set_Type` has keyword operator and bracketed `Type_Parameters` containing
domain expression, optional explicit ';' operator, and optional backing type.
Range domains remain `Range_Expression` nodes, independent of enclosing range
permission. Missing annotation dimensions are absent children; a written comma
retains their positions without invented values.

`Bit_Field_Type` has keyword operator, backing type, and braced `Field_List`.
`Bit_Field_Declaration` has `Name_List`, ':' operator, type, '|' operator, optional
`Bit_Width`, and optional literal tag. A width wrapper has the written expression
child, preserving its role separately from the field type. Recovery can retain
multiple/invalid names, omit missing children, or retain an invalid list entry.
An omitted annotation width has no invented expression. These nodes do not
evaluate dimensions/domains/widths, determine permitted types or bit packing,
select backing storage, infer effects, or authorize skipping required checking.

`Composite_Expression` has an optional type child then an `Element_List` whose
range includes braces. Bare literals omit the type child. Positional elements
are direct expressions; `Element_Value` has key/index/range expression, '='
operator, then value. `Struct_Type`, `Union_Type`, and `Enum_Type` have keyword
operator, optional record `Parameter_List`, optional enum base type, optional
`Aggregate_Tag_List`, optional record `Where_Clause`, then a brace-delimited
`Field_List`. Record parameter lists use `Parameter_Declaration` entries,
including plain or '$' names, top-level
'typeid/type' specialization, and optional defaults. Struct
lists contain `Field_Declaration` nodes with optional 'using' operator,
`Name_List`, ':' operator, type, any recovered default '=' and value, and optional
literal tag, all in written order. `Name_List` retains individual `Name` children
and comma tokens within its range. Unnamed struct fields omit both `Name_List`
and ':'; their type and any written 'using' prefix remain. No implicit blank
name token is invented. Recovery can retain invalid children or omit a field
whose type could not start. Union lists contain type nodes. Enum lists
contain `Enum_Field` nodes with name expression and optional '=' operator/value.
Missing children are omitted during recovery. Lists can be empty. Generic storage
validation does not impose grammar arities, resolve names, map fields to storage,
choose enum numbers, evaluate keys/values, or authorize implicit allocation.
Record parameter defaults/constraints do not establish a valid specialization,
constant value, instantiated field type, layout, or checking schedule.

`Aggregate_Tag_List` contains ordered `Aggregate_Tag` entries between a record's
parameters and constraints/body. Each tag has '#' operator, written `Name`, and
an optional expression argument. Parenthesized arguments retain ordinary grouping
nodes. Aliases preserve their written names; no alignment or nil/layout policy
is encoded in storage. Missing/invalid names and arguments can remain absent with
producer findings. Lists/arguments preserve raw origins and nested body regions.
Warning/error state remains in the producer result, independent of node presence.

`Procedure_Type` has keyword operator, optional `Calling_Convention`,
`Parameter_List`, optional arrow operator, optional `Result_List`, optional
`Where_Clause`, and optional `Procedure_Tag_List`, in source order.
`Calling_Convention` contains one raw string token;
its value/ABI requires
separate decoding/resolution. Parenthesized lists include their delimiters.
An unparenthesized single result list covers its type declaration; a diverging
result list contains the '!' operator. Absent results and empty '()' results
remain distinct. Lists contain `Parameter_Declaration` entries with optional
`Parameter_Prefix_List`, optional `Name_List`, optional ':' operator, optional type,
optional '=' operator/default value, and any recovered tag. Unnamed entries have
no invented name child. `Variadic_Type` has '..' operator then element type.

`Parameter_Prefix_List` contains ordered `Parameter_Prefix` entries before names
or an unnamed type. An entry has a 'using' operator alone, or '#' operator followed
by written `Name`. Recovery can omit the name with producer findings. The list
range can include synthetic separators following a prefix. Plain structure fields
retain their existing 'using' operator layout; record parameters use the signature
list layout even when a prefix is rejected. No normalized flags or inferred names
are stored. Prefix presence does not validate aliasing, escape/capture rules,
constant arguments/defaults, conversions, broadcasting, ABI, C variadic calls,
file policy, required checking timing, effects/traps, or liveness.

A signature `Name_List` can include `Prefixed_Name` alongside ordinary `Name` and
`Polymorphic_Name` children. The wrapper has `Parameter_Prefix_List` then a plain
or polymorphic binding name. Recovery can omit the binding with producer findings.
The wrapper range starts at its prefix and ends at the binding; comma separators
remain in the containing list. Leading declaration prefixes keep their separate
declaration-child position. Metadata names are distinct from binding names and
cannot be discovered by flattening every `Name` leaf into a name list. Prefix
applicability, list permissions, and semantic effects are not encoded as flags.

`Polymorphic_Name` contains '$' operator then name, and can appear in a parameter
`Name_List`. `Polymorphic_Type` contains '$', name, optional '/' operator, and
optional specialization syntax. The same pattern structure is retained in array
bounds and other pattern positions; the node does not prove a resolved type or
constant value. `Typeid_Specialization` contains a 'typeid' leaf, '/' operator,
and destination syntax at the parameter declaration boundary. Recovery can retain
invalid names and omit missing children with producer findings.

`Where_Clause` contains 'where' operator and an optional `Expression_List` of
constraints. The list is present for valid constraints and retains commas and
source order; recovery can omit missing expressions. It is signature syntax even
when stored under `Procedure_Type`: semantic procedure types cannot use that node
without separate validation. These layouts do not bind names, infer arguments,
evaluate conditions, validate defaults or constness, choose specializations,
instantiate/check bodies, or establish liveness. Nested body regions and findings
remain independent obligations.

`Procedure_Expression` has a `Procedure_Type` child followed by a brace-delimited
`Region` body or a '---' operator. A body region may be token-only or contain a
parsed `Block_Statement` child. A token-only body is a statement-grammar
obligation even when empty; generic storage validity cannot discharge it.
Region counts and findings remain with the producer result. These nodes do not validate conventions, choose ABI defaults,
evaluate defaults, infer return values, resolve foreign/file policy, prune bodies,
or prove control-flow validity. All signature/recovery layouts preserve written
order and may omit missing children.

`Procedure_Tag_List` contains ordered `Procedure_Tag` entries. A tag has '#'
operator and written `Name`; recovery can omit the name with producer findings.
No argument, rewritten alias, implicit policy, or result type is invented. The
signature node does not authorize suffix tags on a semantic procedure type.
Optional-result validity, check-policy scope, foreign marker permission, required
checking timing, effects/traps, and retention are separate semantic obligations.
Names and hashes retain exact source spans, token ranges, and raw origins.

`Procedure_Group` has the `proc` operator followed by its entry expressions in
written order. Entries keep their expression roles without resolved membership,
overload order, or call targets. Recovery can omit missing entries or retain
invalid ones with producer findings. These nodes do not resolve overloads, map
calls, or authorize removing entries.

`Asm_Template` has the `asm` operator, the parsed parameter and result lists,
the optional `->` operator, retained `where`/tag children when written, and a
brace-delimited token-only `Asm_Body_Region`. Parameters and results keep the
shared signature layouts; defaults and `where` constraints are retained with
producer findings rather than silently dropped. `Asm_Group` has the `asm`
operator followed by its entry expressions in written order with no separate
list wrapper. An `Asm_Body_Region` retains instruction text as tokens: its
contents are never parsed as Odin expressions, and storage validity proves no
mnemonic, operand, encoding, placement, or target property. Region counts and
findings remain with the producer result. These nodes do not validate
mnemonics, check operands, choose encodings, resolve placement or legality,
evaluate defaults, or authorize removing any region.

`Body_Region` is the selected statement-body wrapper, analogous to `Type_Region`
and `Value_Region`; it is not counted as an unresolved `Region` by itself.
`Block_Statement` includes braces and ordered statement children. Nested blocks
retain written boundaries; semantic context determines scope policy, including
selected 'when' declarations. `Empty_Statement` retains an explicit separator.
`Expression_List` contains expressions in written order and retains comma tokens.
`Expression_Statement` has an expression list; `Assignment_Statement` has left
list, assignment operator, then right list. Compound operators retain their token.
`Local_Declaration` has optional 'using' operator, `Name_List`, ':' operator,
optional type, optional ':'/'=' initializer operator, and optional value list.
Valid names are `Name` leaves; local variable declarations can retain other
name expressions for semantic checking. Recovery can retain missing children
and invalid constant/foreign names with producer findings. This layout is distinct from the file
outliner's `Value_Declaration` layout.

`Return_Statement` has keyword operator and optional value list. `Branch_Statement`
has break/continue/fallthrough operator and optional label name where allowed.
`Using_Statement` has keyword operator and expression list. `Defer_Statement` has
keyword operator and a statement/block child; its range can include the child's
separator. These nodes do not resolve scopes/labels, map multi-valued results,
enforce assignability or arity, check unreachable/unused code, schedule effects,
or authorize removing any statement. Published findings, counted nested body
regions, literal validity, and semantic obligations remain separate from storage
and node presence. Body results belong to distinct immutable artifacts; consumer
association with an original region does not make their IDs interchangeable.

`Attributed_Declaration` has `Attribute_List` then the attached `Local_Declaration`
for valid procedure body input, or `Foreign_Value_Declaration` in a foreign body.
The list contains written-order `Attribute_Group` children.
A group has '@' operator and either one shorthand `Name` or parenthesized
`Attribute_Argument_List`. That list has `Attribute_Entry` children, each with name,
optional '=' operator, and optional value expression. Empty groups have empty
argument lists; shorthand groups have no invented entry/list wrappers. Commas and
delimiters remain in token ranges. Recovery can retain invalid name tokens, omit
values/closers/declarations, or attach an invalid statement with producer findings.
Wrapper ranges can include the separator consumed by the attached declaration;
the declaration keeps its own span and raw origins. Metadata names and binding
names remain distinct roles. These nodes do not choose semantic attribute policy,
duplicate-checking order, values/types/constness, roots, retention, purity, ABI,
required checking timing, or liveness. Nested body obligations remain counted.

File outlines use the same attribute list/group/entry vocabulary, with unparsed
`Value_Region` entry values in place of expression children. Each requires an
independently owned expression artifact and validation result; the outline cannot
prove value grammar. In a complete file tree, the `Value_Region` instead contains
its parsed expression child. Its `Attributed_Declaration` has the attribute list followed
by a `Value_Declaration`, `Import_Declaration`, or whole foreign `Region`. Those
declarations retain their ordinary outline layouts and distinct binding roles.
Consumers must traverse wrappers instead of assuming declarations are file-root
children. The list excludes its trailing connecting separator; the wrapper ends
at the attached declaration, excluding that declaration's terminating separator.
An explicit separator produces a recovered `Empty_Statement` attachment, and
absent/invalid attachments carry producer findings. Opaque foreign grammar, file
policy, and attribute value/name checking remain independent obligations. All
queries still return copied values with artifact-local IDs and authentic origins.
A file group whose top-level value contains 'where' has a whole parenthesized
`Region` in place of `Attribute_Argument_List`, because constraint and attribute
commas need value grammar to distinguish them. That region carries a separate
attribute/value grammar obligation; it cannot be treated as one value expression
or as a validated entry list. Later groups and attachment roles remain explicit.
A parsed group artifact instead holds `Attribute_Group` over the same range
with an `Attribute_Argument_List` of entries whose values are parsed
expressions, not `Value_Region` obligations; the outline keeps the '@'
provenance while the artifact owns entry IDs.

`If_Statement` has keyword operator, optional initializer statement and semicolon
operator, `Condition`, then body, optional 'else' operator, and optional alternative
body or nested `If_Statement`. `When_Statement` has the same branch layout without
initializer/separator, and chains only to another `When_Statement`. `Condition`
has one expression child for valid input. At file scope a `Condition`
instead holds one `Value_Region`: an outline leaves it token-only for separate
expression validation, while a complete file tree contains its expression
child. Branch `Block_Statement` nodes hold file items rather than executable
statements; selection, checking, and retention remain separate
semantic obligations that syntax storage cannot decide. Recovery can retain multiple expressions
or a non-expression statement in the condition position, with producer findings.
Bodies are written `Block_Statement` nodes or `Do_Body` nodes. `Do_Body` has 'do'
operator and one statement child; its range may include that statement's separator.
No braces, defaults, or condition values are invented. Omitted alternatives stay
absent. Nodes preserve every written branch and its role; they do not resolve
initializer visibility, determine runtime or compile-time scope, evaluate/select
branches, schedule effects, or prune unreachable syntax.

`For_Statement` has 'for' operator, optional initializer statement and first ';'
operator, optional `Condition`, optional second ';' operator, optional post
statement, and body. Absent header slots have no invented expression. A condition
has the conditional grammar's expression layout; recovery may retain an invalid
statement in its position with findings. Written separators distinguish empty
three-part slots from a condition-only or headerless loop.

`Range_For_Statement` has 'for' operator, optional initializer and ';' operator,
`Iteration_Clause`, and body. `Iteration_Clause` has a binding `Expression_List`,
'in' operator, and one input expression, which may be a `Range_Expression`.
Bindings preserve unary address markers and original expressions for separate
semantic validation, without converting them to declarations or inventing names.
Recovery can omit missing bindings/input or other children with producer findings.
Both loop forms use `Block_Statement` or `Do_Body` bodies and retain all written
statements and nested regions. These layouts do not resolve scopes/targets,
validate binding types/counts/shadowing or post statements, schedule bound or
collection evaluation, infer loop execution, or remove any syntax.

`Switch_Statement` has 'switch' operator, optional initializer statement and ';'
operator, optional `Switch_Value`, and `Switch_Body`. `Switch_Value` has one
expression child for valid input. Headerless switches have no invented true value.
`Type_Switch_Statement` has keyword operator, `Type_Switch_Clause`, and body.
The clause has binding `Expression_List`, 'in' operator, and input expression;
recovery can omit missing children without inventing bindings. Binding expressions
remain available for separate validity/count and scope checks.

`Switch_Body` includes braces and ordered `Case_Clause` children. A case has 'case'
operator, optional value `Expression_List`, ':' operator, and optional `Case_Body`.
An absent value list with a written colon denotes default syntax. Empty cases omit
the body; a nonempty `Case_Body` contains ordered unbraced statements. Its range
can include statement separators. Case values retain range/composite/type syntax
and source origins without resolving types, evaluating values, or imposing an
effect schedule. Recovery can retain invalid case-value tails, non-expression
headers, statements directly under a switch body, or omitted children with
producer findings. No absent brace, colon, value, or statement is invented.
These layouts do not select cases, resolve binding/case scopes or branch targets,
check duplicates/type coverage, schedule fallthrough/defer effects, skip unmatched
case checking, or prove liveness. Storage validity and zero remaining regions are
separate obligations from source, literal, and semantic validity.

`Label_Declaration` has a `Name` leaf and ':' operator for valid input.
`Labeled_Statement` has that declaration followed by the attached block, 'if',
'for', range loop, value switch, or type switch. Its attachment is the whole
construct, including an 'if' alternative chain. The label wrapper has no implicit
scope, branch edge, or retention effect. Definitions and branch-name references
are independent source nodes; matching spelling does not establish a target.
Ranges retain the declaration and attached construct, including any terminator
consumed inside a 'do' child. Outer statement separators remain normalized tokens.
Recovery can retain a non-name expression/list, a 'using' prefix, an invalid
attachment, or omitted children with producer findings. These nodes do not bind
names, validate blank/duplicate labels, resolve scope/procedure boundaries or
forward references, determine break/continue applicability, schedule defers, or
authorize removing syntax. Nested grammar obligations and required semantic
checking remain independent of labels and apparent exits.

Reachability and dead-code elimination are default, first-class compiler capabilities. Syntax preserves declarations and source provenance; semantic liveness is represented explicitly downstream, never inferred by deleting syntax.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
