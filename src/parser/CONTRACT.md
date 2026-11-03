# parser contract

Input is an immutable lexical artifact plus its source snapshot; output syntax is owned by a separate parse artifact. Error recovery must remain distinguishable from valid input, preserve source locations, and produce deterministic diagnostics. A nonzero root cannot authorize semantic success. No semantic lookup or target policy.

## Input normalization

`Input_Token` carries kind, source span, raw token `origin` index, and `synthetic`
marker. `Input_Result` carries exact output counts and `has_errors`. `Input_Error`
distinguishes invalid source/stream, insufficient buffers, and output overflow.
`measure_input` counts without writing; `normalize_input` validates/counts before
writing to caller-owned token and diagnostic arrays. Insufficient capacity returns
required counts and leaves both arrays unchanged. Other API failures publish no
output. Success changes only returned prefixes. Neither operation allocates,
performs I/O, invokes callbacks, or uses the context allocator.

Inputs must be the complete raw stream produced by `lexer` for the same immutable
snapshot. Validation checks one terminal EOF, kinds in range, source identity,
contiguous nonempty lexeme spans, and byte bounds. It does not authenticate a
manually forged token's spelling or kind. Source and input/output arrays must not
alias and remain unchanged through both passes. Arrays remain caller-owned;
consumers retain the raw stream and snapshot while using origins or source views.
Input/output counts fit unsigned 32-bit indices and host ints. Mutation and source
destruction require exclusive ownership; cancellation is between calls.

Whitespace, BOM, and comments are omitted from grammar input while remaining in
the raw artifact. File tags remain explicit records for driver file-policy handling.
Newlines insert a semicolon only after a statement-ending kind. Comment interiors
never trigger insertion; comments and invalid tokens preserve pending state. EOF
can insert one final semicolon. Explicit semicolons prevent duplicate insertion.
Synthetic separators have empty spans at the LF byte (including CRLF) or EOF and
point to the raw newline/EOF token. Original tokens preserve spans and indices.

Backslashes suppress insertion across whitespace/newlines. Their next observable
token, including comments and tags, must start on a later source line. Chained
continuations are checked against the token they ultimately expose. Invalid
continuations produce structured `PAR001` findings while retaining grammar input
for recovery. Raw lexical errors also set `has_errors`; original messages remain
owned by the lexer caller instead of being duplicated. A source error is not an
API failure: `Input_Error.None` alone never authorizes success. The driver combines
and orders findings before rendering. Test-only memory/testing imports verify
allocation freedom, cross-component origins, and failure atomicity.

## Whole-file grammar

`parse_recursive_file` borrows the snapshot, authentic complete raw and
normalized token streams, nonaliasing output arrays, text buffer, decoder and
allocator for the call. It validates source and streams, allocates bounded
scratch through the supplied allocator, and releases it before returning.
The decoder receives the snapshot, the original raw text token and a temporary
byte buffer. It returns the decoded byte count and true when valid, including
counts larger than the buffer; false denotes an invalid literal. It must not
retain its arguments. The driver separately owns literal diagnostics.
`File_Result` counts nodes and findings and records source errors. Successful
nodes cover the file in depth-first order; diagnostics borrow message bytes
from the caller's text buffer, which must outlive their consumption. On an API
failure output buffers may have changed, but no output is published. Capacity,
allocation, stream, and source failures are distinct from source errors.
Input and output storage must remain immutable and alive during the call;
cancellation is between calls. No I/O or target policy occurs here.

`measure_file` and `parse_file` borrow an immutable snapshot, its complete
normalized token stream, and an `Expression_Workspace` with capacity for every
non-EOF token. They validate input as the regional grammar entries do, allocate
nothing, perform no I/O, and are deterministic; cancellation is between calls.
The caller owns the workspace and output arrays, which must not alias each other
or the inputs. Destruction or mutation requires exclusive ownership.

`File_Result` gives node and diagnostic counts, unresolved region count,
`has_errors`, and `complete`. A complete result contains a file root covering
all tokens, including EOF, with package, declaration, expression, type, and
procedure-body descendants in depth-first source order. The nodes can be copied
into `syntax.create_tree`; the caller owns the diagnostics and source separately.
Named declarations, ordinary and file-scope foreign imports, foreign blocks,
file tags, `when` branches, attributes on these declarations, and
expression/type grammar are handled directly. When a file item cannot be claimed, the result is incomplete
and publishes no nodes or findings. A retained tree with outstanding nested
regions is also incomplete. Neither completeness nor a nonzero root authorizes
semantic success; callers must separately check `has_errors`.

File attribute entries retain a `Value_Region` with its parsed expression child;
the surrounding attribute list and declaration use the same roles as outlines.
Chained groups and attributes in file-level `when` branches retain written
order. Invalid attachments and unclaimed nested grammar retain the existing
whole-file handoff.

File-scope foreign imports and foreign blocks retain a parsed declaration inside
their file-level `Region`. Import paths are expressions in written order; a
block's `Foreign_Body_Region` contains a `Foreign_Declaration_Block` parsed
in file context. The outer region preserves the file consumer's attachment and
token-range roles and does not represent an outstanding foreign grammar
obligation in a complete tree. Imports outside the root scope and unclaimed
nested grammar retain the existing handoff.

`parse_file` checks output capacities after parsing into workspace scratch.
Insufficient output buffers return the required counts and leave both output
arrays unchanged. Other API failures and unclaimed file items publish no output.
Output spans and token origins remain tied to the input snapshot. Reusing the
workspace does not mutate previously published output.

## Declaration outlines

`Input_Token` aliases `syntax.Token`, the storage vocabulary for normalized input.
`measure_outline` and `outline` borrow the authentic normalized token stream and
snapshot, plus caller-owned scratch `[]syntax.Token_Index` of at least token count.
Both validate through `syntax.validate_tokens` before using input. Scratch is
disposable and may change even when output capacity is insufficient; it must not
alias source, input, nodes, or messages. No allocation, I/O, callbacks, target policy,
or recursive nesting is involved. Calls are deterministic and cancellation is
between calls. Counts are limited to `(max(u32)-1)/4` tokens and `(max(int)-1)/4`
tokens to bound node/diagnostic arithmetic before writing.

The required `upstream_has_errors` argument carries the OR of lexer, normalization,
and other prior source-error results. It must not be cleared. `Outline_Result`
reports exact node/diagnostic counts and structural `has_errors`, including upstream
errors and invalid tokens. `Outline_Error` distinguishes invalid source/stream,
short workspace, short outputs, and size overflow. Source findings are successful
API calls with `has_errors = true`. A false flag means only that these structural
checks found no errors; it never authorizes full grammar or semantic success.

Measurement writes only scratch. `outline` first measures and checks capacities;
API failure leaves node/message arrays untouched. Short outputs return exact
required counts. Success writes only returned prefixes; inputs and arrays remain
caller-owned. Output nodes use depth-first IDs starting at one and can be copied
into `syntax.create_tree`, including recovered outlines. The caller owns the error
result and diagnostics independently of that tree. Original findings are not copied
or rendered by this stage.

Outlining checks the initial package clause/name/separator, optional import alias
and quoted path, prohibited `using import`, name-list declaration prefixes,
type/value separator presence, and matching delimiters. It retains file tags,
all named declarations, and other file-level regions. Expression/type/body regions
retain their tokens; their grammar requires separate validation. Attribute chains
attach to value/import declarations and token-only foreign regions through
`Attributed_Declaration`. Known directives cannot head a file item: assert and
panic statements keep their discharge path while every other known directive
name before a foreign form, selection, import, or declaration reports `PAR146`
at the directive name and retains a failing region; basic operand names and
unknown directives keep the opaque handoff. Conditional constructs outline
through their own entries. Import path values and package-wide consistency
are separate from structural import recognition.
Package-name token findings identify token categories directly; findings for
other unexpected tokens retain their source spans for the composing driver to
complete their spelling without allocating in the parser.
When a recognized token follows the initial package name without a separator,
the separator finding uses its reference token-kind wording at a zero-width
point immediately after the name.
No reference compilation is invoked. Recovered nodes do not imply valid syntax.

If the first token after leading file tags is not `package`, outlining reports
at that token and stops before publishing tags or other file items. A later
`package` token produces the pre-package-content diagnostic; otherwise the
missing-package diagnostic permits a package-level suggestion from other files.
String and comment text does not count as a `package` token. Prior lexical
errors remain independent findings.

Balanced top-level semicolons synchronize items. A synthetic separator followed by
an opening brace remains within a region, retaining next-line body structure,
as does one followed by a `where` constraint clause, keeping multi-line
procedure signatures whole. Items that are not packages, imports,
colon declarations, recognized statements, foreign forms, directives,
or closers fail with the shared `PAR117`; closers already reported
while scanning, foreign forms, and directive statements keep their
silent regions. Mismatched closing delimiters consume one opening delimiter; unmatched openings
are reported at EOF. Unterminated groups may retain the remaining file as one
region. No declarations or bytes are removed according to presumed reachability.
Raw trivia is still accessible through source/raw origins. Findings `PAR002` through
`PAR012` identify package/import/declaration/delimiter constraints; emission order
is deterministic and driver publication uses the diagnostic ordering contract.

File attributes share the body's ordered `Attribute_List`, `Attribute_Group`,
`Attribute_Argument_List`, and `Attribute_Entry` roles. Each group retains its '@'
operator and either one shorthand name or a parenthesized entry list. Entries
retain names and optional '=' operators, but their nonempty values are
`Value_Region` children, not parsed expressions. Each such region requires a
separate `parse_expression` call in ordinary value context (`allow_ranges = false`)
and its own findings, literal checks, nested body/opaque-region obligations, and
semantic policy. Outline success does not discharge these obligations. Bare,
empty, trailing-comma, and final-synthetic-newline groups preserve source order.
Arbitrary names and duplicates remain visible without attribute policy lookup.

Synthetic separators can connect groups and their declaration; explicit semicolons
attach an `Empty_Statement` with `PAR108` instead of consuming the next declaration.
The list excludes the final connecting separator; its wrapper covers through the
attached declaration, excluding that declaration's terminating separator. File
value/import declarations retain their ordinary outline layouts under the wrapper.
Foreign blocks/imports retain whole `Region` children, with independent grammar
obligations. Invalid attached constructs remain regions with `PAR108`; an absent
declaration is omitted. Consumers must traverse wrapper roles, not assume every
declaration is a direct file child or flatten metadata names into binding names.

`PAR105` through `PAR108` cover attribute introducers/names, group separators and
closers, and attachments. An omitted value after '=' uses `PAR013`. Delimiters
inside value regions use `PAR011`/`PAR012`. Commas, closers, and top-level separators
bound value regions; nested delimiters use the caller's same iterative scratch.
A synthetic separator before a braced body remains in its value region. Recovery
may retain an unterminated value through EOF; it never invents a declaration.
The existing token-count bound, allocation freedom, two-pass sizing, atomic
publication, upstream-error propagation, and call-only ownership remain unchanged.
File structural attachment and body grammar remain separate entry contexts.

A top-level 'where' in an attribute value makes comma ownership depend on value
grammar. Such a parenthesized group retains one whole `Region` after the group's
'@' operator instead of an argument list; delimiters are checked, but entry/value
and constraint grammar remain explicit obligations. Recognition happens before
node/message publication, preserving exact sizing and atomic capacities. Other
groups and the attached declaration retain their ordinary roles. Consumers must
not count only `Value_Region` nodes when collecting file grammar obligations;
the attribute-group entry below discharges whole-group regions.

## Attribute groups with constraints

`measure_attribute_group` and `parse_attribute_group` consume the exact
parenthesized range of a whole-group outline `Region` through the shared grammar
workspace and publication contract, including its four-allocation lifecycle,
capacity bounds, call-only borrows, and failure-atomic sizing. Output node one
is the full file wrapper; node two is `Attribute_Group` for the exact selection,
with its `Attribute_Argument_List` at node three when published. The list holds
`Attribute_Entry` children with written `Name`, optional '=' operator, and
parsed value expression in source order; `Attribute_Group_Result.group` carries
the list ID, or zero for a handoff. A successful call or nonzero list cannot
authorize compilation: literal findings, nested regions, policy, and semantic
checks remain independent obligations.

Entries are ordinary value expressions without range permission and without
inheriting outer newline permission. A comma separates entries only after a
complete value, so constraint commas inside 'where' clauses and nested
delimiters remain inside their values without guessed boundaries. Bare names
are valid entries; empty groups publish an empty list. Missing names, separator
violations, and missing closers reuse the outline `PAR106`/`PAR107` vocabulary,
and missing values reuse `PAR013`; recovery consumes one token per finding and
never invents entries. Opaque values retain whole-selection handoff, discard
provisional findings, preserve upstream errors, and remain counted. Nested
procedure bodies remain counted independent regions.

No public allocator, import allowance, attribute policy, constant evaluation,
or target default is added. Semantic analysis owns entry applicability, value
validity, duplicate processing order, generic declaration/instantiation timing,
and effects before lowering or default reachability/DCE. Spelling alone grants
no retention or removal permission.

## File-level `when` selections

File outlining structures `when` selections through `outline_file_when` and
its helpers instead of retaining them as opaque regions. `When_Statement`
nodes hold the `when` operator, a `Condition` wrapper, the branch body, and
any `else` operator with its alternative in written order; `else when` chains
nest as alternatives. Conditions stay `Value_Region` children for the ordinary
expression entry without range permission. Braced branches hold recursively
outlined file items; `do` branches hold one file item. Every branch stays
available for required checking; structure alone selects, evaluates, retains,
or removes nothing.

Branch bodies share one file-item rule with top-level items: value/import
declarations keep their outline layouts, attributes attach through the existing
wrapper, foreign forms stay whole regions, and nested selections recurse with
an explicit depth bound of 512 levels before handing off as regions. Imports
in branches carry `PAR137` at the import path; file-placement violations carry
the shared `PAR117` code with the reference's per-kind nouns at zero-width
points (`return` at the operand position, assignments at the operator);
missing conditions and bodies carry `PAR138`/`PAR139`;
misplaced `do` bodies carry the shared `PAR059` line rule. Composite-literal
conditions validate by trying each condition-level brace as the branch body in
order and accepting only bodies followed by `else` or the selection end.
Newlines may precede branch braces and `else`; a `do` body must share its
`when` or `else` line. Unstructured selections fall back to whole-selection
regions. Measurement and publication count identically, use caller-owned
buffers and scratch only, and never retain source borrows. No allocator,
recursion beyond the depth bound, target policy, or semantic decision is added.

## Foreign declarations

`measure_foreign` and `parse_foreign` borrow an authentic complete normalized
stream and snapshot, selecting exactly one declaration beginning with 'foreign'.
The half-open range excludes EOF and the declaration's terminating separator;
indices and origins remain full-stream indices. Empty selections produce a source
finding. These APIs share `Expression_Workspace` and `Expression_Error`, including
the same explicit four-allocation lifecycle, capacity of at least selected token
count, u32/host limits, exclusive scratch access, immutable call-only borrows,
no-alias rule, cancellation between calls, deterministic allocation-free parsing,
and failure-atomic exact output sizing. They perform no I/O or callbacks and retain
no source/token borrows after return. The required upstream-error flag is never
cleared. Warning capacity and ordering follow the general grammar contract.
All public entry wrappers select one exclusive private grammar context on each
call; workspace reuse cannot combine prior entry modes or supply hidden policy.

`Foreign_Result` reports node/diagnostic counts, remaining grammar `region_count`,
artifact-local `declaration` ID, and `has_errors`. Source findings return
`Expression_Error.None` with errors set. API failures remain separate and publish
no nodes/messages; short outputs report exact required counts. A successful call
or nonzero declaration cannot authorize compilation: all grammar regions, literal
findings, file/context policy, and semantic checks remain independent obligations.

Output node one is the full file wrapper; node two is `Declaration_Region` for
the exact selection, with the declaration at node three when published. An
`Invalid` tail retains unexpected remaining tokens. `Foreign_Import_Declaration`
has 'foreign' and 'import' operators, optional written library `Name`, then
`Foreign_Path_List`. A single path must be one quoted/raw/multiline string token.
A braced list contains ordinary value expressions with ranges disabled, retaining
order and all nested grammar obligations. List range includes braces for multiple
paths and exactly the literal for a single path. No library name or evaluated path
is invented. An empty braced list is a finding. Explicit blank import names are
rejected; omitted names retain absence for separate resolution policy.

Braced paths require commas; trailing commas and a final synthetic separator
before '}' are accepted. An explicit semicolon is a finding. A synthetic separator
between a written import name and its path cannot join a following braced list.
Path expressions establish ordinary independent value/newline context. Unknown
or opaque operand grammar hands off the whole selection as one `Region`, with
zero declaration ID and one remaining region, discarding provisional findings
while preserving upstream errors. This is a grammar obligation, never acceptance.

`Foreign_Block_Declaration` has 'foreign', an optional written library `Name`, and
token-only `Foreign_Body_Region` including braces. A synthetic separator immediately
before the opening brace is allowed. Brace extent is scanned iteratively; missing
braces produce findings. Every published body, including an empty one, counts as
one remaining declaration-grammar obligation. Its declarations, 'when' selection,
attributes, nested procedure signatures, and context restrictions require a
foreign-body consumer. Ordinary `parse_body` success cannot discharge that role.
Missing children are omitted during recovery; no implicit blank name is created.

`PAR109`/`PAR110` identify entry/header constraints, `PAR111` blank import names,
`PAR112` single/nonempty paths, `PAR113` path-list separators/closers, `PAR114`
block braces, and `PAR115` trailing tokens. Inner expression findings retain their
codes. Literal decoding, path constant/string validity, empty/invalid path policy,
library resolution, permitted placement, ABI/conventions, foreign definitions,
initializers, linking, and roots/dependencies remain separate obligations. No host
library, platform, calling convention, liveness root, or target default is inferred.

## Foreign declaration bodies

`measure_foreign_body` and `parse_foreign_body` consume the exact braced range of
a `Foreign_Body_Region`, borrowing the authentic full normalized stream and source.
They require explicit `Foreign_Body_Scope.File` or `.Procedure`, describing the
enclosing placement, never a target or inferred host policy. Other enum values
return `Expression_Error.Invalid_Context` before inspecting input or touching
scratch/outputs. Valid calls share the grammar workspace's exclusive access,
four explicit allocations, token/count bounds, call-only immutable borrows,
no-alias rule, cancellation between calls, deterministic allocation-free parsing,
two-pass sizing, and failure-atomic publication. The selection excludes EOF and
any following separator. Missing braces are source findings, not API failures.

`Foreign_Body_Result` reports exact node/diagnostic counts, remaining `region_count`,
artifact-local `body`, supplied `scope`, and `has_errors`. Successful measurement,
publication, and short-output results retain scope; an invalid-context result has
no meaningful source counts or scope. Upstream errors are never cleared. Output
has the full file wrapper, exact selected `Foreign_Body_Region`, and its parsed
`Foreign_Declaration_Block` at node three when present. Missing braces recover;
unexpected trailing tokens form an `Invalid` tail with a finding. Consumers keep
the result, placement, header/library association, and findings independently of
immutable tree storage. No header IDs are reused in the body artifact.

Direct items accept `Foreign_Value_Declaration`, `When_Statement`, attribute-wrapped
declarations, and empty statements. Invalid direct statements remain in recovery
with `PAR116`, except procedure placement leaves probed bare statements and
calls (`if`/`for`/`switch`/`return`/expressions) to the checker while
directives, attributes, and anything else keep their findings there.
`Foreign_Value_Declaration` shares the local declaration's ordered
prefix/name-list/colon/type/initializer/value-list roles but retains foreign scope.
Types, constant values, initializers, procedure bodies or missing '---', required
attribute policies, and symbol/library resolution require separate semantic checks;
grammar does not apply those checks eagerly to inactive branches.

'when' retains every condition, braced/'do' body, alternative and nested chain.
Its branch bodies use ordinary statement layouts with foreign declaration roles,
not the direct-item restriction. This preserves the reference distinction between
direct items and conditional contents. File placement reports `PAR117` with the
reference's per-kind nouns (`an if`, `a for`/`switch`/`return`/`defer`/`block`
statement, `a simple` statement for assignments) at zero-width points:
statement heads for 'if', 'for', 'switch', 'defer', and ordinary bare blocks
even in inactive branches; the token after the keyword for `return`; the
assignment operator for simple statements. A placement finding suppresses
findings for statements nested inside it, so only the outermost violation
reports. Those constructs inside procedure-level branches do not receive file
findings. `do` keeps the shared wording, and break/continue/fallthrough and
calls retain separate checking obligations; they are not generically rejected
by file placement. Branch selection
and semantic handling of non-declaration items require explicit foreign context.
Required syntax checking cannot be inferred from selected branches or liveness.

Private statement frames carry exclusive direct/conditional placement contexts.
Attribute attachment and conditional children receive explicit contexts; shared
loop, switch, defer, and label children preserve those contexts too. Shared
block construction bypasses ordinary bare-block placement checks only for actual
body containers. Nested procedure bodies remain counted regions and consume their
own ordinary body entry, which resets procedure context. No global file/foreign
mode or hidden library/checking policy crosses grammar calls.

`PAR118` covers outer foreign-body braces and `PAR119` trailing body tokens.
Conditional/list/attribute/value findings retain their existing codes. Procedure
bodies parse `foreign` items as statements: imports report the placement
finding (`PAR144`, blank names `PAR145`) and consume through their item,
while blocks match braces into a token-only body region with its own
counted obligation and continue parsing. Attributed blocks, malformed
headers, nested foreign declarations, other directive statements and
opaque operands retain whole-body handoff, a zero body ID, and one
counted region, discarding provisional findings while preserving
upstream errors and supplied placement. Nested procedure regions
remain counted in parsed bodies. Neither a clean body nor zero remaining regions
discharges literal validation, selected-declaration checking, effects/ABI, scope,
symbol/library dependencies, roots, or default reachability/DCE obligations.

## Operator expressions

`Expression_Workspace` is an opaque, exclusively mutable scratch owner.
`create_expression_workspace(token_capacity, allocator)` requires positive capacity,
checks u32/host-size arithmetic before allocation, and allocates four buffers through
the explicit allocator. Failure returns nil and releases partial state, including
silent allocation failures. `destroy_expression_workspace` frees through the stored
allocator and zeros the handle; nil pointers/handles are safe. Handles must not be
forged, copied for independent ownership, or used after destruction. `core:mem`
is allowlisted solely for this explicit scratch lifecycle. No context allocator is
used by parsing, measurement, or destruction.
`expression_workspace_capacity` borrows a live workspace exclusively for the
call and returns its token capacity and true; nil returns zero and false. It
allocates and retains nothing, has no cancellation points, and does not alter
the workspace. Forged or destroyed handles are invalid input.

`measure_expression` and `parse_expression` borrow the authentic complete normalized
stream and snapshot, selecting exactly one expression with a half-open
`syntax.Token_Range`. The selected range excludes EOF; an empty range is allowed
and produces an operand finding. Indices and raw origins remain full-stream indices,
not indices relative to the selection. Select individual expressions before calling
this API on declaration value lists. Scratch capacity must cover at least the range
length (and at least one token for construction). The two required booleans carry
upstream source errors and whether the enclosing grammar permits range operators.
Do not clear prior error state. This is explicit grammar context, never target policy.

`parse_value_list` accepts the same snapshot, complete token stream, range,
workspace, upstream error state, and caller-owned output buffers for a
file-declaration initializer list. It parses comma-separated expressions
with range operators disabled, retaining an `Expression_List` at node three
and expression children in written order. Commas consumed by nested grammar,
including procedure constraints, stay within their expressions. It shares
the same allocation-free calls, exact sizing, ownership, cancellation,
failure-atomic publication, recovery, and grammar-obligation rules.

`Expression_Result` carries exact node/message counts, the count of regions requiring
another grammar consumer, the expression ID (zero when no expression is published),
and source-error state. `Expression_Error` separates invalid source/stream/range,
capacity/allocator/handle errors, allocation failure, insufficient workspace/output,
and size overflow. Source findings are `Expression_Error.None` with `has_errors`.
Neither a false error flag nor a nonzero expression ID alone authorizes success:
consumers also require zero remaining grammar regions and separate literal/semantic
validation. An API failure never becomes a source diagnostic.
`diagnostic_count` includes warnings as well as errors. Warnings require output
capacity and publication even when `has_errors` is false; prior errors remain set.
Warning promotion and presentation are explicit driver policy, never grammar mode.
For an unexpected opening body delimiter or unary operator where a type is
required, `PAR025` has the message `Syntax Error: Expected a type` and the
primary span covers the unexpected token. A body delimiter remains available
to the enclosing production; other such invalid tokens are consumed. The
enclosing signature's closing-delimiter recovery consumes its unexpected token
except when retaining a case boundary for the enclosing statement.
An absent value operand encountered at a closing delimiter or separator
resynchronizes at a statement boundary, retaining a case boundary for an
enclosing switch. A parenthesized expression reports a recognized statement
boundary when its closing parenthesis is absent, consumes the unexpected token
when it belongs to the selected range, and publishes point locations for the
recognized boundary diagnostics. A separator consumed by closing-parenthesis
recovery remains the enclosing statement's separator rather than causing a
second missing-separator diagnostic.

Measurement mutates only scratch, retaining no borrowed token/source pointers after
the call. Publication measures and checks all capacities before writing; short
outputs return exact counts and leave both arrays unchanged. Successful publication
changes only returned prefixes. Output never aliases scratch; reuse or destruction
cannot change published nodes/messages. Inputs, outputs, and scratch must not alias
and remain immutable for calls. Cancellation is between calls. Calls on a workspace
require exclusive access; distinct workspaces are independent. No allocation, I/O,
callbacks, globals, target selection, or host recursive nesting occurs in parsing.

Output uses the storage preorder contract: node one is a file wrapper covering the
whole source/stream, node two is the selected value region, and its first expression
child is node three when present. The file wrapper preserves other tokens without
asserting their grammar validity. Nodes can be copied into `syntax.create_tree` and
queried independently of scratch. Recovered trees omit missing operands rather than
inventing source bytes; an `Invalid` tail retains unexpected remaining tokens.
If an entry reports an error without producing an expression, its remaining
tokens are retained in an invalid tail without a second generic trailing-token
finding. Other trailing tokens retain their ordinary diagnostics.

Operator grammar covers identifier/context/typeid and literal leaves, implicit
selectors, grouping, unary `+ - ~ & ! ** * auto_cast`, binary arithmetic/bitwise,
comparison/membership/logical operators, `or_else`, contextual `..<`/`..=`, and
`? :`, `if else`, and `when else` conditional forms. Binary operators associate
left; conditional alternatives associate right. Precedence follows seven levels,
with unary above binary. Synthetic separators may be ignored within parentheses
and immediately after unary `!`; explicit semicolons remain significant.

Other directive forms and opaque
operand grammar are retained as a single `Region` for the entire
selection. Such a handoff publishes no expression ID, sets `region_count = 1`, and
discards provisional operator findings while preserving upstream errors. This is
a grammar obligation, never acceptance or a source rejection. A region consumer
must validate it before semantic use. Control statements (`defer`, `return`,
`break`, `continue`, `fallthrough`, `if`, `when`, `for`, `switch`) can never
start a value operand — Odin has no if/for/switch/when expressions — so they
report `PAR013` and skip one token instead of handing off silently, which used
to fail the pipeline with no finding at all. Type context keeps the opaque
handoff so declarations, headers, and opaque directives stay distinct. Findings `PAR013` through `PAR017` identify
missing operands, trailing tokens, group/conditional separators, and invalid
increment/decrement expressions, in deterministic emission order. `PAR013` from
expression parsing and missing file-attribute values points at the unexpected
token with a zero-width span and reports `Syntax Error: Expected an operand`.

Literal leaves retain kind, exact source spans, and raw origins; they do not decode,
round, resolve, evaluate, or prune values. The driver composes the separate literal
seam with caller-owned buffers. Conditional and fallback nodes retain all operands
and branches in written order.

## Postfix expressions

The expression seam also records calls, dot/arrow selectors, dereferences,
index/slice/matrix subscripts, inferred type assertions `.?`, and postfix
`or_return`/`or_break`/`or_continue` with optional branch labels. These use the same
workspace, atomic publication, provenance, and explicit error/region obligations.
No public allocator, import dependency, or owner is added. Postfix grammar has
precedence above unary/binary operators. Implicit selectors require parentheses
before a postfix operation, matching their separate operand production. A dot
selector without a name or assertion reports `PAR018` at the unexpected token's
start and consumes that token when it belongs to the selected range.

Call argument lists retain positional expressions, named argument name/value
syntax, and prefix `..` spread wrappers in written order. Commas separate arguments;
one trailing comma is allowed. A final synthetic separator before ')' is allowed,
but a synthetic separator between arguments requires a comma, even when the call
appears within outer parentheses. Calls reset newline policy for argument grammar;
the missing-comma diagnostic points immediately after the preceding argument,
before intervening whitespace or comments, and uses the reference wording.
parenthesized argument subexpressions establish their own newline policy.
Explicit semicolons remain significant. Repeated empty arguments, missing closing
delimiters, arguments after a spread, and a spread before a named field name are
source findings. Name validity, callee resolution, argument/parameter mapping,
type rules, and variadic arity/conversion belong to semantic checking.

Subscripts allow an index, optional lower/upper slice bounds separated by ':', or
both matrix coordinates separated by a comma. Each subscript uses local newline
and range context: synthetic separators may be ignored, but range operators cannot
replace ':'. The enclosing range context is restored automatically through frame
ownership. Omitted slice bounds remain absent children, distinguishable by their
positions relative to the separator. Missing index/matrix coordinates are errors.
Storage remains valid through recovery without invented tokens or source bytes.

Applying a selector, call, subscript, dereference, or inferred assertion directly
to an `or_return`/`or_break`/`or_continue` result requires parentheses. Control nodes
and all operands remain explicit; the parser neither decides exits nor evaluates
argument/base/index order. It records the structure required by semantic effects
and control-flow analysis. Findings `PAR018` through `PAR024` identify selectors,
call separators/closers, subscript closers/forms, spread ordering, and control
parentheses. Postfix increment/decrement uses the existing `PAR017` finding.

## Types, casts, and typed assertions

`Type_Result`, `measure_type`, and `parse_type` provide a type-context entry point
over the same complete normalized stream, selected half-open range, and explicit
`Expression_Workspace`. They reuse `Expression_Error` for identical resource and
input failures. `Type_Result` carries exact node/message counts, `region_count`,
`type_node`, and `has_errors`; the required prior-error boolean is never cleared.
The sizing, lifetime, allocation-free calls, cancellation, exclusive workspace
access, and failure-atomic publication rules of expression parsing apply unchanged.
Short outputs return exact counts; API failures leave both output arrays unchanged.
Successful publication changes only returned prefixes. The same workspace can be
reused across entry points without retaining borrowed source/token pointers.

Node one remains the full-file wrapper; node two is the selected `Type_Region`.
`type_node` is the first parsed child (ID three), or zero for an empty/recovered
selection with no type node or a grammar handoff. Remaining productions retain the
whole range as a counted region, preserving upstream errors. Success requires zero
regions, no source errors, and separate literal/name/type validation. A type node
or storage owner alone never authorizes semantic use.

Grammar includes named/qualified and type-producing call syntax, parentheses,
pointer `^T`, multi-pointer `[^]T`, slice `[]T`, array `[count]T`/`[?]T`, dynamic
array `[dynamic]T`, capacity `[dynamic; count]T`, map `map[key]value`, and distinct
forms. Bounds remain expressions; inferred lengths, capacity constness, map key
validity, names, actual type identity, and layout belong to semantics. Literal or
parenthesized expression nodes in a type position do not prove they denote types.
Type context stops before unparenthesized binary operators. Implicit selectors
cannot start a type production. No built-in type name is recognized by spelling.

Type/context grammar is frame-local. Element types inherit their enclosing newline
policy. Array bounds in value operands allow synthetic newlines, while bounds in
annotations require grouping to do so. Cast/assertion destinations establish their
own type context and closing-parenthesis policy; a nested grouped expression can
establish its own newline policy. An explicit semicolon precedes dynamic capacity;
a comma or synthetic separator produces a source finding. In type context an
absent dynamic capacity or map key may remain absent syntax for semantic checking;
this does not establish a valid map type or fix a capacity/layout policy.

`cast(type) value` and `transmute(type) value` retain operator, parenthesized
destination, and operand. They bind as unary expressions and never convert values.
Typed assertions retain operand, dot, and a parenthesized type argument. Existing
optional-result control-parenthesis checks also apply to typed assertions. All
constructor parameters and operands remain in written order, including recovered
structure. Missing children are omitted instead of creating invalid spans.
Findings `PAR025` through `PAR029` distinguish missing types, trailing type tokens,
brackets, explicit capacity separators, and destination parentheses.

## Unroll iteration statements

Statement entry retains '#unroll' with optional parenthesized arguments, 'for',
zero to two plain binding names, 'in', an iteration input, and a braced/'do' body.
`Unroll_For_Statement` has hash `Operator`, directive `Name`, optional
`Argument_List`, 'for' operator, optional `Name_List`, 'in' operator, input, and
body in source order. Zero bindings are written syntax; no discard name is invented.
It is distinct from ordinary iteration, not a parsed request to expand code.

Explicit parentheses require at least one argument. Commas separate arguments;
one trailing comma and a final synthetic newline before ')' are permitted. Ordinary
value expressions and `Named_Argument` roles retain order. Named keys require plain
identifiers; their applicability, count, constness, and values remain semantic.
Arguments do not inherit iteration range permission. `PAR128` covers list/closer/
empty/separator constraints; `PAR129` identifies invalid named keys. `PAR130`
identifies a missing 'for', `PAR131` invalid/count/trailing bindings, and `PAR132`
missing 'in' or input. Recovery can omit children with findings and retains all
written names even when their count is invalid.

Iteration input has local range/header/membership context: ranges are permitted,
top-level 'in' stops the input, and grouping/calls/subscripts establish their own
value rules. Composite inputs require grouping before body braces. Shared body
construction preserves braced/'do' roles and existing findings. A 'do' body is
anchored to the actual 'for' token's line, independently of multiline arguments.
Foreign file placement checks the unroll body, including 'do'. Loop/conditional
'do' validation follows explicit wrapper targets so checking directives cannot
hide blocks or empty statements from body constraints. Block findings use the
unwrapped block's complete single-line span, or a point at its opening brace
for multiline blocks; empty-statement findings use the unwrapped statement span.
Line findings are emitted after parsing the target, name the enclosing conditional,
else, or loop, and point at the target's first token (the assignment operator for
an assignment). Direct foreign-item,
attribute, checking-policy, and defer constraints remain separate. Checking policies
can attach to unroll loops, while '#reverse' cannot. Label/value/type/header forms
that do not enter this production retain their existing opaque obligations.

Existing four-allocation iterative scratch, capacity bounds, call-only borrows,
exact measurement, failure-atomic node/message publication, deterministic recovery,
allocation-free calls, and cancellation rules apply. No API, owner, import allowance,
host default, compile-time evaluation, loop expansion, or hidden context is added.
Unknown children hand off the whole selection, discard provisional findings, and
preserve prior errors. Nested procedure bodies remain counted independent regions.
Semantic checking owns unroll amount/argument policy, constant intervals, collection
capabilities, specialization, branch restrictions, and evaluation/expansion timing.
Default reachability/DCE preserves required input/body checking, including empty
iterations, input evaluation, per-iteration defer effects, traps, and explicit roots.

## Partial literals and control directives

Statement entry recognizes '#partial' before a value/type switch and '#reverse'
before a 'for in' iteration loop. `Control_Directive_Statement` retains hash
`Operator`, directive `Name`, and the attached statement in written order. The
child consumes its own terminator and retains the enclosing placement context.
Missing/empty/newline or mismatched attachments produce `PAR125`. Repeating one
control directive on the same valid attachment produces `PAR126`; traversal
follows control/checking, label, and attribute roles without entering a nested
statement body. Both use a zero-width span at the directive's hash, except that
`#partial` applied to an empty statement or followed by a newline points at the
directive name. Messages identify the directive and its attachment constraint.
Opposite checking flags keep their own findings and scope.

Labels recognize the exact token forms 'name: #partial switch' and
'name: #reverse for', retaining a label wrapper around the directive and target.
The reverse order, with a directive before the labeled construct, retains its
written order too. Plain-name, count, 'using', placement, and terminator constraints
remain unchanged. Other hash forms after ':' retain their existing grammar roles
and opaque obligations; labels are not introduced in simple-statement headers.
Control wrappers participate in explicit target traversal for checking policies,
attribute attachment, foreign items, and defer constraints; they create no exemption.

In value/type operand context '#partial' consumes a full expression at precedence
one and retains `Partial_Expression` with hash/name/value roles. Constructor shape
checking follows parentheses and nested partial/checking-expression wrappers,
preserving inner findings. The terminal operand must be a composite literal;
otherwise `PAR127` applies. An ungrouped following operator, call, selector, or
index belongs to the operand and can make that shape invalid. Grouping a completed
partial literal permits ordinary outer expression grammar. Repeated literal
decorations remain ordered syntax without a repeated-statement finding.
Local newline/range/header/membership/suffix rules and nested body counts remain
explicit. '#reverse' does not enter this value grammar.

Existing workspace limits, four explicit allocations, call-only borrows, exact
measurement, atomic buffers, allocation-free iterative calls, cancellation, and
deterministic recovery apply. No public API, allocator, import allowance, global
policy, value evaluation, host default, or semantic control-flow edge is added.
Unknown/opaque children hand off the whole selection, discard provisional findings,
and preserve prior errors. Syntax does not validate enum/type-switch coverage,
collection capabilities, literal counts/domains, initialization, scope, or return
completion. Reverse numeric ranges/maps/enums and partial positional counts or
all-or-none fields require semantic policy; literal spelling grants no exemption.
Default reachability/DCE must preserve required generic/selection checking,
unmatched switch continuation, iteration/input effects, defer order, and traps.

## Checking directives and attachment scope

'#bounds_check', '#no_bounds_check', '#type_assert', and '#no_type_assert' retain
hash `Operator`, policy `Name`, and attachment through `Checking_Statement` or
`Checking_Expression`. Statement entry consumes exactly one following statement
with the enclosing placement context; its terminator belongs to that child.
No newline or empty statement can serve as a valid attachment. Expression/type
operand entry consumes a full value expression at precedence one, retaining local
newline/range/header/membership/suffix boundaries and then reporting applicability.
The four policies require statement attachments, so calls, indices, literals,
parenthesized values, and other value operands do not become valid policy targets.

Permitted statement targets are blocks, 'if', 'when', ordinary and unroll 'for' forms, both
'switch' forms, return, defer, assignment, and mutable declarations. Written
initializer colons distinguish constants without resolving values or types.
Labels and attribute attachments remain explicit wrappers; producer checks follow
their documented target roles when applying checking policies, validating attribute
declarations, checking foreign direct items, and rejecting invalid defer targets.
A checking wrapper cannot bypass those constraints or enclosing file placement.
Parentheses and nested statement bodies are distinct policy boundaries; a block's
contents do not accumulate policy flags on the block itself.

`PAR122` identifies invalid, missing, constant, empty, or newline attachments.
`PAR123` identifies a repeated policy on the same attachment; `PAR124` identifies
opposite policies from one family on that attachment. Different families can
coexist. Nested wrappers retain every written entry and its ordering even when a
finding applies. Repetition and conflict findings name the relevant policy or
policy pair and use a zero-width span at the outer directive name. The private spelling classifier is shared with procedure suffix
tags, while suffix lists retain their distinct scope, findings, and body artifact.
Other hash productions and opaque children retain whole-selection handoff,
discard provisional findings, preserve upstream errors, and remain counted.

All iterative workspace bounds, four explicit allocations, call-only borrows,
allocation-free parsing, exact measurement, atomic node/message publication,
determinism, and cancellation rules apply. No new API, allocator, dependency,
global checking mode, host default, or resolved policy is introduced. Nested
procedure bodies remain separate grammar regions and never inherit scratch state.
Semantic analysis determines effective policy, permitted check suppression,
instantiation/selection timing, evaluation order, and effects/traps before lowering
or default reachability/DCE. A disabled bounds check does not waive literal errors,
compile-time assertions, applicability findings, or unrelated semantic checks.

## Call-policy directives

`#force_inline`, `#force_no_inline`, and `#must_tail` retain hash `Operator`,
policy `Name`, and attachment through `Call_Policy_Statement` or
`Call_Policy_Expression`. Statement entry consumes exactly one following statement
with the enclosing placement context; its terminator belongs to that child.
Expression/type operand entry consumes a full value expression at precedence one
on the same source line, without inheriting the enclosing newline permission.
No newline or empty statement can serve as a valid attachment.

The attachment must be a procedure call or procedure literal. Parenthesized,
checking, and partial wrappers are transparent when locating that operand, as is
the left spine of binary, fallback, range, optional-result, dereference,
selector, subscript, and assertion expressions; trailing operators after the call
remain part of the operand. Stacked call-policy wrappers retain every written
entry and its order. Only the opposite inlining pair conflicts; repeated or mixed
policies are otherwise ordered syntax without an eager duplication finding.

`PAR133` identifies missing, empty, newline, non-call, or non-literal attachments.
`PAR134` identifies opposite inlining policies on the same call. Other hash
productions and opaque children retain whole-selection handoff, discard provisional
findings, preserve upstream errors, and remain counted.

The existing four-allocation iterative scratch, capacity bounds, call-only borrows,
exact measurement, failure-atomic node/message publication, deterministic recovery,
allocation-free calls, and cancellation rules apply. No public API, allocator,
import allowance, global policy, calling-convention validation, tail-position
analysis, or inlining decision is added. Nested procedure bodies remain counted
independent regions. Semantic checking owns convention validity, tail-call
applicability, call resolution, and evaluation timing; spelling alone grants no
optimization, retention, or removal permission before lowering or default
reachability/DCE.

## Basic directive operands and calls

Expression and type entries retain '#file', '#directory', '#line', '#procedure',
'#location', '#caller_location', '#caller_expression', '#branch_location',
'#assert', '#panic', '#defined', '#config', '#exists', '#load', '#load_hash',
'#load_directory', and '#hash' as `Basic_Directive`. Each has hash `Operator` then
`Name`, with authentic raw origins. A directive is an operand, not an identifier
binding or a resolved constant. Ordinary calls, arguments, selectors, indices,
operators, and local newline rules apply. It cannot directly supply a composite
literal's type. Bare forms and semantically invalid arguments remain syntax;
call requirements, arity, constness, identifier roles, scope, and types require
separate semantic validation. Unrecognized or ambiguous hash grammar retains
whole-selection handoff and prior source errors. `directive_known_name`
composes every directive family's own matcher (basic, checking, control,
call-policy, unroll, type) with no duplicated vocabulary; it classifies
names for inventory only and never authorizes parsing or findings on its
own.

At ordinary statement entry only '#assert' and '#panic' enter this basic family.
They require an immediate parenthesized call, with existing argument grammar,
then complete the expression statement at that call's closing parenthesis.
A subsequent operator or postfix requires the ordinary statement separator;
parenthesized value expressions retain ordinary expression grammar. `PAR121`
identifies a missing call opener without inventing tokens. Recovery can retain
the directive alone with findings. Header/simple statements still use their own
expression context; other hash statement productions remain counted obligations.
Foreign direct-item restrictions, conditional provenance, and enclosing placement
remain explicit; the expression-statement node creates no special exemption.

The same iterative workspace, four explicit allocations, sizing bounds, call-only
source borrows, exact measurement, failure-atomic buffers, cancellation, and
allocation-free calls apply. No external reads, environment queries, metadata
substitution, assertion evaluation, stateful checking policy, target defaults,
or new public API enter grammar. Driver composition preserves independent literal
and nested body obligations. Required assertion/input checks depend on ordinary,
generic, selected 'when', and foreign provenance; runtime-false branches alone
cannot suppress them. Directive spelling does not prove effects, purity, roots,
retention, traps, or permission for default reachability/DCE removal.

## Type directives

Expression and type entries recognize '#type', '#simd', '#soa', '#row_major',
'#column_major', and '#sparse' in type-operand positions. They share the existing
workspace, ownership, count bounds, cancellation, allocation-free calls, exact
measurement, atomic publication, and prior-error rules. No public API, allocation
point, dependency, global mode, target selection, or resolved type value is added.
Each directive retains '#' operator, name, and written type operand. '#type'
produces `Helper_Type`; the others produce `Type_Directive`. Nested directives
retain written order and provenance rather than mutating a constructor's flags.

Operands use annotation type context with ranges disabled. If the enclosing value
group permits newlines, a synthetic separator after the directive's name can be
skipped before entering that context. Constructor elements and nested directive
operands then keep annotation newline rules; nested parentheses establish their
own independent value/newline context. A directive's child stops before a following
composite literal. Decorated array/matrix types can form typed literals through
ordinary suffix grammar; a helper type cannot form that suffix directly.

Constructor syntax is checked without name/type resolution. Parentheses and other
decorator nodes are transparent for this check, while `Helper_Type` is a distinct
boundary. '#simd' and '#sparse' require array/slice syntax; '#soa' additionally
permits dynamic/fixed-capacity dynamic arrays and single pointers, but not multi
pointers. Matrix-order directives require matrix syntax. Named aliases do not
satisfy these syntactic requirements. `PAR120` identifies a constructor mismatch;
missing operands retain `PAR025` and existing inner findings. Slice and capacity
applicability, enum domains, SIMD elements/counts, pointer element policy, helper
type validity, layout, and required checking timing remain semantic obligations.

Directives remain separate from parameter prefixes. Leading list recognition stops
before a type directive and lets type grammar consume it, including after actual
prefixes. Mixed later-name/type productions retain explicit handoff. Union and
value lists delegate hash operands to expression/type grammar; unknown hash
productions still hand off the whole selection, discarding provisional findings
while retaining prior errors. Opaque bit-field header/field directives retain their
own obligations. Nested procedure bodies remain separately counted.

Repeated and nested policy spellings do not authorize combined semantic flags.
The reference can replace an inner array/matrix decoration with an outer one;
semantic resolution must preserve that processing and checking provenance. Eager
constructor checks remain required in inactive/generic bodies, while element and
layout checks can depend on instantiation or branch selection. No directive proves
purity, retention, ABI, effects, roots, or permission for default reachability/DCE.

## Matrix, bit-set, and bit-field syntax

The same iterative workspace and entry points retain 'matrix[rows, columns]T',
'bit_set[domain; backing_type]', and 'bit_field backing_type {name: type | width}'.
No owner, public procedure, allocation point, import allowance, global context,
target policy, sizing bound, or publication rule changes. All source/token borrows,
four explicit scratch allocations, exclusive workspace access, deterministic
findings, allocation-free calls, failure atomicity, and cancellation rules apply.
Nested operands/types and field lists use frames, never host recursion.

Matrix parameters retain both dimensions and their comma before the element type.
Bit-set parameters retain a domain expression, with range operators allowed
locally, and optional explicit ';'/backing type. A comma or synthetic separator
before a backing type produces `PAR083`. Missing brackets reuse `PAR027`; a
missing matrix comma produces `PAR082`. Missing operands/types reuse existing
findings. Dimensions and backing types inherit enclosing newline policy, unlike
array bounds in value context; grouping can establish independent newline policy.

Bit-field backing types and fields own their local type/newline context. Each
declaration retains name(s), ':', type, '|', a distinct `Bit_Width` expression
wrapper, and an optional literal tag. Missing/multiple names produce `PAR084`;
missing ':' or '|' produces `PAR085`. Braces/list separators reuse aggregate
findings and recovery. Invalid name-start tokens are retained with progress;
missing children are never replaced by invented source tokens. One synthetic
newline before the body and a final field newline before '}' are allowed. Other
field separators need commas. Width expressions disable top-level ranges and
typed-literal suffixes; nested groups/calls retain independent value context.

Matrix and bit-set types can precede composite literals; direct bit-field type
syntax cannot, including through grouping. A named bit-field type retains the
ordinary identifier-literal grammar. Type-context matrix annotations can omit a
row/column operand, and bit-field annotations can omit a width. Those omissions
remain syntax for semantic validation; value-context spellings produce operand
findings. Literal validity, constness, bounds, allowed element/storage/field types,
width parentheses/size, uniqueness, packing, layout, and instantiation checking
timing remain semantic obligations. Nested procedure bodies stay counted.

Every dimension, domain, backing type, field, tag, width, and initializer remains
available for reference-required checking and later explicit roots/dependencies,
effects/traps, and default first-class reachability/DCE. Apparent non-use cannot
authorize removal or determine which checks depend on instantiation. Opaque
directives still retain whole-selection handoff and prior source errors.

## Aggregate types and composite literals

The same workspace and entry points parse basic struct, union, and enum types,
typed composite suffixes, and bare brace literals in value positions. No new owner,
allocation, import dependency, or global grammar context is introduced. The existing
range, sizing, lifetime, error/region, cancellation, and atomic publication rules
apply unchanged. Nested aggregates and composites use iterative frames.

Struct bodies record named or unnamed fields, comma-separated name lists, optional `using`,
types, and optional string tags. A trailing name comma before ':' and a `using`
declaration with multiple names are source errors. Field defaults are retained
with an error rather than evaluated or discarded. Union bodies record type
variants. Enum bodies record an optional base type and implicit or explicit case
values. Mixed complex unnamed-to-named field lists and nested
opaque grammar productions hand off the whole selection as a counted region. Handoffs
retain prior errors and discard provisional grammar findings, as above.

Composite elements retain positional expressions or key/'='/value syntax. Keys
can be names, map-key expressions, indices, or ranges; names and values are not
resolved. Typed suffixes attach to the complete type expression before following
postfix operators. Type-context frames stop before a literal body, so the element
type in '[2]int{1, 2}' remains 'int'. Bare braces cannot start a type production.
Grouping preserves the eligibility of a typed literal base; arbitrary value,
pointer, context, and implicit-selector operands do not become literal types.

Every field/element list owns its newline policy even inside an outer group.
Commas separate entries, with one trailing comma allowed. A synthetic separator
immediately before '}' is allowed; other newlines and explicit semicolons require
a comma. Groups inside an element establish their own newline context. Composite
element expressions permit ranges independently of the enclosing expression;
subscripts still enforce their own range restriction. Enum base types permit a
synthetic separator before their opening body brace. Findings `PAR030` through
`PAR035` cover list separators/closers, aggregate bodies, trailing name commas,
field defaults, and multiple `using` names. Missing operands/types reuse existing
findings. Recovery preserves storage containment without invented tokens.

Struct/union headers retain optional parenthesized `Parameter_List` and optional
`Where_Clause` before their braced field/variant list. They share the signature
list machinery with explicit record context; results/conventions are absent.
Names, types, defaults, and 'typeid/type' specialization remain syntax, with no
constant evaluation or binding. All record parameters must use one name style,
plain or '$', across the full list. A top-level specialized 'typeid' can belong
to a plain record parameter. `PAR078` reports empty/wholly unnamed parameter
lists; `PAR079` reports mixed name styles, 'using', and variadic record parameters.
Existing list/default/tag and blank-name findings apply. Each list owns newline
policy; a synthetic newline can precede 'where' or the aggregate body.

An entirely unnamed struct field list retains each type in `Field_Declaration`
without a fabricated name or colon. Initial identifier lists followed by ':'
remain named declarations, so 'struct{int,x:int}' has two written names.
After named declarations begin, a missing ':' produces `PAR080`. An unnamed
field tag produces `PAR081`; unnamed 'using' requires a single field (`PAR035`).
If a type cannot start without consuming a token, recovery advances over an
invalid child or completes at a delimiter; it never repeats an empty field.
Mixed complex type-to-name productions retain the whole-selection handoff.

Record constraints use the same ordered expression list as procedure constraints.
Header braces cannot become typed-literal suffixes, but a bare composite can
start a constraint operand; this also applies to procedure constraints. Nested
contexts retain independent brace/newline rules. Constraint type/truth/constness,
non-parameterized constraints, argument mapping/defaults, instantiated fields,
checking timing, type identity, layout, and liveness require semantic validation.
No owner, API, dependency, allocation point, scratch bound, or publication rule
changes. Parameter/default/constraint bodies retain their separate region counts.

Field/element order, all values and branches, source spans, and raw token origins
remain explicit. Parsing does not authorize initialization/evaluation order,
implicit allocation, file feature policy, uniqueness, mixing positional/keyed
elements, range bounds, enum numbering, type identity, layout, or reachability.
The driver must validate file policy; semantic checking owns value/type rules and
effects. A clean grammar result alone cannot authorize execution or elimination.

## Aggregate header tags and warnings

Struct/union headers retain optional ordered `Aggregate_Tag_List` between their
parameter list and constraints/body. Tags contain written '#' and name tokens
plus any expression argument; aliases are never rewritten. Struct tags include
'packed', 'all_or_none', 'raw_union', 'simple', 'align', 'field_align',
'min_field_align', and 'max_field_align'. Union tags include 'align', 'no_nil',
'shared_nil', and the invalid 'maybe' spelling with a source finding.
Recognition is language syntax, independent of configured display identity.

`PAR086` reports missing tag names, `PAR087` invalid tag/owner combinations,
`PAR088` duplicates (including the minimum-alignment alias), `PAR089` conflicting
raw-union/all-or-none or no-nil/shared-nil policies, and `PAR092` invalid '#maybe'.
`PAR090` warns on an unparenthesized expression; `PAR091` warns on deprecated
'#field_align' at a zero-width point at the name, with guidance that also covers
parentheses. Duplicate tags do
not need an additional deprecation/parentheses warning at the same tag. Warning
findings retain severity and do not set or clear `has_errors`.

Tag expression context stops before the next top-level '#' and a typed-literal
body suffix. Unary/binary/conditional/cast operands inherit that boundary;
groups/calls/subscripts establish independent context. Header tag lists do not
inherit outer-group newline permission. Newlines between tags are source errors;
a synthetic newline before constraints/body is allowed. Parameters precede tags.
Annotation alignment arguments can remain absent at a body brace for separate
semantic validation. Missing value-context arguments produce operand findings.

The same four explicit allocations, sizing bounds, immutable call-only source/
token borrows, exclusive workspace access, allocation-free iterative calls,
deterministic findings, cancellation, and atomic publication rules apply. Tag
recognition borrows source bytes only during the call; no string view, owner,
global context, cache, dependency allowance, target policy, or public procedure
is introduced. Immutable output survives scratch reuse. Nested body regions stay
counted, and opaque nested grammar still hands off the entire selection while
discarding provisional grammar findings and preserving prior source errors.

Parsing does not evaluate tag arguments, enforce constant/power-of-two alignment,
choose packing/field offsets/nil representation, or decide semantic checking
timing. All written tags, warnings, arguments, fields, and initializer effects
remain available for required checking and default first-class reachability/DCE.
Unused generic declarations cannot uniformly skip or eagerly receive all checks.

## Procedure signatures and body regions

Expression and type entry points share procedure signature grammar and the same
workspace, allocation-free calls, range validation, failure-atomic publication,
ownership, cancellation, and source/API error rules. No allocator, dependency,
owner, or target default is added. Signatures are iterative even when procedure
types nest in parameters, results, arrays, or aggregate fields.

Signatures record the keyword, optional string calling convention, parameter
list, optional arrow, and result list. Parameters and parenthesized results may
have named declarations or unnamed type entries. Named declarations retain name
lists, ':' and optional type, '=' and default expression. Inferred defaults use
the same absent-type representation. Parameter 'using' prefixes and '..' variadic
types remain explicit. Results may be a single unparenthesized type, an empty or
populated parenthesized list, or the '!' diverging marker. No omitted name,
default convention, implicit result value, or type is invented.

Each signature list owns its comma/newline policy. A trailing comma or final
synthetic separator before ')' is allowed; newlines between entries require
commas even inside outer grouping. A newline or explicit semicolon between
entries reports `PAR038` at its start and identifies which separator occurred.
Type grammar retains its annotation newline
rules. Default expressions establish their own value/newline context. An arrow
must follow the parameter list without an inserted separator. Value-context
procedure bodies or '---' markers may start after a synthetic separator;
type-context signatures stop before a body or marker. Calling-convention strings
retain raw origins for the literal seam; parsing neither decodes strings nor
selects, validates, or defaults an ABI.

Default values require a single name. Variadics require one parameter name when
named, cannot repeat, and cannot appear as results; parameters following a
variadic require defaults. Results cannot use 'using'. Structure-only tags are
retained with an error. Missing parameter lists, closing delimiters, declaration
separators/colons, and these constraints produce `PAR036` through `PAR044` findings;
trailing name commas and multiple 'using' names reuse `PAR033` and `PAR035`.
Name/type validity, constness, calling-convention validity, file feature policy,
foreign body requirements, and argument/result mapping require separate checking.

Value-context signatures with a brace body publish `Procedure_Expression` with
signature and token-only `Region` children. The region includes its braces and
all body tokens. Only brace extent is scanned; an absent closing brace produces
`PAR043`. Statement grammar and non-brace delimiters remain obligations of a body
consumer. Even an empty body is a counted region. A '---' body marker is an
explicit operator child, with no statement region. The marker does not authorize
the foreign/definition rules that permit it.

`region_count` counts published unresolved `Region` nodes, excluding the outer
file/selection wrappers. An expression or type handle may be nonzero while this
count is positive. Several procedure literals can contribute several body
regions. Signature findings and prior errors survive body-region publication.
A body region must be discharged by statement/body grammar, never by interpreting
its braces as a composite value. Other directives, mixed unnamed-to-named field
forms, and other opaque productions still hand off the whole selected
expression/type. That handoff
replaces all provisional nodes/regions/findings with one region and preserves
prior errors. Every semantic consumer requires zero remaining regions and no
source/value/type errors. Source order and all body tokens remain available for
explicit effect, dependency, root, and reachability analysis.

## Procedure groups

A value-context `proc` followed by `{` on the same line opens a procedure group
instead of a signature. The group retains the `proc` operator and its ordered
entry expressions in source order under one `Procedure_Group` node; no separate
list wrapper, separator node, overload order, or resolution result is invented.
Entries are ordinary value expressions without range permission, so member
access and calls remain visible for classification. Identifier and selector
entries are valid members; grouped names stay transparent. A newline between
`proc` and `{` keeps ordinary signature grammar, and type-context groups retain
the whole-selection handoff with prior errors preserved.

Each entry list owns its comma/newline policy. A trailing comma or final
synthetic separator before `}` is allowed; entries on separate lines still
require commas. `PAR135` identifies missing entries, missing
closers, and separator violations; empty groups and non-name
entries link verbatim with no eager finding. `PAR136` identifies
only entry shapes the checker never classifies, so unclassified
shapes still fail closed at the grammar. Duplicate entries remain
visible without an eager finding; overload identity, membership
validity, and declaration/instantiation checking
timing are separate semantic obligations. Recovery retains every written entry
and never invents members or source bytes.

The existing four-allocation iterative scratch, capacity bounds, call-only
borrows, exact measurement, failure-atomic node/message publication,
deterministic recovery, allocation-free calls, and cancellation rules apply.
No public API, allocator, import allowance, overload policy, or target default
is added. Nested procedure bodies remain counted independent regions. Semantic
analysis owns group resolution, ambiguity, and call mapping before lowering;
spelling alone grants no retention or removal permission under default
reachability/DCE.

## Inline assembly templates and groups

`asm` followed by `(` opens a template header parsed through the shared
procedure list machinery: named or unnamed parameters, an optional `->`
result list, then a brace body. `asm` followed by `{` opens a group of
ordinary value expressions instead. A newline may separate `asm` from either
opener, and type-context `asm` retains the whole-selection handoff with prior
errors preserved. The template completes as one `Asm_Template` node holding
the `asm` operator, parameter and result lists, retained `where`/tag children
when written, and the token-only `Asm_Body_Region`; the group completes as
one `Asm_Group` node holding the operator and its entries. Instruction text
is balanced-brace scanned, never parsed as Odin, and string tokens cannot
confuse the scan. Defaults and `where` constraints are retained with findings
rather than dropped; prefixes, polymorphic names, tags, and variadic markers
parse permissively and stay visible for checking.

Each list owns its comma/newline policy. A trailing comma or final synthetic
separator before `}` is allowed; entries on separate lines still require
commas. `PAR142` identifies template structure (missing parameter list or
body, unclosed body), defaults, and `where` constraints; `PAR143` identifies
group structure (empty groups, missing entries, missing closers, separator
violations). Placement of templates, legality of groups, mnemonic and operand
validation, encodings, and result handling are separate checking obligations
against the explicit target description; the reference reports those at
check time. Recovery retains every written region and never invents members,
instructions, or source bytes.

The existing four-allocation iterative scratch, capacity bounds, call-only
borrows, exact measurement, failure-atomic node/message publication,
deterministic recovery, allocation-free calls, and cancellation rules apply.
No public API, allocator, import allowance, checking policy, or target default
is added. Instruction bodies remain counted handoff regions, never statement
grammar. Semantic analysis owns placement, legality, validation, and encoding
before lowering; spelling alone grants no retention or removal permission
under default reachability/DCE.

## Parameter prefixes

Parameter declarations retain an optional ordered `Parameter_Prefix_List` before
names or an unnamed type. Each `Parameter_Prefix` contains either a single 'using'
operator or '#' operator and written name. Hash prefixes include 'no_alias',
'no_capture', 'c_vararg', 'const', 'any_int', 'subtype', 'by_ptr', and 'no_broadcast'.
The 'subtype' spelling is a recognized but disallowed prefix in signature lists.
Leading hash prefixes are rejected on result and record parameter declarations;
'using' retains its
existing result/record and single-name rules. Parameters sharing one declaration
can use a leading hash prefix without the 'using' single-name restriction.

`PAR099` reports a missing identifier, `PAR100` an unknown prefix, `PAR101` invalid
list permission, and `PAR102` repetition. A repeated kind produces one repetition
finding per prefix list. Recovery retains written entries with findings rather
than dropping them or inventing names. 'using' list restrictions retain `PAR035`,
`PAR044`, and `PAR079`. File feature policy remains separate from grammar.

Synthetic newlines after a prefix are permitted independently of outer grouping.
Commas between declarations, explicit semicolons, and default/type operand rules
keep their existing local context. Prefixes never consume an argument production.
Type directives ('simd', 'type', 'row_major', 'column_major', 'sparse', and 'soa')
remain distinct from prefixes and enter type grammar, including when preceded by
prefixes. Mixed later-name/type forms and opaque operands retain explicit handoff,
which discards provisional findings and preserves prior source errors.

The same four-allocation workspace, call-only source views, immutable borrowed
input, bounded iterative scratch, deterministic recovery, allocation-free calls,
atomic output failures, and cancellation between calls apply. No public function,
owner, dependency, mutable context, or ABI policy is added. Nested signature/body
regions remain independently counted. All prefix names keep authentic raw origins.

Pointer eligibility, capture/escape rules, constant arguments/defaults, permitted
integer conversions, broadcast permission, by-pointer ABI, C variadic convention/
types, declaration checking, and instantiation timing require semantic validation.
Written prefixes cannot authorize alias, no-capture, purity, retention, or removal
assumptions. Reference-required checking, effects, traps, and address escapes must
remain explicit before default reachability/DCE and direct machine emission.

## Shared signature names

The first named declaration in a parameter/result or record-parameter list can
retain prefixes before later shared names. Leading prefixes remain declaration
children; a later prefixed binding is a `Prefixed_Name` within `Name_List`, with
its own prefix list and plain/polymorphic name. Ordinary names keep their existing
layout. Source order, commas, exact names, and raw origins are preserved without
flattening metadata into declaration policy or inventing bindings.

Prefix recognition and repetition checking apply independently to each written
block. List permissions and 'using' name-count restrictions apply to leading
declaration prefixes; later shared-name prefixes in the first declaration do not
receive those permission checks. Their written presence does not establish policy
for the declaration or its bindings. Semantic analysis resolves applicability
under the selected reference behavior. Source placement is required information.

`PAR103` identifies a missing binding after a shared-name prefix. `PAR104` identifies
a later-name prefix in a subsequent declaration of the same list, with guidance
to move it before the first name or write a separate declaration. Recovery retains
the wrapper and prefix, including an omitted binding child when absent. Existing
unknown/repeated-prefix, polymorphic-name, and trailing-comma findings remain.
An unnamed 'using' parameter must be its list's only entry; `PAR035` reports this
independently of explicit file feature policy. No shared-name default, variadic,
specialization, or result restriction is relaxed.

The same bounded iterative workspace, four allocations, call-only input borrows,
allocation-free measurement/publication, immutable owned output, atomic capacities,
deterministic recovery, and cancellation between calls apply. Private prefix
parsing returns explicit list/kind values rather than changing declaration state.
Body regions and opaque type/default grammar remain independent obligations.
Complex non-name/type mixtures retain counted grammar obligations. Prefix scope,
required declaration/instantiation checking, literal validity, effects/traps,
address escapes, and default liveness remain separate semantic responsibilities.

## Procedure suffix tags

Procedure signatures retain an optional ordered `Procedure_Tag_List` after results
and any `Where_Clause`, before the body or '---' marker. Each tag contains a '#'
operator and written name. Recognized spellings are 'optional_ok',
'optional_allocator_error', 'bounds_check', 'no_bounds_check', 'type_assert', and
'no_type_assert'. Tag names are grammar data, independent of display metadata.
There are no tag arguments. No node is rewritten into a check-policy flag.

`PAR093` identifies a missing identifier, `PAR094` an unknown name, `PAR095` a
duplicate, and `PAR096` opposite bounds/type-assertion checking tags. `PAR097`
rejects '#require_results' with guidance to use the declaration attribute.
`PAR098` rejects recognized suffix tags on a procedure type or a value signature
without a body/marker. Unknown/invalid tags already carry their own findings.
Foreign permission for a written '---' marker requires separate validation.

Without outer grouping, synthetic newlines cannot precede the first tag or
separate tags; a newline before the body remains permitted. Outer grouping permits
tag newlines before a constraint clause has been written. A completed constraint
expression stops before a top-level '#', but newline before a tag after constraints
remains significant even inside outer grouping. Grouped/call constraint operands
retain their own contexts. Single result element/specialization types inherit the
suffix boundary. Recognized type directives enter their type grammar rather than
being mistaken for suffix tags. Basic directive operands follow ordinary value
grammar where the surrounding production permits a value; other hash forms retain
grammar obligations.

The same four-allocation workspace, immutable borrowed inputs, call-only source
views, bounded iterative scratch, deterministic recovery, allocation-free calls,
cancellation between calls, and atomic publication rules apply. Tags add no owner,
public procedure, dependency allowance, target policy, or global grammar mode.
Nested procedure bodies retain independent counted regions; opaque nested grammar
still replaces the whole selection with one obligation and preserves prior errors.

Optional-result arity, final result types, mutual optional-tag exclusion, result
mapping, checking-policy scope, and required declaration/instantiation checking
belong to semantic analysis. Written tags do not establish effects, omit traps,
authorize skipping checks, or prove liveness. Required diagnostics, all source
provenance, and runtime effects must survive default reachability/DCE analysis.

## Polymorphic signatures and constraints

Expression/type grammar records '$name' patterns, optional '/type' specialization,
compile-time parameter names, and procedure 'where' clauses. Parameter name lists
retain distinct '$' markers and names; type patterns retain markers, names, slash,
and destination syntax. Bounds such as '[$N]$T' retain patterns without evaluating
sizes or deciding whether a binding denotes a value or type. A top-level parameter
'typeid/type' has distinct specialization syntax and requires polymorphic names.
The keyword is recognized by token kind, never by built-in name lookup.

These forms share the existing workspace, four explicit allocations, sizing
limits, read-only source/token borrows, exclusive access, allocation-free calls,
determinism, cancellation, and failure-atomic publication rules. Source snapshots
are queried during the call for blank-name checks and never retained in scratch.
No public owner/procedure, allocator, dependency allowance, global binding table,
specialization cache, target policy, or semantic context is added. Nested
specializations/signatures and constraint expressions use iterative frames.

Parameter '$' names and '$' type patterns have different node roles. Missing or
blank names produce `PAR074`. Mixed plain/polymorphic name lists, polymorphic result
names, and a specialized 'typeid' without polymorphic names produce `PAR075`.
Recovery retains invalid name tokens where possible and omits missing children.
Name validity/uniqueness, compile-time parameter defaults and values, binding
inference, constraint constness, specialization compatibility, and instantiation
validity require separate checking. Patterns do not create resolved types.

`Where_Clause` follows the signature results in source order and retains its
keyword and comma-separated expression list. It belongs to the syntax signature;
its presence on `Procedure_Type` does not authorize a semantic procedure type.
A defined procedure body remains a separately counted region. A constraint header
stops before typed-literal suffix braces and top-level membership operators;
bare composite literals can start constraint operands, independently of body braces;
groups/calls/subscripts establish nested value contexts. Each constraint owns
newline policy independently of enclosing grouping. A comma continues a constraint
list; a missing expression after 'where' or a comma produces `PAR076`.

Synthetic newlines can precede 'where' and a defined body. Procedure types and
undefined-body markers cannot carry constraints; `PAR077` reports these and absent
defined bodies. Signature/type result, source-error state, literal validity,
remaining body regions, and semantic success remain distinct. Nested literal
bodies in defaults/constraints remain counted; opaque type directives/mixed lists
still hand off the whole selection and preserve prior errors.

Every written signature, constraint, and body remains available. Required syntax
and declaration checking must be distinguished from reference-required checking
at instantiation. An unused generic body cannot be assumed to require the same
name/type checks as an instantiated body. Conversely, absence of an instance does
not authorize skipping syntax or declaration diagnostics. Semantic specialization
must record arguments, constraint/checking provenance, effects, and dependency
edges explicitly before lowering or default reachability/DCE transformation.

## Statement bodies

`Body_Result`, `measure_body`, and `parse_body` consume exactly one braced
statement-body range from the authentic full normalized stream and snapshot.
`Body_Result` carries exact node/message counts, unresolved `region_count`, a
`body` node handle, and `has_errors`. `Expression_Error` distinguishes the same
source/stream/range, resource, allocator, and capacity failures as other grammar
entry points. Source findings are successful API calls with `has_errors = true`.
The prior-error boolean must carry every earlier source failure and is never
cleared. A clean grammar result does not prove semantic or literal validity.

These entry points reuse `Expression_Workspace` and its explicit four-allocation
lifecycle. Capacity covers at least the selected token count, with positive
construction capacity even for an empty selection. All sizing, u32/host limits,
borrowed read-only inputs, caller ownership, nonaliasing, lifetime, deterministic
ordering, allocation-free calls, exclusive scratch access, cancellation between
calls, and failure-atomic publication rules above apply unchanged. Insufficient
outputs return required counts and write neither output; success changes only
returned prefixes. Measurement retains no source/token pointers. Workspace reuse
across expression, type, and body entry points cannot change published output.

Node one remains the full file wrapper; node two is `Body_Region` covering the
selection. `body` is node three when a parsed block is present, or zero for an
empty/recovered selection without a body or a whole-selection grammar handoff.
Output can be copied into a distinct immutable syntax tree; IDs are scoped to
that artifact. Selected body spans and normalized indices retain full-stream
coordinates and raw origins. The source tree/region/result is never mutated or
implicitly spliced. A consumer associates the resulting body artifact with the
original obligation using source identity and exact token/span range.

Blocks retain ordered statements and nested block boundaries. Explicit empty
statements remain nodes; redundant synthetic separators remain tokens. Simple
statements record expression lists, plain/compound assignments, local declarations
with names, optional type and ':'/'=' initializer, 'using' statements/declarations,
returns, break/continue with optional labels, fallthrough, and deferred statements
or blocks. Local declarations use distinct syntax from file outlines. Recovered
name lists retain non-identifier expressions in local variable declarations for
semantic checking; constant and foreign declarations retain the existing finding.
No operand,
scope, declaration, or statement is removed according to presumed reachability.

Each simple statement requires a semicolon/newline separator, closing body brace,
or selection end. A block can be followed directly by another statement. Expression
lists preserve written order and comma tokens. Return values allow a final comma
before a semicolon or closing brace; declaration and assignment lists require an
operand after every comma. Newlines after 'return' end the statement. Grouped,
call, subscript, and composite expressions retain their own newline/range policy;
body context does not override it. Type annotations use type-context grammar.
For missing statement separators before the recognized literal, name, keyword,
and punctuation categories, `PAR048` uses the reference token-kind wording and a
zero-width point at the preceding token's end. It leaves the next token available
for statement recovery.

Findings `PAR045` through `PAR054` identify opening/closing body braces, missing
declaration type/value, statement separators, extra expression lists, declaration
name/value counts, invalid deferred forms, invalid constant/foreign declaration names, trailing
body tokens, and invalid statement starts. Missing operands and increment forms
reuse existing findings. Declarations cannot provide more values than names;
constants require one written value per name. Mutable declarations can retain a
single multi-valued initializer. Empty, return, and nested defer statements are
invalid direct operands of 'defer'; deferred declarations require semantic checks.

Other directive statements and attributed foreign or
import forms, and other opaque productions hand off the entire body as one counted
`Region`, without a body handle or provisional grammar findings. Prior errors
remain set. Nested procedure literals keep their own counted body regions while
other statements can remain parsed. Zero unresolved regions, no source errors,
literal validation, and semantic validation are all required before semantic use.
Branch targets, result/assignment arity, assignability, unused expressions, types,
constant evaluation, feature policy, deferred-declaration rules, effects, and
reference-required unreachable-code diagnostics belong to separate checking.
Defer syntax records registration structure without selecting evaluation timing,
execution order, or retention policy. Every downstream liveness transform must
preserve required checking and observable behavior.

## Attributes on local declarations

Statement-body grammar retains ordered attribute groups attached to a local
declaration through `Attributed_Declaration`. Shorthand '@name' has a name leaf;
parenthesized '@(...)' has an `Attribute_Argument_List` of named entries with
optional '=' and value expression. Empty groups and a trailing comma are allowed.
Attribute names are identifiers, independent of display identity. Grammar does
not recognize a policy allowlist, resolve names, evaluate values, or infer flags.

Synthetic newlines can separate groups from one another and from the declaration.
Entries require commas; a final synthetic separator before ')' is allowed.
Explicit semicolons cannot replace commas or attach a declaration across an empty
statement. Values establish ordinary independent value context, while nested
groups/calls/subscripts retain their own newline rules. Attribute chains use one
iterative frame; nested procedure values/initializers retain counted body regions.

`PAR105` reports a missing shorthand name or group, `PAR106` an invalid entry name,
`PAR107` group closing/separator constraints, and `PAR108` absent or invalid
declaration attachment. Inner operand findings retain their existing codes.
Recovery preserves invalid entry tokens, missing values/closers/declarations, or an
invalid attached statement without inventing source tokens. Declaration grammar
and its terminator remain owned by the attached statement consumer.

The same four explicit allocations, `2 * capacity + 8` scratch bounds, immutable
call-only inputs, owned immutable output, allocation-free calls, deterministic
recovery, atomic capacities, and cancellation between calls apply. No public API,
dependency, mutable context, policy flag, or target default is added. Bare groups
do not invent entry/list wrappers, keeping repeated shorthand chains within the
shared bounds. Opaque values or attached foreign/import/header forms retain whole-
selection handoff and prior errors. File outlines retain ordered attribute
attachment with value-expression and foreign grammar obligations as described
above; body success never validates a compilation unit.

Attribute applicability, duplicate checking order, required values/types/constness,
private/link/export policy, result-use rules, feature policy, and required generic
checking timing belong to semantic analysis. Consumers retain wrappers when
checking deferred declarations and other context-sensitive rules. Written names
cannot establish roots, retention, purity, check suppression, or DCE permission.
Required diagnostics, all literal/body obligations, effects/traps, and provenance
must survive default reachability/DCE and direct machine emission.

## Conditional statements

The body entry point also records 'if'/'when', matching 'else if'/'else when'
chains, braced alternatives, and single-statement 'do' bodies. It shares the same
workspace, input/range validation, allocation-free calls, failure-atomic outputs,
lifetimes, cancellation, and explicit error/region obligations. No owner, import
allowance, target policy, or public procedure is added. Branch nesting and chains
use iterative frames; a source snapshot is borrowed through the call for line
queries and is never retained by scratch.

'if' can have an initializing simple statement separated from its condition by
an explicit ';', including an empty initializer. The header retains declaration,
assignment, or expression-statement syntax. 'when' has only a condition. A missing
separator cannot turn an assignment or declaration into a boolean expression.
Conditions retain all expressions and written alternatives without resolving
types, evaluating constants, selecting branches, or authorizing semantic use.

Header context stops an unparenthesized typed literal suffix before a branch
brace. A bare composite literal can begin a nested unary or binary operand.
Unary/binary/conditional operands inherit that context; grouping, calls,
subscripts, and literal elements establish their own value context. Cast operands
retain header context while destination types retain their separate type context.
Initializer values follow header brace rules too. Returning from those nested
expressions restores header policy through frame ownership, never a global mode.

A synthetic separator before a braced body or 'else' is accepted under the
default grammar policy. A synthetic separator used between initializer and
condition is an error. An explicit ';' after a braced branch detaches a following
'else'. A 'do' body must start on the same source line as the condition's first
token, or the 'else' token for an alternative, and must contain one non-empty
statement rather than a block. Its statement retains its own terminator rules.
Nested conditionals associate alternatives through their statement structure.
Style/disallow-do flags require separate configured-policy validation.

Findings `PAR055` through `PAR060` identify missing/invalid conditions, missing
bodies, explicit initializer separators, invalid alternatives, line constraints,
and invalid 'do' bodies. Missing operands and malformed inner statements retain
their existing findings. Recovery preserves written syntax and may omit children
or retain a non-expression statement in an invalid condition position. Opaque
header/branch productions still hand off the entire selected body as one region;
nested procedure-body regions remain counted across every written branch.

'if' initializer visibility, runtime branch scopes, and the enclosing-scope
visibility of selected 'when' declarations require semantic checking. A written
block is not by itself a scope-policy decision. Every branch remains syntax for
required checking: inactive 'when' syntax is checked, while its semantic checking
differs from a runtime 'if' branch. Constant evaluation, branch selection, effect
ordering, style policy, and liveness remain separate explicit stages.

## Loop statements

The body entry point records 'for' with an absent or written condition, a
three-part header, or an 'in' iteration clause. Iteration can follow an optional
simple-statement initializer and explicit ';'. Initializers, conditions, post
statements, binding expression lists, 'in', iterable/range expressions, separators,
and bodies have distinct roles in source order. No implicit condition or value is
invented. Braced and single-statement 'do' bodies retain all written statements,
including statements following exits and nested procedure-body obligations.

Loop frames reuse the same explicit workspace, capacity limits, failure-atomic
outputs, borrowed source/token lifetimes, allocation-free measurement/parsing,
determinism, exclusive scratch access, and cancellation between calls. No public
owner, procedure, import allowance, hidden mode, or allocator is added. Frame-local
header context stops literal suffixes before body braces. At the header level,
'in' separates bindings from iteration input; 'not_in' cannot replace it. Unary,
binary, conditional, and cast operands inherit this context. Groups, calls, and
subscripts establish their own value context, allowing membership expressions
within them. An iteration input permits '..<' and '..=' ranges. Range permission
does not override nested subscript grammar.

Three-part headers require two explicit semicolons, including empty condition or
post slots. A written initializer cannot be followed by both an absent condition
and an absent post statement. Synthetic separators can precede braced bodies, but
cannot replace header separators. A loop 'do' body must start on the same source
line as 'for' and contain one non-empty statement rather than a block. Its child
retains ordinary statement terminator rules. Configured style/disallow-do policy
is validated separately.

Findings `PAR061` through `PAR065` identify absent iteration bindings, header
separator constraints, invalid condition statements, initializer-only headers,
and absent bodies. Inner operand/list and 'do' findings retain their existing
codes. Recovery can omit missing children or retain invalid condition statements
and binding expressions with findings; storage validity never implies source
validity. Opaque headers/bodies hand off the whole body selection; nested procedure
regions remain counted even with otherwise parsed loop grammar.

Binding validity/count, shadowing, scope, iterable types, post-statement validity,
assignability, branch targets, effects, and unreachable-code checking require
separate semantic validation. All written loop syntax remains available even for
literal-false conditions. Numeric bound evaluation, collection evaluation, defer
timing, continue/post edges, break exits, and traps must be established before
lowering or liveness transformation; syntax child order is not an effect schedule.

## Switch statements

The body entry point records value and type switches, headerless value switches,
value-switch initializers separated by explicit ';', and ordered case clauses.
Each case retains its keyword, optional comma-separated values, ':' operator, and
ordered statements. An absent value list denotes written default syntax; an empty
case has no invented statement or body node. Switch braces and case-body roles
are distinct from ordinary block syntax. Every case remains present, including
unmatched cases, duplicate-looking cases/defaults, and statements after exits.

The same four-allocation workspace, sizing limits, read-only borrowed inputs,
exclusive scratch access, caller-owned outputs, atomic failures, determinism,
allocation-free calls, and cancellation between calls apply. No owner, public
procedure, import allowance, target policy, or global grammar mode is added.
Value headers retain optional initializer/separator and `Switch_Value` roles.
'name in value' retains a distinct type-switch binding/input clause; it does not
follow a value-switch initializer. An empty leading initializer is invalid.
Header brace/membership context follows the loop header rules, while groups,
calls, and subscripts establish nested value contexts. Value cases permit ranges
and composites; type cases do not permit top-level range operators. Type-case
expressions remain syntax until semantic checking establishes that they denote
types. Case grammar does not recognize built-in types by spelling.

Synthetic separators can precede switch braces but cannot replace initializer
separators or appear between case values and ':'. A comma continues a case value
list across a newline; a trailing comma still requires an operand. Case statements
retain ordinary separator rules. A switch requires braces rather than 'do'.
Findings `PAR066` through `PAR071` identify invalid switch-value statements,
missing type bindings, missing case colons, absent bodies, statements outside
case clauses, and missing closing braces. Initializer and inner-grammar errors
reuse their existing codes. Case keywords synchronize recovery across incomplete
expressions, lists, calls, signatures, and blocks without making malformed input
valid. Empty missing bodies may be omitted; rejected case-range tails can remain
`Invalid` children in their case value list. Recovery must advance a token or
complete a frame, including when a type operand fails without consuming input.

Opaque header/case/body productions still hand off the entire body selection,
discarding provisional findings and preserving prior errors. Nested procedure
regions remain counted across every written case. Distinct grammar, storage,
literal, and semantic obligations remain necessary before compilation. Duplicate
case/default checks, binding validity/counts, type coverage, case scopes, branch
targets, fallthrough restrictions, checking of unmatched cases, evaluation order,
defer effects, and liveness require separate validation. Written child order and
a literal switch value do not authorize branch selection, hoisting, or removal.

## Labeled statements

The body entry point records labels on blocks, 'if', both 'for' forms, and value/
type switches. `Label_Declaration` retains the name and ':'; `Labeled_Statement`
retains that declaration and the entire attached construct, including alternatives.
Definitions and branch-name leaves keep separate source spans and raw origins.
The parser does not resolve targets or infer control flow from matching spellings.
Declaration/type/header contexts remain distinct; a colon alone does not declare
a label, and labels are not interpreted in simple-statement headers.

The shared workspace keeps its four explicit allocations, sizing limits, input
lifetimes, exclusive access, allocation-free calls, deterministic recovery,
cancellation between calls, and failure-atomic output contract. No public owner,
procedure, allocator, import allowance, global name table, or target policy is
added. Iterative statement frames retain attachment without mutating a published
tree. Temporary single-expression list storage is replaced before publication;
every written expression child remains available even for an invalid label name.

A label name must be one plain identifier. Multiple names, non-identifier name
expressions, 'using' prefixes, and known invalid control attachments produce
`PAR072`/`PAR073` findings while preserving recovered structure. Recovery can retain
an expression/list or prefix in a label declaration and a rejected attachment.
Blank-name validity, duplicate names, scope, visibility, branch targets, and label
use as a value require separate semantic checking. No name is bound or invented.

Newlines after ':' preserve attachment; a newline between the name and ':' ends
the preceding statement. A labeled construct needs an ordinary statement
separator after it, even when an unlabeled block/control statement can be followed
directly by another statement. A separator already consumed by its 'do' child
satisfies this requirement. Missing separators reuse `PAR048`. An explicit next
separator is consumed before checking a previously consumed separator, matching
ordinary terminator policy without inventing an empty statement.

Opaque directives after labels or inside attachments still hand off the whole
body selection, preserving prior errors and one counted grammar obligation.
Nested procedure-body regions remain counted. Literal-false branches, statements
after labeled exits, and matching branch spellings never authorize pruning or
semantic success. Label namespaces, procedure boundaries, forward visibility,
break/continue applicability, deferred effects, and branch retention must be
validated before lowering and default reachability/DCE transformation.

Reachability and dead-code elimination are default, first-class compiler capabilities. Parsing preserves source structure and reference-required errors independently of later liveness decisions.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
