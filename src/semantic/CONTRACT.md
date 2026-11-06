# semantic contract

`Type_ID`, `Symbol_ID`, and `Expression` identify checked semantic values.

`Check_Options` carries the selected vet bit set and optional package names,
strict-style and warning-promotion booleans, entry-point and RTTI policies, named
definitions, custom attribute names, and integer-division-by-zero policy.
`bedrock` is the effective selected build mode; false selects normal mode.
`disable_non_constant_globals` and `disable_init_fini` are the effective
independent policies, including any implication of bedrock. They are borrowed
by value and do not themselves establish initializer or attribute checking.
`custom_attributes_present` records the flag even if its list contains no
names; `vet_packages_present` similarly records package filtering. `Definition.value`
is the nonempty raw flag value, interpreted by the checker;
its name and value are case-sensitive. `Integer_Division_By_Zero.Unspecified`
selects the reference default. Option slices and strings are caller-owned,
immutable, and borrowed only for the checking call; no option allocates,
performs I/O, or survives the call. Identical option values and inputs produce
identical results; cancellation and failures follow the checking entry point.

Zero IDs are invalid. IDs are scoped to the semantic artifact and must not be compared across sessions. Type identity is semantic, not a pointer/address or host layout. The artifact owns symbol/type storage. Its published values are immutable. Static errors emit diagnostics and prevent lowering of erroneous expressions. Constant evaluation must reproduce reference behavior and target widths.

Symbol values record whether a checked local variable has static storage and
whether that storage is read-only. Read-only storage implies static storage;
publication rejects either flag on non-variable symbols. These artifact-owned
facts are copied with the symbol and are not an address or lowering handle.

The package-private exact-value engine consumes decoded `literal.Number`
descriptors rather than reparsing literal digits. The semantic-to-literal
dependency permits that direct consumption. Its values and buffers are confined
to semantic checking and do not cross the component boundary.

`const_rational_from_parts` converts decimal digit values and a signed decimal
exponent into canonical rational text in caller-owned output. Digits, exponent
and output are borrowed only during the call; the returned text aliases output.
Digit input may overlap the output buffer.
It returns invalid-value or insufficient-buffer errors for invalid input or
insufficient capacity. Negative powers allocate from caller scratch only if the
coefficient, after cancellation of decimal trailing zeroes, still shares a
factor with ten and exceeds 64 unsigned bits; other powers write directly
without scratch allocation. That allocation is at most the coefficient's
input digit count, independent of the exponent, and is released before
return. Allocation failure is reported without writing the output. Results are
deterministic and cancellation is between calls.

`check_if`, `check_for_cond`, and `check_when` accept boolean types through
transparent aliases and distinct wrappers. `check_when` additionally requires a
constant; `check_when_taken` returns true or false only for a constant boolean,
otherwise unknown. These calls borrow the artifact and diagnostic buffers for the
call, allocate nothing, and report artifact or buffer failures through `Error`.

`check_ambiguous_type_value` reports a type expression used where its value
interpretation is ambiguous. It borrows the spelling and caller diagnostic
buffers for the call, copies its message into those buffers, retains and
allocates nothing, and reports buffer exhaustion through the ordinary error.
`check_constant_type_value` has the same ownership and failure behavior for a
type used as a constant initializer with an invalid annotation.
`check_literal_not_type` has the same ownership and failure behavior for a
literal used where a type is required.
`check_assign_parameter` reports assignment to a parameter with the caller-selected
pointer or shadowing suggestion. It borrows the parameter name, target spelling,
and caller diagnostic buffers for the call,
copies text into those buffers, allocates a note slice in caller scratch, and
returns ordinary exhaustion on insufficient capacity or allocation failure.
The caller keeps scratch alive until the diagnostic is copied or discarded.

Reachability and dead-code elimination are default, first-class compiler capabilities. Semantic artifacts must expose stable symbol dependencies, root reasons, conditional dependencies, and address escapes while preserving the reference's checking and compile-time evaluation rules.

One checking session owns one `Artifact`: an opaque handle over
allocator-owned scope, symbol, type, constant, and checked-expression
tables with artifact-scoped IDs where zero is invalid. Names copy into an
artifact text pool and are referenced by offset; no parser scratch or
mutable syntax storage is retained. References must already exist when
recorded, except that a reserved named type can be completed with a later
base. Allocation failure
fails one append closed and leaves the recorded prefix valid. Publishing
seals the artifact after re-checking ID ranges, kind validity, reference
ordering, named-type inline cycles, and pool bounds; only published artifacts enter lowering.

`artifact_reserve_named` reserves a fresh nominal identity before its base is
known. `artifact_complete_named` assigns an existing nonzero base exactly once;
an invalid handle, repeated completion, or direct named/alias cycle fails
without changing it. Both calls borrow the writable artifact, return
artifact-scoped IDs/errors, and never retain input storage. Reservation may
allocate from the artifact allocator and failure preserves its recorded prefix.
Before completion, only construction and identity comparison may use the
reserved type; consumers must not inspect its unresolved base. Publication
rejects incomplete bases and inline cycles through named, alias, array, matrix,
struct, and union components, while pointer and other indirect components do
not form inline edges. Cycle validation may allocate scratch through the
artifact allocator; failure leaves the artifact writable. Publication is not
a source diagnostic or a substitute for declaration-cycle checking. Calls are
deterministic and cancellation is between calls. Forking preserves reservations.

Type and checker-owned exact-value tables grow geometrically, falling back to
the required capacity when a larger allocation fails. Allocation failure still
leaves their existing prefixes valid; their handles and ownership do not change.

The artifact maintains a private reverse insertion-order index of symbols by
scope. Symbol and enum-member insertion update it atomically with the symbol
table. Forks own independent copies; generic rollback removes index links before
symbol IDs can be reused. Concrete-type proof traverses only the relevant scope
members and does not allocate or retain a proof across artifact mutations.
Generic-cycle proof likewise traverses the indexed members of each type scope.
Procedure result tuple construction also uses this index; result elements
retain their original insertion order.
The artifact also maintains a private `(scope, name)` lookup index while
symbols are inserted. It records the first member and the first non-private
member independently, including duplicate names. Lookup allocates nothing and
never rescans a scope; retained procedure, struct, and enum name-collision checks
use the same index. Index storage uses the artifact allocator; failure to
grow it leaves the existing prefix valid. Forks copy it independently, and
generic rollback removes entries before symbol handles and pool text are reused.

For a registered named struct, declaration checking can diagnose self-cycles
through represented struct fields and fixed arrays after checking all fields.
The reservation is used only while constructing those fields and remains
incomplete when the declaration fails; it is never bound as a completed type.
Other unproven constructors or field obligations remain uncovered. Diagnostic
buffer exhaustion rolls back the cycle findings and their budget counts; a
diagnostic limit retains its emitted prefix. Without a diagnostic sink, the
cycle remains uncovered.

For a declaration RHS, `retained_decl_type_shape(tree, expression)` returns
the innermost type-expression node and whether it defines a nominal type. It
unwraps top-level parentheses, `#type`, and `distinct`; direct struct, union,
enum, procedure and bit-field type syntax is also nominal. Other syntax is
classified as an alias candidate, not proven to denote a type. A nested
`distinct` inside another type is not unwrapped or accepted by this helper.
An optional initially-zero output receives the first unwrapped `distinct` node,
or remains zero when none is present. An optional initially-empty caller-owned
dynamic array receives each `distinct` occurring after a helper or another
`distinct`, in traversal order. It grows using its configured allocator and
can retain a valid prefix on allocation failure. Without this output the
shape query allocates nothing. Nonempty initial outputs are invalid; the
caller owns the array and releases it.
`retained_decl_type_allowed(artifact, base)` follows aliases and completed
named types and rejects `any` and `typeid`; untyped basics and unresolved named
bases fail closed. These procedures borrow their tree/artifact,
retain nothing, return invalid handles as errors, and are
deterministic with cancellation between calls. Declaration resolution owns
symbol binding, cycle handling and diagnostics. A named enum literal must bind
its members to the reserved nominal identity; wrapping a finished anonymous
enum alone does not provide that binding.

`artifact_record_constant_return` records an artifact-scoped procedure, its
single integer result type, integer constant, and ordered nonempty-file source
span. The producer must have established that the whole body consists of the
checked return with no runtime effects or traps; the record does not establish
entry/export status or whole-program completeness. IDs, procedure kind and
signature, integer constant/type, span ordering, and duplicate records are
validated on insertion and again on publication. Retries with the same type,
canonical integer value, and span are idempotent even if the constant ID differs;
conflicting bodies fail. Storage belongs to the artifact and uses
its allocator; allocation failure preserves the recorded prefix.
`constant_return_info` returns a copy only from a published artifact and reports
`Unresolved` for an absent record. `published_proc_is_cdecl` tests the normalized
calling convention of a published procedure without exposing its pooled storage.
Both queries borrow the artifact for the call, allocate and retain nothing, and
fail on invalid handles. Cancellation is between calls; results are deterministic.

`artifact_record_call_return` records a checked direct no-argument call as the
sole body operation of a procedure, with caller and callee symbol IDs, a result
type, and its source span. A nonzero result type denotes a returned integer;
zero denotes a void call followed by a void return. Both symbols must be distinct
procedures in the same package scope. The callee has no parameters; both
procedures have one matching integer result or both have zero results. The
producer establishes the complete body and call
checking before recording, and must establish that the callee handle denotes
the actual called declaration rather than an alias with an unrecorded dependency;
this record is not proof of package completeness,
roots, symbol spelling, initialization, or calling-convention compatibility.
It preserves the callee edge and conservatively represents arbitrary call
effects and traps. Mutual call dependencies may form cycles, so liveness
consumers must traverse them safely. Conflicting records fail, identical retries
are idempotent, and a procedure cannot have both call-return and constant-return
records or both call-return and empty-procedure records. The artifact owns the record through its allocator; allocation failure
preserves the prior prefix. Publication revalidates the record and seals it.
`call_return_info` returns a copy only from a published artifact; it allocates
nothing, borrows for the call, and returns `Unresolved` for an absent record.
Calls are deterministic and cancellation is between calls.

`artifact_record_empty_procedure` records an artifact-scoped package procedure
with zero results and an ordered, nonzero-file body span. The producer must have
established that the complete checked body has no statements, runtime effects,
or traps. The record establishes neither entry/export status nor package or
runtime completeness. Symbol kind, package scope, result count and span are
validated on insertion and publication; identical retries are idempotent and
conflicting records fail. The artifact owns the record; allocation failure
preserves its prior prefix. `empty_procedure_info` returns a copy only from a
published artifact and reports `Unresolved` for an absent record. Both calls
borrow their inputs, perform no I/O, are deterministic, and permit cancellation
between calls; insertion alone allocates through the artifact allocator.

Checking obligations record what must be checked, in append order, with
the context that decides when: ordinary, generic, instantiation, selected,
inactive, and foreign. Table order is the diagnostic order and never
depends on roots or reference flags; unreferenced obligations still require
their checks. Provenance travels inline with each obligation, naming source
text, instantiation sites, selection branches, import edges, or
configuration. Sealed artifacts reject further obligations.

Graph checking uses a universe scope, a package scope for each package,
and file scopes whose parent is their package. Package-visible declarations
are recorded in the package scope; file-private declarations, imports, and
library names are recorded in the declaring file scope. The producer retains
the declaring file separately for resolution. The `private` bit on a package
member marks package-private rather than file-private visibility. Procedure
and block scopes descend from the declaring file; a nested procedure boundary
hides outer local variables and labels but not file/package variables.
The entity vocabulary includes builtin and nil bindings.

Name lookup walks the scope chain inside out with order-independent
tables: direct members, then `using` edges in order, then the parent
scope. Blank names never resolve or collide. Members arriving through an
edge that names an import symbol are foreign and skip private members.
Using targets may be later scopes, but must exist and differ from the
source scope. Lookup follows only direct members of an edge target and
does not recursively traverse its using edges. Past a nested procedure body scope, variables bound
outside stay undeclared while constants, procedures, and package
names keep resolving. `validate_names` reports SEM001 direct redeclarations,
SEM002 direct-against-using collisions, and SEM003 using-against-using
collisions with previous locations as bare labels; import aliases participate
in direct collisions for file scopes and stay with assembly for older scope
kinds. The SEM001 primary collapses the later name to a point,
matching the reference. When the previously recorded and current declaration
have the same nonzero file ID, their source byte positions determine which of
that pair is later; other files and absent file IDs retain recorded order.
This changes diagnostics only, not symbol lookup or cross-file input order.
`check_result_shadow` reports SEM030 when a
procedure body directly redeclares a named result, carrying the result
declaration as the label; the caller owns the shadowing decision.
Lookup resolves only valid programs and never silences a
collision. `check_use` resolves one value use or reports SEM025:
blank `_` is never a value and anything unresolvable is an undeclared
name, so callers never fabricate operands for unknown names.
`check_name_redeclaration` reports the same direct redeclaration message at
caller-supplied spans, with the previous span as a bare label. The caller
establishes both the collision and its ordering. The call borrows the name and
output buffers, copies its message and label into those buffers, allocates and
retains nothing, reports exhaustion normally, and is deterministic; cancellation
is between calls.

`lookup_package_member` examines one package scope directly and returns a
symbol plus whether it is exported. A package-private member is returned with
`exported=false`; a missing or blank name returns `Unresolved`. File-private
names are absent because they belong only to their file scopes. The call
borrows the artifact and name for the call, allocates and retains nothing,
rejects invalid or non-package scopes, and is deterministic. Cancellation is
between calls.

`collect_file_declarations` records direct file value names without attributes,
or with a single `private` attribute, without resolving their types or values.
A bare attribute or the string value `"package"` makes names package-private;
the string value `"file"` places them in the file scope. Other attributes and
non-literal or unrecognized values are uncovered. The optional
`Text_Literal_Reader` decodes a normalized token using its authentic raw token;
without it, valued attributes are uncovered. Its callback borrows the token,
user data and caller-owned output only for the call, allocates and retains
nothing, and returns decoded text or rune data in that buffer, or
`is_text=false` for other tokens.
`Too_Small` means the output cannot hold the full text; collection treats it
as uncovered, while other callback errors fail the call. The reader is
deterministic and cancellation is between calls. Initializer syntax
sets provisional constant versus variable kind; resolution may subsequently
assign a more specific kind. The result records each symbol, source file ID,
declaration node ID, and zero-based name/value ordinal in the caller's output
slice. Node IDs are meaningful only with that file's tree. File tags, the
package clause, and empty items have no bindings; other direct file items are
counted as uncovered, with the first kind and node/span returned. This count
describes collection only, not type, expression, body, or package checking.
`uncovered_kinds` additionally counts those collection events by syntax kind.
For each nonzero count, `uncovered_first` records the first item's node and
span of that kind; its node ID is meaningful only with the supplied tree.
The caller supplies a clean whole-file tree constructed from the same snapshot,
the owning package scope, and its child file scope. The artifact owns copied
names; the call borrows the snapshot, tree, and output for the call and retains
no pointers into them. It allocates only through the artifact allocator and
returns the recorded prefix on capacity, validation, or allocation failure;
the caller must discard or account for that prefix before retrying.

`collect_retained_file_declarations` has the same collection contract, but
also collects underlying value declarations with non-private attribute groups.
It classifies each constant initializer that is a direct, parenthesized, or
call-policy-wrapped procedure literal as a procedure symbol; other initializers keep their existing
classification. This identifies the declaration only and does not check its
signature, body, attributes, or runtime effects.
Retained collection applies the source file's `#+private` default to values
and foreign block members, with an explicit declaration or block visibility
taking precedence. Package-private names remain in the package scope;
file-private names use the file scope. Explicitly exported foreign library
bindings retain their package scope and inherit file privacy. An unrecognized
non-ASCII private-tag spelling is uncovered rather than guessed. The older
`collect_file_declarations` entry does not apply these retained-only rules.
For those value declarations it does not check attributes, infer their effects,
or authorize success. The caller must check attributes and the underlying
declaration before publishing any result. A single `private` attribute with
no argument or a literal `"file"` or `"package"` argument determines
visibility even when combined with other attributes; repeated or unsupported
private values remain uncovered.
Explicitly named foreign imports also register a library symbol in the file
scope, or in the package scope when any attribute is named `export`, without
evaluating attribute values. Their collected record points to the underlying
foreign import declaration and has ordinal zero. Every such import is still
reported as uncovered: path resolution and attribute checking are separate
obligations, and collection is not proof that the library is valid. A foreign
block collects
direct variables and constant-initialized names in source order. Each initializer
is provisionally classified as a procedure literal, a syntactic type name, or
a constant; resolution and invalid foreign-member diagnostics remain separate.
Literal
`private` attributes on the block and its members determine package- or
file-private visibility; other attributes are not checked by collection. An
unsupported member does not suppress supported siblings, and empty statements
introduce no bindings. The block remains uncovered:
missing bindings, its library, attributes, declarations and effects must not
be treated as checked. The collector validates capacity for its supported
members before adding bindings; allocation failures can leave a collected prefix.
The block contributes one uncovered event, and each unsupported member
contributes another at its own node. Unknown block visibility prevents all
member bindings, while unknown member visibility suppresses only that member.
An unsupported file-level `using` value declaration contributes one uncovered
event without registering its names; its legality and any resulting bindings
are not inferred by collection.

The optional `foreign_paths` slice on retained collection supplies
`Retained_Foreign_Import_Path {file, declaration, path}` facts. `file` is the
nonzero source file ID and `declaration` is the underlying foreign-import node
ID in that file's live tree. `path` is the exact resolved path used by the
selected reference compiler for that declaration and target, not its raw
literal or a host-derived guess. The driver establishes source, selected
target, collection-root and filesystem provenance and passes each matching
record at most once. Records for other files may share the slice; a duplicate
matching record or an empty matching path is invalid. The slices and path
bytes are immutable, borrowed for the call and never retained. Collection
derives an implicit name from a single literal path's supplied result and
records the foreign keyword span; it accepts only a proven nonblank ASCII
identifier. Other names, missing facts and multi-path syntax remain uncovered.
This only enumerates a library binding: path validity, attributes and the
declaration's remaining checks are independent obligations. No path is
resolved or file existence tested by semantic.

`retained_check_foreign_import_values(input: Retained_Check_Input,
report: ^Uncovered_Report) -> (bool, Error)` checks only the expression values
of a single-path or brace-list foreign import. `input.node` is its underlying
`Foreign_Import_Declaration` in the clean tree for `input.snapshot`;
`input.scope`, declaration files, universe, readers, options, target and
diagnostic sink must describe the selected checking environment. The caller
establishes that this import is active and checks its attributes separately.
It evaluates entries in source order using retained expression checking.
Proven constant strings of any retained string width are accepted; proven
constant nonstrings receive the reference's type diagnostic at each
expression. Proven nonconstant variable or value operands with representable
simple spellings receive the reference's constant-value diagnostic.
Other operand modes, expression failures with diagnostics and
missing evidence return `Uncovered_Construct` instead
of guessing. The boolean is true only when every entry passes this value
check; false with `None` means diagnostics were recorded. Failure rolls back
all diagnostics produced by this call, but checker exact values and
declaration-resolution effects may remain. Inputs and report are borrowed
for the call; allocations use the checker and supplied scratch allocator.
Success does not resolve, validate, return or retain link paths, and does not
validate attributes, the library binding or dependent declarations; these
are separate obligations. It is not proof of a valid import or compilation.

`retained_check_foreign_import_attributes(input: Retained_Check_Input,
report: ^Uncovered_Report) -> (Retained_Foreign_Import_Attributes, bool, Error)`
checks attributes of the active underlying `Foreign_Import_Declaration` in its
declaring file and selected checking environment. The caller establishes the
same graph, binding, declaration and expression prerequisites as the value
checker, and schedules it after procedure-body checking. It checks `export`,
`require`, deprecated `force`, `ignore_duplicates`, `tag`, `priority_index`
and `extra_linker_flags`, including duplicate names and represented constant
values. `priority_index` is the checked signed integer; exact values outside
the represented i64 range remain uncovered. ASCII linker flags are trimmed
and returned as a checker-owned exact-string handle, or zero when absent or
empty. Non-ASCII flags, unrepresented expressions and other attributes remain
uncovered. The boolean is false with `None` only for recorded errors. Errors
other than the diagnostic limit roll back this call's diagnostics; checker
exact values and declaration resolution may remain. Handles expire with the
checker. Inputs and report are borrowed during the call, allocations use the
checker and scratch allocator, no I/O occurs, and cancellation is between
calls. Deterministic results require the same inputs and expression evidence.
These facts do not check or retain paths, the library binding or link policy
and cannot authorize compilation.

`retained_check_foreign_member_library(input: Retained_Check_Input, symbol:
Symbol_ID, report: ^Uncovered_Report) -> (Retained_Foreign_Library_Result, Error)`
resolves the library of one registered package/file foreign variable or
procedure. The input node and symbol must identify that exact collected member, in its declaring
file's tree and scope. The caller establishes the member is active, including
all enclosing selected `when` branches, has checked collection and names, and
supplies the complete selected-reference package, file and universe scopes.
The matching live
declaration-file record, source, scope, target and graph remain unchanged
through this call and immediate consumption of the result. Anonymous and blank
blocks return a valid result with zero library. A named block returns the
visible library symbol, or records the reference diagnostic for a directly
resolved non-library entity or an absent name. Constants remain uncovered
because they may be library aliases. A diagnostic requires a sink and produces
`valid = false`; an incomplete lookup returns `Uncovered_Construct` instead.
Call once per block with an active member when composing block diagnostics;
empty blocks require no library lookup. Different members still need independent
declaration checks. The result borrows no storage but its artifact-scoped ID
and proof expire on relevant scope, source or graph mutation. This procedure
does not validate paths, attributes, member types or bodies, link names, usage,
effects, or compilation. Inputs are borrowed for the call, temporary text uses
the supplied scratch allocator, and diagnostic text is copied to the sink.
Cancellation is between calls; failures and deterministic behavior follow the
other retained checking entries.

`retained_check_foreign_procedure_body(input: Retained_Check_Input, symbol:
Symbol_ID, report: ^Uncovered_Report) -> (bool, Error)` checks whether one
registered, active file/package foreign procedure has a body. The caller
supplies the same member authentication and active-branch evidence as the
library check. Parentheses around the procedure expression are transparent.
The foreign marker returns true; a body returns false and records the
reference body diagnostic at its block. A missing sink or an unrecognized
member fails closed. This check does not validate the procedure signature,
attributes, library, link name or body contents. Even after the body diagnostic,
the caller must check the body and all independent declaration obligations
where the reference does so. Inputs are borrowed for the call, diagnostics
copy into the sink, no extra storage is retained and cancellation is between
calls; resource and handle failures remain distinct.

`retained_prepare_foreign_procedure(input: Retained_Check_Input, symbol:
Symbol_ID, attributes: Retained_Foreign_Block_Attributes, report:
^Uncovered_Report) -> (Type_ID, Error)` resolves one registered active foreign
procedure's signature with the retained type checker. The caller supplies the
same member authentication and active-branch evidence as the library check,
and passes the successful block-attribute result for that exact block and
unchanged checking environment. The block's default convention applies to the
outer procedure unless the signature specifies one; nested procedure types
retain their own foreign-syntax convention. It returns an artifact-scoped type
handle or fails closed on uncovered signature forms. It does not publish an
entity operand or prove the member valid: body, library, link metadata,
attributes, result-use requirements and other obligations are independent.
Inputs are borrowed, allocation uses the checker and scratch allocators, and
cancellation is between calls.

`retained_check_foreign_member_link_name(input: Retained_Check_Input, symbol:
Symbol_ID, attributes: Retained_Foreign_Block_Attributes, report:
^Uncovered_Report) -> (Exact_ID, bool, Error)` checks one active foreign
procedure or variable's `link_name`, `link_prefix` and `link_suffix`, and
returns the effective checker-owned exact-string link name. The caller supplies
the member authentication and active-branch evidence of the library check and
the successful attributes for that exact block in the same immutable checking
environment. Local affixes override the corresponding block affix; an explicit
member link name overrides inherited affixes. A nonempty local affix and an
explicit link name diagnose their conflict at the member name. For grouped
declarations the caller checks the first name first and retains
its attribute diagnostics; later names suppress duplicate attribute findings
but still diagnose per-name conflicts. Other member
attributes, duplicate link names across declarations, library, type, body and
all other checking obligations remain independent. Unsupported encodings or
expressions fail closed; false with no error means a diagnostic was recorded.
On failure the sink is restored except for `Diagnostic_Limit`. Inputs are
borrowed, diagnostic text and exact strings are copied, the handle expires
with the checker, and cancellation is between calls.

`retained_check_foreign_variable_initializer(input: Retained_Check_Input,
symbol: Symbol_ID, report: ^Uncovered_Report) -> (bool, Error)` checks whether
one registered, active file/package foreign variable has a corresponding
initializer. The caller supplies the same member authentication and active-branch
evidence as the library check. The result is true without a corresponding
initializer; otherwise it is false and records the reference diagnostic at the
name's start. A missing sink fails closed. Each name of a grouped declaration is
checked separately. This does not validate declaration arity, the type,
initializer expression, attributes, library, link name, or any other checking
obligation; initializers must still be checked where the reference checks them.
Inputs are borrowed, diagnostic text is copied, no extra storage is retained,
and cancellation and failures follow the foreign body check.

`retained_prepare_foreign_variable_type(input: Retained_Check_Input, symbol:
Symbol_ID, report: ^Uncovered_Report) -> (Type_ID, Error)` resolves the explicit
type of one registered active foreign variable through the retained type
checker in foreign syntax. The same source, scope and active-branch evidence as
the member library check is required. Grouped names resolve their shared type;
inferred types and unsupported type constructs fail closed. The returned
artifact-scoped handle does not publish an operand or establish variable
validity: initializer, arity, attributes, library, link metadata and other
obligations remain independent. Inputs are borrowed for the call, allocation
uses the checker and scratch allocators, and cancellation is between calls.

`retained_check_foreign_variable_thread_local(input: Retained_Check_Input,
symbol: Symbol_ID, report: ^Uncovered_Report) -> (Retained_Foreign_Thread_Local,
bool, Error)` checks only the `thread_local` attributes of one registered,
active foreign variable declaration. The symbol must be the declaration's
first collected name; one result applies to all its grouped names. The same
source, scope and active-branch evidence as the member library check is
required. The model is `.None` when absent; recognized models are returned
as enum values. False with no error means the checked attribute diagnosed an
invalid value, duplicate or initializer. Unresolved expressions and missing
diagnostic capacity fail closed. On failure it restores the diagnostic sink
except for `Diagnostic_Limit`. This does not validate other attributes,
initializers, variable types, libraries, link metadata, target lowering or
compilation. The caller must continue independent checks after a diagnostic,
subject to the error limit. Inputs are borrowed, diagnostic text is copied, and
allocation and cancellation follow the other member checks.

`retained_check_foreign_block_attributes(input: Retained_Check_Input, report:
^Uncovered_Report) -> (Retained_Foreign_Block_Attributes, bool, Error)` checks
attributes on one active namespace foreign block. The input node is the block;
the caller supplies its matching live declaration-file record and proves that
all enclosing `when` branches are active. Checked constant-expression lookup
requires the same scope evidence as other retained expressions. A successful
result with `valid = true` has `default_convention` empty when absent and
otherwise the canonical convention spelling to pass as
`foreign_default_convention` for each member's signature. The spelling is
immutable and remains valid independently of checker storage.
`require_results` records the block's inherited requirement for procedure
members; `private` and `file_private` record its package- or file-private
visibility. Collection must still independently establish the corresponding
member bindings, including for constant-expression visibility values.
`link_prefix` and `link_suffix` are checker-scoped exact-string handles, zero
when absent, containing the validated and trimmed inherited affixes. Their
lifetimes end with the checker; their values are consumed by semantic checks.
The user `tag` is checked as a constant string. Unhandled character encodings
fail closed rather than guessing link validity.
Invalid values or duplicates record reference diagnostics and return
`valid = false`;
unhandled attributes, expressions, targets or absent diagnostic capacity fail
closed. On failure the sink is restored, except that `Diagnostic_Limit` keeps
already recorded diagnostics and the stopped budget. Attribute
validation alone is not proof of complete block checking: library identity,
members, types, bodies, link names, and all other obligations remain separate.
The call borrows its inputs, uses the supplied scratch allocator and copies
diagnostic text to the sink. Accepted affixes are copied into checker-owned
storage using the checker's allocator, including when a later attribute fails,
and are released with the checker. Cancellation is between calls; failures
and determinism follow other retained checking entries.

`collect_retained_pending_file_declarations` has the same behavior and
ownership as `collect_retained_file_declarations`, except direct file-scope
imports and namespace `when` statements, including those directly inside
foreign blocks, are deferred rather than counted as uncovered.
An attributed file import is also deferred but remains counted as uncovered
for independent attribute validation; its attributes do not determine the
import's file-local binding.
The caller must separately bind every deferred import and select/check every
deferred `when` after the unconditional graph declarations are registered.
The operation does not validate those deferred items and is not proof of
complete file checking; imports inside selected conditional blocks are not
deferred by this entry. A package's collection is complete only after every
selected file has been collected and every active `when` branch, foreign
block and import has been collected without unresolved binding-producing
items. A file's collection additionally requires its file-local bindings.
The absence of a name in a partial artifact is not an undeclared-name proof;
universe and lexical bindings must also be complete for unqualified lookup.
`Collection_Result.binding_uncovered` and its first node/kind separately count
uncovered items that may leave pending bindings incomplete. A supported foreign
block or explicitly named foreign library remains in the ordinary uncovered
count for later library, attribute and declaration checking, but does not by
itself increment this binding count; unsupported members do. File-level
expression statements in the pending scan have no declaration bindings and
remain uncovered for later checking. Deferred imports and `when` statements
are excluded from the binding count and must still be handled separately.
Neither a zero binding count nor any recorded prefix proves a complete scope.

`collect_retained_pending_file_foreign_declarations(artifact, package_scope,
file_scope, snapshot, tree, declarations, pending, reader, foreign_paths)` has
the same inputs, output and behavior as `collect_retained_pending_file_declarations`,
except that file-attributed imports are deferred without a collection event:
the caller must enumerate every direct import, validate its attributes and
bind it separately before claiming the file is checked. Each supported foreign
block's checking event is deferred into
caller-owned `Retained_Pending_Foreign` storage. Its `blocks` records identify
the file scope and exact foreign block node; its `members` records associate
each collected member symbol and declaration ordinal with that block; its
`whens` records identify direct foreign-body conditionals, initially incomplete.
If the optional `imports` slice is non-nil, recognized foreign imports are
recorded there with their originating file scope, exact outer item and collected
declaration; otherwise they remain uncovered collection events. Its capacity
and `import_count` use the same caller-owned accumulation rules as the other
records. A block with unknown visibility may still be deferred when it contains
only empty statements: no member binding depends on that visibility, and the
block's attributes remain unchecked. Unrecognized or unprovable import names remain uncovered. All output
counts start at their supplied values, permitting accumulation across files.
Other collection events, including unsupported foreign members and unsupported
visibility, remain in `Collection_Result`;
no pending record validates attributes, signatures, libraries or other checks.
The existing pending-collection entry does not defer foreign blocks.

After registering collected declarations and obtaining the scope and graph
evidence required by `retained_collect_when_pending`, the caller uses
`retained_collect_when_pending_foreign(input, declarations, statements,
pending, report) -> (int, int, Error)` for each active file-level `when` and
each incomplete recorded foreign-body conditional. It selects branches by
the same guarded expression evaluation, appends selected blocks and members
to the inventory, and marks a recorded conditional complete only on success.
Nested selected conditionals are handled by that call; inactive branches do not
produce records. An unrecorded foreign-body conditional and a nested
file-level conditional are uncovered, and replaying a completed recorded
conditional is invalid. The caller must process file-level conditionals and
every newly appended incomplete foreign conditional before using the inventory
as evidence that selection is complete, register all resulting declarations,
and discharge every block, member, and recorded foreign-import checking
obligation; an empty or complete
inventory is not proof of a valid compilation. All inventory slices and
counts belong to the caller, which must not alter generated records or change
their source, scope, tree, artifact or selected graph while using them. Handles
expire with those objects. Capacity exhaustion, uncovered constructs, diagnostics
and other failures retain the underlying collection behavior; on any failed call
the caller must discard its partial output and artifact rather than replay it.
Calls are deterministic for the same valid inputs, borrow inputs only during
the call, use the supplied scratch allocator for conditional evaluation, and
do not perform I/O. Cancellation is between calls.

`retained_check_foreign_block(input: Retained_Check_Input, pending:
^Retained_Pending_Foreign, report: ^Uncovered_Report) -> (bool, Error)` checks
one inventoried active namespace foreign block after successful collection
and conditional selection. The caller supplies the same immutable provenance,
scope and graph evidence as the inventory and ensures that all relevant
non-foreign collection events have been discharged. The call authenticates the
block record, requires every recorded foreign-body conditional to have completed
selection, authenticates direct member ordinals, checks block attributes and
resolves the library once when active members exist. A member-free block needs
no library lookup. It checks each member's explicit type or signature, body
marker or initializer restriction, link name and supported attributes.
Checked nonblank members are assigned their artifact-owned types and registered
as resolved operands, independently of diagnostics on other members. Block
calling convention, visibility, link affixes and result-use requirements are
applied to the corresponding members; grouped declarations share attribute
checks but retain per-name link names and restrictions. Member `private`,
`tag`, `link_name`, `link_prefix`, `link_suffix`, procedure `export` and
`require_results`, and variable `static` and `thread_local` are checked.
Foreign variable attributes outside
the selected reference's variable-attribute set are diagnosed as unknown,
unless named by `custom_attributes`; repeated unknown names are diagnosed as
duplicates. Known attributes not otherwise checked remain uncovered. Deferred
procedure attributes are checked when their target is already a resolved, nondeferred procedure and its
parameters match the selected source input/result tuple, including pointer
forms. Invalid `linkage` values and internal foreign-procedure linkage are
diagnosed; valid linkage settings requiring downstream retention stay uncovered.
Procedure `disabled` attributes are type-checked and reject result values even
when false. A true value remains uncovered until disabled-call effects are represented.
Unsupported attributes, unavailable targets, mismatches and unverified
statements remain uncovered; no partial check establishes their validity.
An uncovered member or shared member attribute does not prevent independent
members in the same block from being checked and registered. The block still
returns `Uncovered_Construct`, retaining its reports and any checked members.
For registered nonprocedure constants and syntactic type names, it records the
reference foreign-member diagnostic when the initializer's description is
known, then remains uncovered until the initializer and its other obligations
are checked. Unrecognized initializer forms remain uncovered without guessing.
False with no error means a diagnostic was recorded. Even after a diagnostic,
the caller must check independent declarations and expression/body obligations
where the reference does so, subject to the error limit. Success does not
validate duplicate foreign link identities across declarations, foreign imports,
other blocks, the enclosing package, target lowering or compilation. Inputs are
borrowed, diagnostics are copied, and allocation, failures, cancellation and
determinism follow the attribute checker and inventory contracts. Failed calls
can leave checked types, exact strings and independently registered members.

`retained_foreign_entity_attributes(checker: Retained_Checker, symbol:
Symbol_ID) -> (Retained_Foreign_Entity_Attributes, Error)` reads facts for a
registered foreign member, revalidating its symbol kind and assigned type.
`link_name` is a checker-owned exact-string handle; `library` is the resolved
artifact-owned library symbol, or zero for an anonymous foreign block.
`require_results` is the
effective procedure requirement, and `thread_local` is the variable's checked
model. `deferred_kind` and `deferred_procedure` identify a checked deferred
target, or are `.None` and zero when absent. `No_Arguments`, `Inputs`,
`Outputs` and `Inputs_And_Outputs` select the target's arguments from the
source procedure; the three corresponding `By_Pointer` values pass pointers
to those selected inputs and/or outputs. IDs and exact values expire with
the owning artifact and checker. Missing members return `Unresolved`; a
non-foreign registration returns `Invalid_Kind`. Consumers must apply these
facts when checking calls, result use, deferred effects and lowering; ordinary
operand registration does not itself enforce those policies. A retained call
with a deferred fact fails closed rather than omitting that policy. A
`require_results` call is checked only where its result is directly consumed
by an assignment, local initializer, return, if/for condition, call argument, unary/binary
operator, conditional expression, `or_else`, `or_return`, `or_break`,
`or_continue`, selector base, index, slice or cast; other contexts
remain uncovered. Conditional calls accept a directly resolved foreign procedure
only when its live registered facts prove it has no deferred target, or a
directly resolved declaration with a checked procedure value and no deferred
attribute, including an inline-policy wrapper; indirect or stale callees remain
uncovered. Inputs are borrowed, no storage is allocated
or retained, no I/O occurs, and cancellation is between calls.

For an unqualified identifier inside a body, the statement owner must establish
complete, correctly ordered lexical scopes at the identifier's source position
and chain them to that file scope; parameters, local declarations, active
conditional branches, `using` edges and shadowing must all be accounted for.
The eventual diagnostic decision also needs the complete selected package/file
and universe scopes, validated imports and a lookup from the nearest lexical
scope through the file, package and universe scopes in visibility order. The
scopes and package/file evidence must refer to the same live artifact,
selected graph and source; mutation invalidates their composition.

`retained_check_constant_attributes` checks the attribute groups of one
`Attributed_Declaration` whose underlying declaration the caller has already
established is a compile-time constant. It checks groups and entries in source
order, diagnoses repeated names, rejects the reference's forbidden constant
attributes, and accepts configured custom names without evaluating their
values. Unknown names produce the reference-shaped error and suggestion.
`tag` checks covered constant expressions without a contextual type, accepts
string values and diagnoses missing or non-string constant values. Expressions
that are uncovered or nonconstant remain uncovered; nonliteral values require
both literal readers. `private` and
package-sensitive `builtin` forms not handled by this call are uncovered,
not unknown; other declaration kinds must not be passed as constants. It
returns false when it recorded any error, and rolls back all diagnostics
from this call on uncovered, capacity, validation, or allocation failure.
Input trees, options, report, diagnostic buffers and scratch are borrowed for
the call; temporary name storage uses scratch, and the diagnostic sink owns
copied finding text. The operation retains nothing, performs no I/O, is
deterministic for identical input, and supports cancellation between calls.

`retained_check_procedure_feature_attributes` checks all groups of the
file-root attributed declaration identified by `input.node` and
`input.retention_owner`. The owner must be its registered single-name,
direct procedure declaration, with the matching file scope, tree and snapshot
in `declaration_files`. Only `require_target_feature` and
`enable_target_feature` are accepted by this standalone operation; other
attributes remain uncovered. Covered constant expressions are evaluated
using the injected decoders and exact-value engine, including parenthesized
values and resolved constants.
The supplied literal decoders must decode tokens from that file; a missing
decoder for a value needed by this operation is uncovered.
Missing or non-string values, duplicate names, nonempty conflicting values,
and globally invalid feature names produce reference-shaped errors in order.
The result is valid only when the error is `None` and the returned boolean is
true. Its `required` and `enabled` are checker-owned `Exact_ID` string handles,
not artifact IDs; they remain valid only until the checker is destroyed.
Zero means absent or empty. `disabled` reports an unmet requirement; it does
not itself update an entity. Consumers must preserve that state and copy
decoded feature bytes into the declaration's fresh direct procedure type
before exposing it or destroying the checker. They must separately enforce
selected-architecture validity, call-site requirements and other procedure
semantics.

Procedure resolution composes these attributes with separately checked
procedure attributes, including verified private visibility and selected
file-level conditionals. It copies nonempty validated features to the fresh
procedure type, including bound generic instances. Generic header proof checks
feature attributes without a diagnostic sink. Unmet declaration requirements
and wasm enablement remain uncovered. Calls through a feature-bearing type
follow the call contract below. `target_feature_mode`
on checker and program inputs is an independent caller proof; it defaults to
unknown and must not be inferred from host architecture or feature metadata.

`Retained_Target_Feature_Mode.Default` and `.Default_Strict` are caller proofs
of strict-target-features being disabled and enabled respectively for the
validated target. Nondefault feature inputs additionally require the proven
configuration described below. `.Unknown` makes any nonempty feature
uncovered. A strict mode
rewrites a nonempty enabled feature to required after conflict checking.
Features are globally validated before default enablement is queried; no host
policy is inferred. Diagnostics are owned by the supplied sink; a missing sink
when an error is needed reports uncovered. All sink counts are restored on
uncovered, capacity, validation, or allocation failure. Expressions may append
checker-owned exact values and types even on failure. Trees, file records, sink,
report and scratch are borrowed for the synchronous call; temporary allocations
use scratch and are released, while exact values use checker storage. The
operation performs no I/O, is deterministic for equal inputs, cannot be
cancelled during a call, and permits cancellation between calls. It checks
neither procedure signatures nor bodies and does not authorize compilation.

The retained collector may register additional attributed declarations without
claiming their attributes are checked. When an attributed constant is registered,
single-name resolution checks these attributes after its initializer; other
multi-name forms remain uncovered. After recording attribute findings, cached
resolution requires the same logical diagnostic collection, including those
findings; a subsequent call without a sink is uncovered. Attributed integer
overflow is uncovered rather than omitting or misordering attribute findings.
Declaration cycles involving attributes are also uncovered for that reason.

`retained_collect_when` checks one file-scope or foreign-block namespace `when` node by checking its
condition as a constant boolean without a contextual type. Its condition
evaluation enables `Retained_Check_Input.conditional_lookup_guard`; callers
otherwise leave this implementation field false, `conditional_epoch` zero,
and `conditional_sources` nil. The whole-program entry uses the last field
internally to borrow its conditional-source graph during checking; it is not
an external handle and must not escape that call.
The guard applies at actual
identifier, selector-base and type-name lookups, not to the written shape of
an expression; directive keys that are data are not lookups. Each guarded lookup
currently succeeds for an unshadowed universe entity, an unconditionally
collected, registered constant whose initializer's actual lookups also pass
the guard, a constant registered by `retained_check_program` from a selected
branch under the same restriction, or an authenticated direct file import with a resolved target and
no competing file binding. Every relevant source is scanned for possible
shadowing. An imported member still requires its own normal entity checks.
A constant
declaration in another file is excluded from that scan only when its explicit
or file-default visibility is proven file-private; an explicit package-private
attribute overrides the file default. Unknown visibility remains a possible
shadow. The exclusion also applies to declarations in inactive `when` branches.
A constant
cached without guarded provenance is uncovered rather than trusted. A
diagnostic-free result from an earlier guarded condition is invalidated and
re-evaluated in the new condition, so all of its actual dependency lookups are
proved again; a prior result that emitted diagnostics remains uncovered rather
than replaying them. Evaluation may update the checker-owned declaration cache
and symbol type, and callers must maintain the same source, target and options
for the checker's lifetime. Other bindings and
insufficient evidence are uncovered. It does not diagnose an absent name or prove
a complete scope.
Retained name resolution uses the package-private `retained_lookup_checked`
entry. A lexical binding in the live body scope is not subject to the separate
package conditional guard; that guard applies when lookup
reaches package, file or universe bindings while conditions are selected.
Imported members still require normal checking in the target package.

To establish this evidence the caller loads the complete selected graph and
collects all unconditional bindings and imports,
including authoritative implicit names and targets. `declaration_files`
contains every selected file, its clean complete tree and snapshot, and its
corresponding artifact file scope. Foreign path facts, target and graph
provenance match collection. The selected graph, sources, scopes, imports and
bindings remain immutable throughout each check. Incomplete or duplicate
contexts, missing path/import evidence, unhandled namespace syntax, and
potentially shadowing declarations fail closed. The guard overapproximates
potential conditional declarations, including inactive branches in standalone
checks; a false result is not a language diagnostic. In the whole-program
entry a source whose selected branch is known inactive is excluded from that
guard. The entry first forces relevant scanned conditional sources, including
their enclosing sources, before each guarded unqualified lookup.
Only the selected block is collected. For a foreign-block condition, selected
members retain the enclosing block's visibility and the file's default
visibility; member attributes, foreign libraries, types and bodies remain
separate checking obligations. Nested conditions use the same selection rule.
Within each selected block it collects and registers immediate
constants, syntactic type names and syntactic procedure declarations before evaluating nested `when`
nodes, in source order. Those declarations are marked selected before nested
conditions use them; inactive branches do not register declarations.
`else when` is checked only when reached. It returns
the collected-declaration count and fills the supplied slice in that order.
The caller must process top-level `when` nodes in reference order and invoke
each only once. This restricted entry does not solve interacting global `when`
sources or prove scope completeness. Unsupported conditions and active items report
`Uncovered_Construct`, never an assumed
branch; syntax, resource and scope failures remain separate. The result count
and artifact may contain a valid collected prefix on failure; after an
incomplete collection that prefix may not all be registered. The checker
retains symbol and node handles, never borrowed trees, sources, options or
output buffers. The scratch allocator owns the temporary traversal stack.
The caller supplies the same live declaration-file contexts required for
declaration resolution throughout the nested call. It performs no I/O,
supports cancellation between calls, and is deterministic for the same
ordered inputs and artifact state.
Cancellation is between calls. Traversal and records are deterministic in tree order.

`retained_collect_when_pending(input, declarations, statements, report) ->
(declaration_count, statement_count, Error)` has the same contract, except
that every active file-scope expression statement in the selected branches is
returned as a `syntax.Node_ID` instead of being treated as an uncovered
binding. Only statements in selected branches are returned; neither their
expressions nor their diagnostics or effects are checked. The caller must
retain the corresponding live tree and snapshot, preserve every returned
statement and check it in the appropriate source/diagnostic order before
claiming success. IDs and declaration handles are borrowed through the
caller's output slices; the checker retains no slice or tree pointer.
On success statements are in source order; node IDs identify preorder in the
same tree. The declaration and statement counts describe written prefixes
even on failure, when statement order may be branch-discovery order instead.
An insufficient statements slice returns `Exhausted` before
collecting that branch; previously returned prefixes and checker mutations
remain. The caller must discard or account for all prefixes before retrying.
The original `retained_collect_when` remains fail-closed on those statements.
Pending statements are not package/file bindings; their existence does not
invalidate source-binding enumeration, which is not compilation proof.

`Retained_Checker` is an opaque owner for exact values and imported-package
targets associated with collected symbols. Creation borrows a writable artifact,
which must outlive the checker;
the checker allocates with its supplied allocator and its destruction frees all
owned values and zeros the handle. Never forge handles or use aliases after
destruction. `Exact_ID` is nonzero and scoped to that checker.
`resolve_literal_declaration` requires a clean file tree from the same live
snapshot and evaluates an untyped numeric, string, or rune literal
initializer on demand through the exact-value engine. It returns `covered=false`
without a value for other expressions or declared types; this is not a complete
declaration check. Numeric decoding is injected through `Number_Literal_Reader`
using authentic raw tokens. The callback borrows its context, normalized token
and output buffer only for the call, allocates and retains nothing, returns
digit slices in that buffer, and distinguishes nonnumeric tokens and capacity
or input errors. Text decoding uses the reader above. The caller supplies
distinct literal-decoding and exact-output buffers
and a scratch allocator; insufficient buffers return `Too_Small`. Inputs are
borrowed only for the call. Exact results copy their text into checker-owned
storage and survive input destruction or buffer reuse. Resolution allocates
through the checker and scratch allocators; an error creates no exact ID, but
may change scratch output. Repeated resolution of
the same validated symbol returns its existing ID. `retained_exact_format`
borrows a checker and ID, a nonnegative display limit, and caller output;
it uses the supplied scratch allocator and returns text borrowing that output;
an error may leave a written output prefix.
Invalid handles, allocation and evaluation failures return `Error`; no
diagnostic or successful compilation is implied. Calls are deterministic and
cancellation is between calls; destruction requires exclusive ownership.

`collect_retained_import` records a file-local import entity and its target
package scope. The name is nonempty (`_` is permitted), and its supplied
nonzero-file span identifies the written alias or path. The file and target
scopes must belong to the checker's artifact and have file and package kinds.
It copies the name through the artifact allocator and records the target
through the checker allocator; an error creates no binding. Name collisions are
reported separately by `validate_names`. `retained_import_target` returns that
target scope for a recorded import, `Unresolved` for another import entity, or
an error for an invalid/non-import symbol. Both calls borrow inputs for the
call, retain no external storage, are deterministic, and allow cancellation
between calls.

`retained_initialize_builtin_package(checker, scope)` initializes an empty
package scope whose parent is the initialized universe with package-visible
aliases for the checker's known universe type and builtin-procedure bindings.
Type aliases retain the same artifact-owned identity; builtin aliases retain the
same stable builtin ID and are validated against their package-owned symbols.
The caller supplies authoritative evidence
that this is the selected reference's builtin package; the operation does not
enumerate or prove all of its members. Constants, other procedures and missing types
remain uncovered, not undeclared. The checker and scope are exclusively
borrowed during initialization. Alias names and symbols are owned by the
artifact and builtin bindings by the checker; no input is retained. Checker
forks copy the package scope and bindings independently. The operation allocates, is deterministic,
allows cancellation between calls, and an error requires discarding the partial
checker/artifact before retrying.

`Retained_Type_Kind` names the categories of the graph checker's `Type_ID`
handles, including the composite and basic categories. It is a vocabulary,
not a constructor, layout, identity comparison, or a claim that the older
`Type_Kind` represents every category. `Retained_Operand` carries an
`Addressing_Mode`, artifact-scoped type and symbol IDs, a checker-scoped exact
ID, a stable builtin ID, a generic record owner, and a node reference. Zero IDs denote absent information.
An `Optional_Ok` procedure-call operand also carries its complete two-result
tuple in `optional_results`, while `type` is its first result type. Transparent
parentheses preserve this artifact-scoped handle. Consumers must promote the
optional call when two results are requested and must not fabricate the tuple.
Its `writable_indirect` bit is checker evidence that a variable operand
designates a checked writable package/file variable, storage reached through
an ordinary pointer dereference, a non-bit-field projection from such storage
or from a matching registered lexical variable, or an array, slice,
dynamic-array or multi-pointer index whose writable origin is proven. It is false by
default and is not an ownership or lowering handle.
Callers must not fabricate this evidence.
`nonconstant_origin` is a tree-scoped node ID proving that the reference
classifies an unchanged expression as nonconstant. It is recorded for checked
lexical variable references, addresses of checked variables or composites, checked unary,
cast, binary or selected `when` expressions and field projections with a proven
nonconstant operand, and checked ternary `if` expressions; transparent
parentheses preserve it. Zero means unknown,
not constant. Consumers authenticate the current provenance and its unwrapped
node against this origin. The package-private `retained_operand_nonconstant`
performs that check, also recognizing variable/context modes and checked
fallthrough calls. It borrows the tree and operand for the call, allocates and
retains nothing, reports invalid tree inputs, and is deterministic.
When a direct `#simd` array has a proven but unsupported element type, type
resolution records the reference diagnostic at the element and recovers as the
ordinary array. With a supported element and a zero or non-power-of-two count,
it records the length diagnostic at the count and likewise recovers as the
ordinary array. A power-of-two count above 64 emits the limit diagnostic and
recovers a SIMD type with that count; this type is not a proven valid type.
Missing diagnostic storage, unproven elements and non-direct array syntax remain
uncovered; recovered types do not erase findings.
Matrix type resolution checks both dimensions independently. Proven zero rows
or columns report their respective diagnostics when the dimension expression
can be rendered. A dimension above 64 or a product above 64 reports the
element-count-limit diagnostic. These errors recover the matrix with the
written dimensions and a proven valid element; that matrix is not a proven
valid type. Missing diagnostic storage, unrenderable dimensions, counts not
proven valid by the array-count check and invalid elements remain uncovered.
During enum construction, ordinary lookup can resolve an earlier field in the
enum's own member scope to its exact value and incomplete enum identity. That
identity is usable only inside the initializer; forward names and other enum
types remain subject to ordinary lookup and assignment rules. Source enum blanks
advance the exact next value and ordinal but are not scope members. Internally constructed enum fields can explicitly retain their names,
including `_`, as members; this distinction comes from the declaration data,
not the spelling of a source field. Blank selector names remain unresolved.
Bit-field resolution diagnoses a proven invalid backing before examining its
fields, then retains an unproven empty bit-field shape with that backing.
Missing diagnostic storage or an unproven backing remains uncovered.
For checked range bit sets, a proven non-integer backing reports its written
type and recovers an unproven bit-set shape. Missing diagnostic storage or an
unproven backing remains uncovered.
An `#align` on a packed struct reports the conflict at its argument without
evaluating that argument and recovers the packed struct without alignment.
Missing diagnostic storage remains uncovered.
After both map operands have been checked, a proven noncomparable, nonzero-size
key emits its reference key diagnostic and retains the map's key and value.
The recovered map is not a proven valid type. Unproven operands, missing
diagnostic storage and zero-size keys remain uncovered.
Each proven `#shared_nil` union variant without a nil value reports its own
diagnostic and remains in the recovered union. Such a union is not a proven
valid type. Missing diagnostic storage or an unproven non-nil variant remains uncovered.
An empty or single-variant `#no_nil` union reports the minimum-variant
diagnostic and recovers an unproven union. Missing diagnostic storage remains
uncovered.
Aggregate alignments that are proven one-limb integers but are not positive
powers of two report the reference diagnostic and recover without an alignment
override. The recovered aggregate is not a proven valid type.
Proven runtime values or variables used as alignment operands report that the
alignment must be constant; absent diagnostic storage remains uncovered.
Proven constant alignment operands of noninteger type or exact value report
the reference integer diagnostic and likewise recover an unproven aggregate.
Integer alignment magnitudes of at least 2^28 report the reference oversized
diagnostic with the full exact decimal value, including beyond signed 64 bits.
An empty union with valid custom alignment reports the alignment argument and
recovers an unproven, default-aligned union, after any empty `#no_nil` finding.
For syntactically empty or single-variant `#no_nil` unions, the nil-policy
finding precedes alignment-argument findings.
Its node ID is scoped to the originating tree and its span has that tree's
source file identity. The caller retains the artifact, checker, tree, and
source as needed to interpret the handles; the value owns no storage.
`Addressing_Mode.Generic_Record` has a nonzero artifact-scoped
`generic_record_owner` identifying the original collected definition; its
`type` and `exact` are zero. It establishes a supported template header and
its represented declaration-time obligations, not a checked instance. The
program checker may advance past that declaration because the reference defers
its polymorphic fields until instantiation; it must still check every use and
the rest of the graph. Consumers must not use it as an ordinary value or type,
or enter lowering on its evidence. Other modes have zero generic record owner.
`diverges` is true only on an unchanged, successfully checked call operand
or transparently parenthesized call operand guaranteed not to return normally.
Consumers must check the expression's error result, diagnostic state, `No_Value` mode and matching
provenance, and must not fabricate or alter the operand. False does not prove
that a call returns. This flag is control-flow evidence only: it does not
record evaluation, runtime effects, a checked body, lowering or liveness.
`call_falls_through` is true only on an unchanged, successfully checked
ordinary procedure call whose signature is not divergent, whether or not it
returns a value, or on a no-value atomic store, memory copy or zero, or
unaligned or volatile store or entry-point intrinsic, including their transparent parenthesized forms,
and only if checking added no errors. Transformations such as unary operators, casts, partial
expressions and conditional expressions clear this evidence. It means
the reference treats that call as fallthrough for return-path analysis, not
that the callee actually returns. Consumers must verify the error, diagnostic
state, mode and provenance; false proves nothing. It is mutually exclusive
with `diverges` and does not authorize removal of effects.
`intrinsic_effect` is a value-only `Retained_Intrinsic_Effect` classification
of the directly checked operation, retained by transparent parentheses.
For error-free calls it distinguishes atomic load, atomic store, thread and
signal fences, atomic read-modify-write
(including conditionally writing compare-exchange and integer-like arithmetic), memory copy, memory zero, volatile memory zero,
unaligned load and store, volatile load and store, entry-point invocation, trap, and unreachable. The value carries no storage
or allocation and has the operand's lifetime. Cycle-counter reads are classified
separately as nondeterministic operations. It is not a record of execution,
ordering, locations, memory-order arguments, or the effects of callee and
argument evaluation. `Unknown` proves neither purity nor absence of effects,
and composite expressions do not aggregate child classifications. Consumers
must preserve independently evaluated child effects, check the expression
error and diagnostics, and must not use this field alone to eliminate code.
`read_cycle_counter_frequency` checks arity and rejects proven non-arm64
targets with the reference diagnostic; other target descriptions fail closed.
`optional_exit_statement` is true only on an unchanged, checked optional-exit
expression, a status-only `or_else` with a proven diverging no-value fallback,
or a transparently parenthesized one of those; it proves that the expression
may be used in statement position and that the reference does not treat that
statement as terminating. Consumers must check the error, operand
mode and matching provenance and preserve diagnostics. False proves nothing.
Other expression operations must not propagate this statement-only evidence.

`retained_optional_split(checker: Retained_Checker, tree: syntax.Tree, child:
Retained_Operand) -> (success, failure: Type_ID, error: Error)` returns
artifact-owned `Type_ID`s for the exact operand returned by checking
that child in the same checker and tree. The caller must not fabricate or alter
the operand and must keep the checker, artifact and tree live for the call;
the procedure verifies the node reference and span but does not authenticate
the checking transaction. A value or optional-ok tuple with at least two elements
returns its final element as the failure and its leading element as the success.
For more than two elements the success is a newly allocated tuple retaining the
leading types and names. A checked map-index, type-assertion, or optional-pointer
operand returns its value type and a typed `bool`; the latter reuses the first existing retained basic
`bool` type or allocates one in the writable artifact. A scalar value,
variable or constant returns zero for success and its own type for failure.
Other modes, scalar optional calls and shorter tuples return
`Uncovered_Construct`. Invalid handles or mismatched provenance return an
error. If the artifact is published, a longer tuple or a missing retained basic
`bool` returns `Published`; allocation failures propagate without publishing a split. The result
borrows no tree or checker storage: its types belong to the artifact and remain
valid for that artifact's lifetime. It does not guarantee that the artifact
passes publication validation. This is type-splitting only; it does not
validate whether the failure type is boolean or nil-able, prove assignment,
record evaluation, select a control-flow branch, or authorize lowering. The
caller must establish those obligations independently. No I/O is performed;
cancellation is between calls and results are deterministic for the same
artifact state.

`retained_initialize_universe` installs basic type entities, the untyped
boolean constants and nil, target OS/architecture/endian string constants and
their distinct, named integer-backed enum constants and members,
the default calling-convention constant and its named byte-backed enum,
the entry-point and RTTI-policy booleans, and the unqualified builtin procedure entities
into one empty universe scope of a writable checker artifact. The target must be
a valid explicit description; `ODIN_NO_ENTRY_POINT` and `ODIN_NO_RTTI` come
from the supplied options and default to false. Its optional
`Retained_Universe_Metadata` injects the selected compiler's bedrock flag:
when `bedrock_known` is true, `ODIN_BEDROCK` is the supplied untyped boolean;
otherwise the name is bound without a resolved value. `bedrock` cannot be true when
`bedrock_known` is false. The signed and unsigned 128-bit integer names,
including their endian variants, are installed only when bedrock is known
to be disabled; they are absent when it is enabled and unresolved when it is
unknown. The caller must establish the mode from the same
selected invocation. `nil_allocator_known` and `panic_allocator_known` likewise
independently inject `ODIN_DEFAULT_TO_NIL_ALLOCATOR` and
`ODIN_DEFAULT_TO_PANIC_ALLOCATOR` from the exact selected invocation, as
untyped booleans. An unknown flag leaves the name bound with an unresolved
value; setting its value true while marking it unknown is invalid. No mode is
inferred from the host or target. The metadata is copied for the call and no
input pointer is retained.
`build_mode: Retained_Build_Mode` selects the exact invocation's output mode.
`.Unknown` leaves the value unresolved; the other values install the
named integer-backed `Odin_Build_Mode_Type` enum and its selected member.
Invalid enum values are rejected before initialization.
`windows_subsystem: Retained_Windows_Subsystem` selects the exact invocation's
Windows subsystem. `.Unspecified` leaves both `ODIN_WINDOWS_SUBSYSTEM` and
`ODIN_WINDOWS_SUBSYSTEM_STRING` unresolved. `.Unknown`, `.Console` and `.Windows`
install the named integer-backed enum with all its members and the corresponding
untyped string. Invalid selections are rejected before mutation; the caller
supplies the effective reference selection, including the target-specific
default, rather than deriving it from the host.
`optimization: Retained_Optimization_Mode` supplies the exact selected
optimization level for `ODIN_OPTIMIZATION_MODE`. `.Unknown` leaves its value
unresolved; the other values install the named signed integer-backed
`Odin_Optimization_Mode` enum, including `None=-1`, and selected member.
Invalid enum values are rejected before mutation; the caller must supply the
effective mode for the invocation rather than infer it from the host.
`subtarget: Retained_Platform_Subtarget` and
`error_pos_style: Retained_Error_Pos_Style` select the exact invocation's
platform subtarget and diagnostic-position policy. `.Unknown` leaves the
corresponding `ODIN_PLATFORM_SUBTARGET` or `ODIN_ERROR_POS_STYLE` unresolved;
known values install their named integer-backed enum and selected member.
Invalid enum values are rejected before mutation. The caller must validate
that a selected subtarget is valid for the target; no host default is inferred.
The optional `flags: []Retained_Universe_Flag_Value` injects individually known
boolean policies for the exact invocation. Each flag may occur at most once;
invalid or duplicate flags are rejected before mutation. Omitted flag values remain
unresolved rather than being inferred. The supported `Retained_Universe_Flag`
values cover debug, disabled asserts, bounds/type-assert checks, CRT use,
separate modules, test command, foreign error procedures and valgrind support.
The same input supplies the selected compiler/target's
`__ODIN_LLVM_F16_SUPPORTED` capability, not a host-derived assumption.
Values are copied into checker-owned exact constants; the slice is borrowed for
the call only.
The optional `strings: []Retained_Universe_String_Value` individually supplies
the selected invocation's vendor, version, root, build project name,
microarchitecture and version hash. Each has a distinct
`Retained_Universe_String` name, may occur at most once and may contain an
empty value; invalid or duplicate names are rejected before mutation. Omitted
values remain unresolved. Values are untyped strings copied into checker-owned
storage; the input slice and its bytes are borrowed for the call only.
`minimum_os_known` and `compile_timestamp_known` independently inject
`minimum_os_version` and `compile_timestamp` as exact untyped signed
integers. The former is the selected reference's encoded minimum OS version;
the latter is its compile timestamp in nanoseconds since the Unix epoch.
Each value is supplied by the caller for the selected invocation, not read
from the host. Unknown values remain unresolved and must be zero; supplied
values accept the full signed 64-bit range and are copied into checker storage.
When `sanitizer_known` is true, `sanitizer_mask` supplies the exact selected
invocation's sanitizer bits: address 1, memory 2 and thread 4. Values outside
0..7, or a nonzero mask without known evidence, are rejected before mutation.
The installed `ODIN_SANITIZER_FLAGS` constant has the distinct named
`Odin_Sanitizer_Flags` bit-set type with explicit `u32` backing and
`Odin_Sanitizer_Flag` enum members Address=0, Memory=1 and Thread=2. The enum
and bit-set names are not unqualified universe bindings. With unknown evidence
the constant remains unresolved; no host or target default is inferred.
The enum values use the supplied
target, not the compiler host; their nominal type names are available for
diagnostic rendering but are not unqualified universe bindings. Input strings and options are
borrowed for the call, and exact strings
are copied into checker-owned storage. Basic aliases such as
`byte` retain the referenced type identity. `Builtin_Kind` supplies stable,
nonzero IDs for these procedures; `expand_to_tuple` and `expand_values` share
an ID. It borrows the checker and scope, and their owner must outlive all
returned handles. Names, types, exact boolean values and bindings are owned by
the artifact or checker. A second initialization, a populated universe or a
non-universe scope is rejected. Allocation failure may leave a recorded prefix;
the caller must discard the checker and artifact rather than retry. No I/O is
performed; cancellation is between calls, and results are deterministic.
Package-private `retained_universe_operand` accepts the result of ordinary
scope lookup and returns the resolved type, value mode, exact ID, or builtin ID
for an installed universe symbol. Symbols with unknown values and non-universe
symbols return `Unresolved`;
invalid handles fail. It allocates and retains nothing and does not attach
source provenance. Scope lookup, not the entity spelling, decides shadowing.

`retained_reference_universe_names(metadata: Retained_Universe_Metadata,
output: []string) -> (int, Error)` copies the implemented reference profile's
unqualified basic-type, compiler-builtin and compiler-constant names into
caller-owned slots, using only the selected bedrock mode in metadata. It does
not include implicit runtime declarations. An unknown bedrock mode returns
`Uncovered_Construct` without writing; a contradictory unknown/true mode is
invalid. A short buffer returns `Too_Small` and the required slot count
without writing. On success it returns the number of written names, in
deterministic order. Name strings are immutable static spellings; the output
slice is borrowed only during the call. It allocates nothing, performs no I/O,
and is cancellable between calls. The inventory includes expected names that
are not installed or whose values are not yet established. It is not proof of
initialized bindings, entity values, unique scopes or complete imports. The
caller must independently establish that this profile matches the selected
reference compiler and invocation, and that all bindings and values have been
established and remain unmodified.

`retained_initialize_intrinsics` installs builtin entities for the selected
reference's intrinsic procedures dispatched by `check_retained_builtin` in an
empty package scope whose parent is the initialized universe. Their distinct,
stable IDs are in `Builtin_Kind`.
The intrinsic inventory is a `Builtin_Kind`-indexed exhaustive array: every
kind is explicitly classified, and dispatched names are installed in stable
order. It also binds the selected reference's other intrinsic procedure names
with distinct stable IDs reserved for operations without a retained dispatcher.
Each ID is `0x8000_0000` plus its original catalog index; indices are never
reused. Adding a dispatcher replaces that name's reserved ID with its
`Builtin_Kind` ID without changing the others. Calling a reserved operation
fails closed as an uncovered construct. Known intrinsic type names
whose layouts have not been established are bound without a type and resolve
as uncovered, rather than as missing names. The checker owns the bindings and
the artifact owns the symbols. Invalid scopes,
a populated scope, and repeated initialization fail. A failure during
installation may leave a recorded prefix; the caller must discard the checker
and artifact rather than retry. They must
outlive the resulting handles. Calls are deterministic, perform no I/O, and
allow cancellation between calls.
The optional `Retained_Intrinsics_Metadata{target_known, description,
atomic_memory_order_known, fast_math_known, c_va_list_fields}` supplies the same validated target used to
initialize the universe. The caller sets `atomic_memory_order_known` only after
establishing that the selected reference's atomic enum matches the verified
member layout below. When that fact and the target are known,
initialization also creates the reference's integer-backed nominal
`Atomic_Memory_Order` type and its `Relaxed`, `Consume`, `Acquire`, `Release`,
`Acq_Rel` and `Seq_Cst` members, with respective values 0 through 5, in the
intrinsics package. Unknown layout or target leaves its type unresolved; a known
layout without a target, or an invalid known target, is rejected before mutation.
The caller sets `fast_math_known` only after establishing that the selected
reference has the verified `Fast_Math_Flag` and `Fast_Math_Flags` profile:
a nominal `u8`-backed enum with members `Allow_Reassoc`, `No_NaNs`,
`No_Infs`, `No_Signed_Zeros`, `Allow_Reciprocal`, `Allow_Contract`, and
`Approx_Func` at values 0 through 6, and a distinct enum-element bit set
with explicit `u32` backing. With this attestation initialization installs
both package type entities; without it their types remain unresolved. A known profile
without a target is rejected before mutation. Selector operand lookup validates
each type entity's scope, kind, type and unique package spelling. The
description is borrowed only for the call. The name inventory matches the
selected reference profile; this does not establish missing names for a
different reference compiler or invocation.
An explicitly supplied nonempty `c_va_list_fields` slice attests the selected
reference's ordered ABI field names and target basic kinds. The checker copies
those names into an artifact-owned nominal struct and binds it as `c_va_list`;
its extent is determined by the injected target. A nil slice leaves the type
unresolved. Empty explicit slices or field names, repeated nonblank names,
invalid field layouts, or a supplied profile without a known target are rejected
before mutation. The fields and their strings are borrowed only during
initialization; the caller must independently verify them against the selected
reference and target.

`retained_intrinsics_atomic_memory_order(checker) -> (Symbol_ID, Type_ID, Error)`
returns that single initialized package entity and its nominal type, or
`Unresolved` if it was not initialized. It validates the entity's scope,
kind, type and unique package spelling; invalidated state returns
`Invalid_Value`. It allocates and retains nothing. The handles are owned by the
checker artifact and remain valid only while that initialized entity and its
enum members remain unmodified. Callers must not use a separately manufactured
nominal type as a substitute.

Package-private `retained_intrinsics_operand` accepts an intrinsic symbol and
returns its builtin or initialized atomic-order type operand without provenance;
an unregistered symbol returns `Unresolved`. It allocates and retains nothing.
Selectors must look up direct
package members rather than fall back to enclosing scopes.

The package-private `retained_decl_config` checks a direct `#config` call. It
evaluates the default without a contextual type before applying an override.
It supports untyped boolean overrides (`t`, `true`, `f`, `false`, ignoring
ASCII case), decimal-digit integer overrides with an optional leading minus, and
nonnumeric string overrides with the reference's optional single-quote stripping. Other
numeric-looking overrides, malformed arguments and defaults without sufficient
checked value evidence return `Uncovered_Construct`. Checked nonconstant value
defaults produce the reference error at the unparenthesized default, before
consulting any override; a missing sink fails closed.
Malformed names are rejected before evaluating the default if their reference
syntax description is known; other forms fail closed. Parentheses are
transparent and `context`/`typeid` are not identifier names for this grammar.
The result and any exact
override are checker-owned; input strings and syntax are borrowed only for the
call. Definitions must have valid unique names and nonempty raw values as
validated by the caller. `retained_definition_used` queries whether a zero-based definition index
was matched by a successfully evaluated call. It allocates nothing and reports
an invalid checker or negative index as `Invalid_Value`. The caller must pass
the same definition values in the same order throughout a checker run, and
must use the recorded indices when reporting unused definitions after checking;
the checker retains indices, not option storage. Errors and uncovered calls do
not mark their own definition as used.

`artifact_record_retention_root` and `artifact_record_retention_dependency`
append explicit liveness evidence to a writable artifact. A root names exactly
one artifact-scoped symbol or reflection type and an explicit reason: entry,
export, initialization, finalization, foreign interface, runtime support,
reflection, address escape, or an explicit `require`. A dependency names its owning symbol and exactly
one target: a symbol for an ordinary reference or runtime-support call, or a
type for type-information use. Cycles and self-edges are valid. The producer
must establish the actual root or dependency, including reference-required
type normalization and any target/runtime policy; these procedures never infer
it from spelling. Spans are source byte ranges with ordered endpoints; an
all-zero span is allowed for implicit evidence. IDs must already exist in this
artifact. Equivalent complete records, including provenance, are idempotent;
otherwise records retain insertion order. Invalid IDs, kinds, shapes, or spans
fail without an append. The artifact allocator owns the records, and allocation
failure leaves the prior prefix intact. The four `retention_*_count` and
`retention_*_at` queries return counts and copies, never mutable storage; indices
are zero-based and invalid indices return `Invalid_Value`. Queries are usable
before publication but may then describe only a prefix. Publication revalidates
all records and seals them, while `fork_artifact` copies them into independent
storage. The operations are deterministic for the same ordered calls, perform
no I/O, and allow cancellation between calls. These records alone neither
establish complete checking nor authorize removal; lowering and liveness need
the published complete graph, effects, and checking obligations.

`retained_register_declaration` records a collected constant or procedure
symbol, declaring file scope, file ID, declaration node ID and value ordinal
in checker-owned storage. The scope must be the declaring file scope and the
symbol must belong to that file or its parent package. Identical registration
is idempotent; conflicting or invalid records fail without a new binding.
Allocation uses the checker allocator. The checker holds no tree or snapshot
pointer in the record.
Procedure declarations resolve their checked signature separately from their
body; this does not establish body, effects or complete declaration checking.
`retained_register_entity_declaration(checker, file_scope, declaration) -> Error`
accepts the same records and additionally accepts package/file variables and
unresolved syntactic type-name symbols collected from foreign declarations. The
caller must supply the actual collected declaration and its declaring file
scope, after collecting its binding; this records identity, not proof that its
initializer or other obligations have been checked. The original symbol kind
is retained so a variable changed into another kind, or vice versa, fails
closed. Ownership, lifetime, idempotency, allocation, failure, determinism and
cancellation match `retained_register_declaration`.
`retained_register_lexical_declaration` instead requires a constant symbol in a
procedure, block, or nested scope descending from that file scope. It records
the lexical scope separately from the file scope and accepts the owning retained
procedure signature as an artifact-scoped `Type_ID`. A nonzero signature must
be a retained procedure type; the caller must supply the actual innermost
declaring procedure, not the use site's. Zero means the signature is unknown:
resolution then reports uncovered, even if the use site has a signature. A
matching unresolved registration may replace zero with the known signature;
changing a known signature is invalid. The ownership and allocation behavior
otherwise matches file registration. Before checking a block's statements, its
owner must register and resolve the block's constants before inserting its
variables; constants and already declared variables in enclosing scopes retain
their normal visibility. Mutable initialization and usage tracking belong to
statement checking.

`retained_check_reserved_entry` checks one collected global symbol before its
declaration is resolved, using an explicitly supplied initial package scope.
It returns true after recording the reserved-entry error for a constant or
variable named `main` in that package or one of its file scopes, including
file-private declarations. The caller must not resolve that entity after the
error. This check is independent of the no-entry-point option. Procedures are
not validated by it, and other kinds named `main` return `Uncovered_Construct`;
the caller must report the affected symbol span and count. The caller supplies
diagnostic storage; a missing or exhausted sink fails without recording a
partial finding. No allocation or I/O occurs, no diagnostic is retained by the
checker, and calls are deterministic and cancellable between entities.

`retained_check_entry_signature` checks a fully resolved procedure entity and
its supplied signature, which the caller must establish belongs to that
entity. The caller supplies the declaration node, diagnostic sink, scratch
allocator, no-entry-point option, and explicit runtime-package and bedrock
booleans. A package or file scope `main` in any non-runtime package must have
no parameters or results and the default calling convention; bedrock also
accepts `contextless`. Shape errors take precedence over convention errors.
Errors append one point diagnostic at the name and return false without a
tool error. No-entry-point, runtime-package, and non-`main` procedures return
true without a finding. Diagnostic signature rendering supports basic
parameter and result types, up to 32 of each, with ordinary parameter policy;
other signatures and local `main` procedures return `Uncovered_Construct`
and record the input node in the report. An absent diagnostic sink for an
error also fails uncovered. The call borrows all inputs for its duration,
copies diagnostic text into the caller's sink, uses only caller scratch,
does no I/O, and is deterministic; cancellation is between calls. Allocation,
invalid handles, and capacity failures are returned and do not record a
partial diagnostic.

`retained_register_lexical_operand` records a named variable symbol, its
already assigned artifact-owned type, and its addressing mode in checker-owned
storage. The symbol must belong to a procedure, block, or nested scope; mode
is `Variable` for mutable locals and `Value` for ordinary input parameters
or immutable loop bindings.
The caller must check a local's initializer before inserting and registering
its symbol, register parameters only in their actual procedure body, and
register loop bindings only after checking the iterable and before the body.
Registration is idempotent for the same symbol, type and mode; conflicting
registration fails. `retained_lexical_operand` requires the use scope and
returns the binding only when ordinary scope lookup selects that exact symbol,
including shadowing and nested-procedure visibility. It returns `Unresolved`
for absent or inaccessible bindings; use sites must not treat that as a checked
value. Mutation of a registered symbol's type fails closed. Returned operands
carry the type, mode and symbol, but no source provenance; callers supply the
use-site provenance. These operations do not record uses or implement
parameter-specific assignment/address diagnostics. Consumers must leave those
operations uncovered until their diagnostics are checked. Storage is owned
until checker destruction, uses the checker allocator, and borrows no source
or caller buffers. Calls require exclusive checker access, perform no I/O,
are deterministic, and allow cancellation between calls; allocation failures
and invalid handles are returned separately.

`retained_register_resolved_entity(checker, symbol, mode) -> Error` registers
an already checked package- or file-scope variable or non-polymorphic
procedure. The declaration owner must establish that the symbol denotes the
actual declaration, its type and addressing mode are final, and all entity
attributes and use-site policies relevant to an ordinary reference and call
are checked or absent. In particular, it must not register an entity requiring
unrepresented feature, deprecation, availability, overload or call policy.
It must separately check the declaration, initialization, procedure body,
usage, effects, and graph obligations; this registry proves none of them.
Procedures have `Value` mode and a retained procedure type; variables have
`Value` or `Variable` mode. Symbols must have a nonblank name and nonzero
artifact-owned type. Registration requires a writable artifact, is idempotent
for an identical binding, and rejects conflicting registrations. The checker
owns the binding and allocates through its allocator; allocation failure
preserves the prior prefix. Changing a registered symbol's kind or type makes
later expression lookup fail with `Invalid_Value`. All inputs are borrowed,
no source storage is retained, no I/O is performed, results are deterministic
and cancellation is between calls. Unregistered entities still fail closed.
Ordinary identifier lookup and direct exported package-member lookup use
these bindings with use-site provenance and record reference dependencies
when an owner is supplied; scope shadowing and private-member checks still
precede registration lookup.

`retained_resolve_declaration` resolves a registered constant or procedure on demand. The
input's `declaration_files` slice maps file IDs to live trees, snapshots, file
scopes and readers. Those inputs, reader contexts, options, diagnostic sink and
scratch allocator are borrowed through the entire nested call; the caller owns
them and must keep them immutable except for the sink and scratch allocations.
A direct package procedure with a proven signature returns a value operand
associated with its procedure-expression node and stores the signature on its
symbol. The caller must separately schedule and check that body, along with
attributes, effects and all other declaration obligations. An emitted signature
diagnostic records an invalid operand rather than a callable type. Repeated
resolution uses the same artifact-owned signature. Existing assigned types must
match the prepared signature. Unproven procedure forms fail closed.
An unattributed package/file constant whose checked initializer resolves to a
proven concrete procedure value aliases that procedure, including through
transparent parentheses and selected conditional expressions. The alias keeps
the original procedure symbol and signature on its operand, records ordinary
dependency edges, and therefore retains the original call policies and
defaults; it does not schedule another body. A changed target kind or type
invalidates a cached alias. Attributed aliases, typed aliases and unproven
procedure values remain uncovered.
An unattributed, untyped package/file constant may also alias a procedure
whose generic header has been proven, including another such alias and
transparent parentheses around a direct or exported package reference.
`Addressing_Mode.Generic_Procedure` carries the original procedure symbol and
zero type, exact value and builtin ID; it does not represent a concrete
procedure value, instantiate a signature or schedule a body. Ordinary
expression uses of that operand remain uncovered. Cached aliases reject a
changed target kind or type.
An unattributed, untyped package/file constant may alias a resolved import,
including another such alias and transparent parentheses. Its
`Addressing_Mode.Import_Name` operand retains the original import symbol; it
does not represent a runtime value. Identifier lookup still reports the
reference's bare-import error outside alias initialization and direct package
selection. Direct selection through an alias resolves in the original import's
target scope. An imported package member that resolves to an import alias
remains uncovered rather than being treated as an exported value. Aliases do
not prove unused-import, attribute, body, or complete graph obligations.
An unattributed untyped package/file or lexical constant whose checked initializer denotes
a builtin similarly preserves its stable builtin ID and uses the alias symbol
for source-name-sensitive call checks. Reserved builtin IDs remain uncovered
when called unless their dispatcher is represented; resolving an alias does not
establish that a builtin call is supported.
An untyped package/file enum declaration resolves to a
nominal type operand and promotes its existing constant symbol to a type-name.
Its reserved identity is private until all fields succeed, and is reused for
retries after uncovered or resource failures. Named member operands retain
that nominal identity, including through forward expression references.
Represented `private` visibility and selected file-level conditional declarations
are accepted after their collected scope is verified. Incomplete enum fields,
local enums and other attributes remain uncovered. A single-name package/file
declaration whose checked initializer produces a type operand becomes a
transparent type alias even when that operand has no symbol. Aliasing `any` or
`typeid` records the reference diagnostic at the initializer with outer
parentheses removed, and leaves the declaration failed rather than binding a
type. Without a diagnostic sink, these aliases remain uncovered. Unattributed
declarations and selected file-level conditional
declarations are accepted; a represented `private` attribute is accepted
only when its collected visibility and scope agree. Other attributes and
unproven selection or visibility remain uncovered. A registered forward alias may recursively resolve another
registered identifier declaration; cycle and stable-binding requirements are
the same as for constants. The checked alias retains the underlying type
identity and is marked as an alias for type-name rendering. A type-syntax
identifier can resolve an unresolved registered declaration on demand; only a
resolved type operand is usable outside type construction. While constructing
types, an indirect declaration path may use an in-progress named struct's,
union's or procedure type's
reserved identity, including through other declarations. A constructed
transparent alias encountered again on a proven indirect path may construct a
provisional type from an already reserved named identity and the checker's
copied, already evaluated type-constructor continuation. This does not
re-evaluate type expressions or publish the resolving declaration. Unproven
paths and continuations that cannot be completed without further checking stay
uncovered. Continuations are checker-owned, copied by generic trials, and
discarded when the nested declaration returns.
A constructed
declaration depending on an incomplete identity is not bound as a type name or
returned to ordinary callers until its complete type graph is proven. Such
declarations retain their constructed identities across retries; unresolved
dependencies remain uncovered and never become valid merely because another
declaration constructed a type that refers to them. Single-name package/file
type constructors, including declarations from selected file-scope conditional
branches and represented, scope-verified `private` attributes, also resolve
through the type checker. Struct, union, procedure,
bit-field and explicit `distinct` definitions receive fresh nominal identities;
other constructors are transparent aliases. A diagnostic emitted while
resolving the constructor marks its declaration failed without publishing
the recovered type as a valid declaration. A named struct can refer to its
own reserved identity through a pointer, multi-pointer, slice, dynamic array,
procedure signature or map value. The same indirect constructors can connect
mutually recursive named structs, unions and procedure types across declarations,
including paths with inline struct or fixed-array edges. Named procedure types
may also refer to themselves in their own signatures. Unions may refer to
themselves through an indirect variant. Reservations are used only for construction
until the complete graph is proven. Represented inline struct, union and fixed-array self-cycles
are diagnosed as described above when their other variant obligations are proven.
A repeated direct union variant with an invalid self-reference is omitted from
variant uniqueness checks so each invalid use is reported; nested variants still
require ordinary uniqueness proof and remain uncovered when it fails.
For proven duplicate union variants, type checking reports the reference's
rendered type and previous source location, skips the duplicate, and continues
checking subsequent variants. Previous locations follow the reference's
variant-index rule even when earlier duplicates were skipped. An absent sink,
an unproven type or an unrenderable spelling remains uncovered.
Bit-set intervals accept transparent parentheses around their range. A proven
reversed integer interval reports both exact bounds at the original interval
span and does not check the backing type; a missing sink leaves it uncovered.
An explicit proven integer or integer-array backing rejects a negative lower
bound at the interval span, after validating that backing's type.
Proven non-enum bit-set element types are rejected at the element span before
checking an explicit backing; incomplete element types remain uncovered.
An enum bit set with explicit backing rejects an invalid backing first, or a
negative enum minimum at the element span with the enum's rendered type.
Unbacked ranges and enum sets with negative minima, more than 128 bits, and a
required-bit count representable in signed 64 bits report that count at the
original element span; larger unsupported counts remain uncovered.
A proven direct cycle through named declarations records its header, both
type-path entries per declaration, closing entry and invalid type use in
reference emission order. Overlapping paths are recorded separately and their
connected findings are emitted in discovery order; publication sorts and
merges them. Declarations with unproven independent obligations remain uncovered.
Cycle findings are emitted at the recursive use, including interleaved direct
and mutual cycles. Previously recorded findings are replayed when a retry
reuses an incomplete dependent type, preserving their discovery order.
Duplicate variants can use a constructed named participant in a recorded cycle,
including through fixed arrays, solely to report the source-spelled type; this
does not publish the incomplete type or establish its validity.
For duplicate diagnosis, composite fixed-array and struct variants may also
contain the current cycle's invalid recovery type, provided every other field
is proven; this recovery never makes the composite type valid.
Matrix types reject proven nonnumeric element types at the column expression,
even when dimensions also have errors; row/column directives preserve recovery.
SOA arrays, slices and dynamic arrays diagnose proven element types other than
structures and arrays of at most four elements before requiring runtime metadata.
An SOA aggregate may itself be the element of an SOA aggregate; field types
and target-dependent layout are constructed recursively from the inner type.
SIMD count and element diagnostics use the underlying array syntax through
transparent parentheses, retaining the original count or element source span.
An inline self-cycle uses an invalid recovery type immediately, so array
variants containing it can still be compared and duplicate variants report the
reference spelling and previous location after the corresponding cycle events.
Cycle evidence is owned by the checker, retained across retries and
released with it; a missing sink leaves the cycle uncovered, and exhausted sink
storage restores the diagnostic prefix before retry. A diagnostic limit retains
the emitted prefix. Constructed types also require a proven target-specific
extent before promotion. Other recursive type references remain uncovered.
Type resolution does not establish
that the complete graph or procedure bodies were checked or that the artifact
can be published.
The resolver checks in the declaring file or lexical scope and with that file's
readers, not the use site's. It restores the lexical declaration's procedure
signature and clears it for file/package declarations. It resets the separately
supplied context-availability state to `Unknown` for every declaration replay;
the reference independently establishes declaration scope context, which may
differ from that of the caller. Declarations with one initializer per name whose expression
produces a constant resolve to a type and checker-owned exact value. An explicit
type is resolved in the declaring scope and passed to the assignment checker;
supported typed basic conversions retain the declared type and converted exact
value. A proven fixed-array or SIMD constant may broadcast a basic scalar
initializer assignable to its element; untyped constants first convert to the
innermost element, and its checker-owned exact scalar represents the repeated
value under the declared aggregate type. Other broadcast forms remain uncovered.
Repeated successful calls reuse the same result. Integer overflow for an
untyped integer or rune assigned to a basic integer type records the reference-
shaped error when its initializer is a literal or a unary expression over a
literal or identifier, optionally nested in parentheses. A bare identifier is
uncovered because the reference also emits an assignment error. The resolver
returns an invalid operand. Its failed state is cached
without repeating the finding; calls without a diagnostic sink report
`Uncovered_Construct`. The caller must preserve the same logical diagnostic
collection, including recorded findings, throughout resolution on one checker.
Local cycles remain uncovered because their reference diagnostic ordering
differs. Package cycles through identifier initializers, optionally parenthesized, record the
cycle path and invalid-declaration findings for constants and cache invalid results. The
supported paths are untyped declarations, optionally ending in a typed
self-cycle; typed prefixes, multi-declaration typed cycles and other expressions
return `Uncovered_Construct`. The caller must initiate declaration resolution
in reference order and publish findings in reference order. Insufficient
diagnostic capacity rolls back the cycle's findings and failed states.
Other declaration forms, conversion failures, and missing file contexts return
`Uncovered_Construct` and are not cached as successful. Unregistered symbols
return `Unresolved`.
Resource and malformed-input failures remain separate. Allocation follows the
expression checker and artifact; errors may leave their valid prefixes intact.
Resolution may append diagnostics, but an uncovered result never authorizes
compilation. All resolution calls on the same checker must supply the same
target, option values, and immutable file contents and file-to-scope mappings;
name bindings reachable from resolved declarations must also remain unchanged.
The option buffers themselves need live only for each nested call. Conditional
collection that can change name bindings must isolate its resolution trials.
The checker
requires exclusive access, performs no I/O, and is
deterministic for identical supplied inputs; cancellation is between calls.

`retained_resolve_entity(input, symbol, report) -> (Retained_Operand, Error)`
returns the initialized intrinsic atomic-order type operand for that exact
entity, dispatches registered constants and enums to `retained_resolve_declaration`,
and resolves a registered package/file variable on demand. The supported
variable is a declaration either directly in a file or collected from a selected
file-scope `when` by `retained_check_program`. Its attributes must be absent or
consist of represented `private`, `thread_local` and parameterless `rodata` forms. Collected privacy
and scope are verified. The thread-local attribute accepts no value or a
recognized literal model and requires no initializer; its declared model is
recorded with the symbol in checker-owned storage, copied into trial checkers
and removed by rollback. It is not an effective target/flag-specific storage
decision and does not authorize lowering. Without an initializer, each
name resolves to its explicitly declared, proven non-polymorphic type; a
direct or named empty union remains uncovered. With an initializer, the
declaration must have one name and one initializer. The initializer must check
as a single non-tuple value, and its inferred or explicitly declared variable
type must be proven. An explicit type is checked using the existing assignment
checker and remains the variable's type even when the initializer has another
assignable type. Untyped values must be defaulted or converted by that checker.
Multiple initialized names, other attributes, and unsupported conversions
fail closed. A `rodata` initializer must be a checked constant; nonconstant or
unproven initializers remain uncovered. A checked read-only global records static
and read-only storage and returns a variable operand without writable-origin
evidence; other variables retain writable-origin evidence. The exact initializer
value is not a variable constant. An already assigned
type or a changed symbol kind or resolved type fails closed. Package cycles
use the declaration resolver's state, ordering, rollback and sink requirements,
but variable entries do not receive constant-only invalid-declaration
findings. Identifier and exported package-member expressions apply ordinary
lookup and visibility before invoking this resolver and attach use-site
provenance and dependency evidence. Checking the initializer does not establish
complete declaration checking, lowering, initialization effects, procedure
bodies or permission to compile. The declaration resolution inputs, state,
ownership, stable-context requirements, allocation, errors and cancellation
described above apply equally here. Unregistered entities return `Unresolved`.

`retained_prepare_entity_procedure(input, symbol, report) -> (Type_ID,
syntax.Node_Ref, syntax.Node_Ref, Error)` locates the registered package
procedure in its declaring file and invokes `retained_prepare_procedure_signature`
with that file's scope, tree, snapshot and readers. On success it returns the
prepared signature and the real procedure-expression and body references.
The caller supplies the same stable declaration-file contexts as entity
resolution and must not fabricate the registration. Non-procedure symbols
return `Invalid_Kind`, unregistered procedures return `Unresolved`, and missing
contexts or unsupported procedure shapes fail closed. The supported signature
shapes and all signature, ownership, allocation and failure restrictions of
`retained_prepare_procedure_signature` apply. Preparation does not cache or
publish a checked entity, validate its body, check its effects, or authorize
calls or compilation. To check a body separately, the consumer may call
`retained_check_procedure_body` with the returned expression ID and the
matching file context and owner, subject to that operation's own restrictions.
The calls may allocate artifact types even on failure; inputs and node
references are borrowed and their trees and snapshots must remain live when
used. There is no I/O, and cancellation is between calls.

`Retained_Check_Input.runtime_scope` is the package scope explicitly selected
by the driver for the loaded base runtime, or zero when that identity is not
available. It must remain consistent throughout nested checks and belong to the
same artifact. Package-private `retained_runtime_entity` maps a
`Retained_Runtime_Entity` identity to the matching direct declaration in that
scope, including the runtime `Source_Code_Location`, `Context`, `Allocator`, and `Allocator_Error` types, never an import, ancestor or
same-named package. The procedure identities include `cstring_len` and
`cstring16_len` for runtime C-string length dependencies, C-string conversion
helpers, inline and dynamic map lookup helpers, and `modti3`,
`divti3`, `umodti3`, and `udivti3` for wide-integer dependencies. Missing scope or
declaration returns `Unresolved`; duplicates and inappropriate kinds fail
closed. `retained_runtime_type` returns a resolved type-name symbol's existing
type; unresolved declaration types return `Unresolved`, not a guessed type.
These operations do not resolve declarations or validate a type's runtime
layout; the consumer must perform those checks and treat unavailable results as
uncovered. Both procedures borrow the checker, allocate and retain nothing,
perform no I/O, and are deterministic; cancellation is between calls.

Package-private `retained_type_info_representation(artifact, type, description)`
returns a `Retained_Type_Info_Representation` containing the runtime variant
declaration identity, size and alignment in bytes for a proven complete
retained type. Transparent aliases select their target's variant; a nominal type
selects `Type_Info_Named` and keeps its target-specific extent. The supplied
target description must pass `target.valid_description`. Invalid handles,
unsupported or incomplete types, target mismatch and layout failures report
errors. The result names a runtime declaration identity, not a resolved runtime
type or proof of RTTI initialization, typeid value, payload, dependency
retention or permission to lower. The query borrows the artifact for the call,
allocates and retains nothing, performs no I/O and is deterministic; cancellation
is between calls. Inputs must not mutate during the call.

`retained_check_missing_entry` performs only the missing-entry check for an
executable non-test command. The caller supplies the fully collected initial
package scope and the first token span of its first selected file; inactive
conditional declarations must not be collected there. It checks direct package
members rather than file-private or other-package names and honors
`no_entry_point`. A missing entry appends one error at the token's start to the
borrowed diagnostic sink. A present name is not proof of a valid procedure or
signature; those checks belong to declaration resolution. It rejects invalid
handles or a missing sink when a finding is required, and reserves one message
through the sink's optional growth allocator. With no available capacity or
allocator it returns `Exhausted`; allocation failures propagate without a
partial finding. The sink owns any allocated storage. Calls are deterministic
and cancellation is between calls.

Package-private retained basic constructors add typed `target.Basic_Kind` or
untyped-kind identities to a writable artifact, returning artifact-scoped
`Type_ID`s. `byte` and `u8` share an identity; other typed kinds and untyped
kinds remain distinct. Identity also recognizes equivalent legacy basic types.
`retained_basic_info` follows transparent aliases, returns a copy and rejects
non-basic and distinct types. Typed basic extents use the supplied target's
size and alignment in bytes; untyped basics have no extent. Constructors may
allocate from the artifact's allocator; allocation failure preserves its
recorded prefix. These calls borrow their inputs, are deterministic, and
permit cancellation between calls. Publication rejects retained basic types
before an older consumer can interpret them.

The package-private `retained_nilable` follows aliases and completed named or
distinct types. It reports true for raw pointers, `any`, `cstring`, `cstring16`,
`typeid`, pointers, multi-pointers, SOA pointers, slices, dynamic arrays, maps,
procedures, enums, bit sets, tagged and shared-nil unions, and slice or dynamic
SOA records. It reports false for no-nil unions, ordinary structs, fixed SOA
records, fixed and enumerated arrays, fixed-capacity dynamic arrays, matrices,
SIMD vectors, bit fields, tuples, and other represented basic value types.
Unresolved, invalid or polymorphic types return an error rather than a proof.
The query borrows the artifact for the call, allocates and retains nothing,
performs no I/O, is deterministic, and permits cancellation between calls.
Union variant validation and retained operand consumers use the same rule.

The retained type resolver constructs anonymous structs with ordered named
fields and optional `#packed`, `#raw_union`, `#align`, `#min_field_align`,
`#max_field_align`, `#field_align`, `#all_or_none`, and
`#simple` tags; packing and raw unions can be combined, but packing and
explicit or field alignment cannot, nor can raw unions and `#all_or_none`.
`#field_align` is the deprecated spelling of `#min_field_align`; parsing owns
its warning. Field alignments are integer constants, in bytes, subject to the
same positive-power-of-two and 2^27 limits as explicit aggregate alignment.
Each field's effective alignment is clamped by the minimum and maximum, and
the aggregate's natural alignment is clamped likewise; explicit `#align`
overrides the aggregate alignment. Invalid alignment combinations retain the
reference diagnostics, including a source-less min-greater-than-max finding
when no explicit `#align` exists. A
`#simple` struct is completed only when all fields are known to be nearly
simply comparable; unknown and ineligible fields remain uncovered. Its
metadata must be honored by comparison consumers, and `#all_or_none` by
compound-initialization consumers. An
explicit alignment must be a positive power of two no greater than 2^27,
obtained from an integer constant. Larger alignments are uncovered.
Separate retained structs compare structurally by
their field names, types, `using` and `#subtype` flags, packing, raw-union and `#all_or_none`
flags; `#simple` does not change type identity. Explicit and natural
alignment compare equal when their effective alignment is equal for the
selected target. Named wrappers retain nominal identity. Custom alignment
overrides the aggregate alignment without changing field placement.

The first retained struct or union with explicit or field alignment binds its artifact's type
identity to the supplied target layout, copied by value; subsequent explicit
aggregate alignments, retained struct resolutions, and target-explicit extent and
field-offset queries must use that same layout, or return `Invalid_Kind`. The constructor needs the fields'
natural layout to be available, otherwise retained resolution reports the
construct as uncovered. Forking the artifact preserves its bound layout.
Named and unnamed `using` fields promote members of structs, bit fields,
pointers to either, and fixed arrays of at most four elements. Array promotion supplies
the corresponding `x`/`r`, `y`/`g`, `z`/`b` and `w`/`a` element names.
Named and unnamed `#subtype` fields accept those same target kinds, including
one pointer indirection, and contribute subtype paths without promoting names.
Both flags may be present and remain distinct for structural identity.
Proven ineligible `#subtype` fields report the reference field diagnostic;
unproven targets and ineligible combined `using` fields remain uncovered.
Promotion collisions, incomplete types, other promotion targets, other
aggregate tags, prefixes, and other unnamed fields remain uncovered. Field
names, symbols, and decoded string-literal tags are artifact-owned. A tag on
a multi-name field applies to each field; absent and empty tags are identical.
Struct identity compares the decoded tag bytes.
Legacy publication rejects retained structs before older consumers interpret
their identity.

`retained_type_extent(artifact, type, description)` returns retained type size
and alignment in bytes, including nested aggregate field-alignment rules.
`retained_field_offset(artifact, struct_type, symbol, description)` returns a
direct retained-struct field offset in bytes. Both borrow the artifact for the
call, allocate and retain nothing, reject invalid handles, unsupported legacy
aggregate representations, cycles, overflow, and incompatible target layouts,
and are deterministic with cancellation between calls. Use these operations
for retained types; the legacy `type_extent` and `field_offset` do not interpret
retained field-alignment metadata. Raw-union field offsets are zero.

`retained_lookup_field(artifact, type, name, description, scratch)` resolves
one struct field or a field promoted through `using`. The type may be a struct
or a single pointer to one, with transparent and named wrappers. It returns a
`Retained_Field_Selection` containing the final artifact-scoped symbol and an
outermost-to-innermost path of artifact-scoped symbols, including that final
symbol. A step's `array_index` is -1 for a struct field; for a promoted array
alias it is the zero-based element index, and its symbol is an artifact-owned
synthetic variable of the element type. `offset` is a byte offset using the
explicit target; if any step crosses a pointer, `indirect` is true and `offset`
is zero. The caller owns `path`, allocated exactly with `scratch`, and must
delete it with that allocator. Inputs are borrowed for the call and artifacts
must remain alive while returned handles are used. Missing or blank names return
`Unresolved`; unsupported kinds, cyclic promotions and incompatible bound layouts
return `Invalid_Kind`. Invalid handles, unavailable layouts, overflow, invalid
allocators and allocation failure return the corresponding errors; failure
returns no owned path. Lookup is deterministic and cancellation is between
calls. Callers must use completed structs with collision-free promotion scopes.

The retained type resolver constructs anonymous unions from ordered variant
types, rejecting duplicate identities and distinct procedures with identical
underlying signatures as uncovered. Anonymous unions compare by
ordered variant identity, nil policy, and effective alignment; named wrappers remain nominal. Their
layout uses the supplied target's sizes and alignments, a tag sized and aligned
for the variants, and the reference's tagless representation for a single
pointer-like variant. An empty union has size zero and alignment one.
`retained_union_add` records a variant in an exclusive block scope;
`retained_union_type` completes the type with the ordinary, `#no_nil`, or
`#shared_nil` policy and an optional explicit alignment, after which that scope
cannot be extended by this API. Alignment is a positive power of two no greater
than 2^27; an empty union cannot have explicit alignment. The layout must be
available to compare explicit with natural alignment and to bind the artifact.
`#no_nil` requires at least two variants and `#shared_nil` requires every variant
to have a nil value. An invalid or not-yet-represented variant returns an error
and does not record a type. Both constructors borrow their inputs for the call,
allocate from the artifact, fail without recording the attempted item, are
deterministic, and permit cancellation between calls. Union polymorphic syntax
remains uncovered. Legacy publication rejects these retained
unions.

The retained procedure type constructors record ordered parameter and result
symbols in distinct, exclusive block scopes. `retained_proc_add` copies each
name, rejects duplicate nonblank names across both scopes, and records the
provided type and span; unnamed and blank entries may repeat. In the first
shared-name field, the reference applies only the first name's prefixes to all
names; prefixes attached to subsequent names are ignored, including on results.
Name diagnostics and symbol spans still use the underlying names. Its optional
`any_int` flag marks a parameter whose resolved type is a typed integer or
enum, including named wrappers and types inferred from checked defaults; it rejects other types and result fields
without recording a symbol. The stored `Symbol.any_int` is read by call
checking, but does not participate in procedure type identity.
For a resolved non-integer `#any_int` parameter with an exactly renderable
type and a diagnostic sink, the retained resolver records the reference error
at each full parameter name (or the first byte of an unnamed type) and continues
with an unmarked parameter for recovery. Without a sink or exact spelling it remains uncovered;
exhausted sinks preserve the recorded diagnostic prefix.
Applying `#c_vararg` to a non-variadic parameter reports the field at the
reference span; recovery drops the prefix and marks the signature unproven.
Without a diagnostic sink the resolver leaves the construct uncovered.
An Odin or contextless convention with a final `#c_vararg` parameter reports
the reference convention diagnostic and recovers an unproven signature.
A non-final `#c_vararg` parameter reports the reference position diagnostic
instead, and also recovers an unproven signature when following parameters
have checked defaults.
An explicit variadic default is diagnosed at the element type before the
default itself is checked. Checked recovery signatures remain unproven.
An untyped parameter or result declaration with a checked default infers its
type from that operand using the ordinary untyped defaults, and records the
same checked operand as its default without evaluating it twice. Explicitly
typed results use the same checked-default rules, except caller location is
not a result default. Inference from nil or
uninitialised values remains uncovered. Generic-call deduction with an inferred
parameter remains uncovered.
Blank named results are diagnosed before resolving their type; recovered
signatures are unproven, while blank input parameter names remain valid.
Optional-result tags with a result count other than two report the reference
count diagnostic before resolving the signature; recovered signatures are
unproven. This count check does not require the runtime allocator-error type.
For `#optional_ok` with two results, a non-boolean second result reports the
reference type diagnostic at the result name or unnamed field start; recovery
is unproven, and an unavailable sink leaves the signature uncovered.
For `#optional_allocator_error` with two results, a second result different
from the proven runtime allocator-error type reports the reference type
diagnostic at the signature; recovery is unproven. Missing runtime type
provenance or a missing sink leaves the signature uncovered.
Together the two optional tags report their reference conflict when the result
count is two; an invalid count takes precedence at the same signature location.
The boolean second-result rule still applies and recovery is unproven.
Target-incompatible written calling conventions report the reference
architecture diagnostic at the signature; it takes precedence over optional
tag diagnostics at the same location. Recovery remains unproven.
The same rule applies to a selected foreign-block default convention;
an explicitly written convention overrides that default.
`retained_proc_type` completes a signature with an optional diverging flag,
optional-result policy, and an already selected convention. A diverging
signature cannot have result symbols. Optional-result policies require exactly
two results: boolean policy requires a boolean second result; allocator-error
policy requires a caller-supplied runtime allocator-error type identical to the
second result and proven complete. Only the allocator-error policy accepts that supplied handle.
The resolver obtains it from `runtime_scope` and fails closed if unavailable.
Typed assignment and comparability fail closed if a signature's result scope
no longer matches its retained result type or violates its diverging or
optional-result count invariant, or if its variadic metadata no longer denotes
a slice parameter followed only by defaulted parameters, or a C-vararg is not
final or uses an invalid convention.
It normalizes the Odin default and the
C/cdecl, std/stdcall and fast/fastcall aliases; callers of the constructor
must validate target-specific conventions against the selected target first.
It accepts a variadic parameter represented as a slice, followed only by
parameters with retained checked defaults; the optional zero-based variadic
index is `-1` for non-variadic signatures. `#c_vararg` requires a variadic
final parameter and a non-Odin, non-contextless convention. Calls to signatures
with parameters following the variadic parameter remain uncovered. Identity compares the
variadic, C-vararg, diverging, and optional-result flags, calling convention and ordered parameter and result
types, not names,
without the legacy 32-entry limit; retained shape matching also has no such
limit. Calls borrow inputs for the call, allocate from the artifact allocator,
fail without recording the attempted item, are deterministic, and permit
cancellation between calls. Legacy publication rejects retained procedures.

The package-private `retained_type_unique_tuples_equal(artifact, left, right)`
compares complete retained types with ordinary semantic identity and additionally
compares parameter, result, and tuple names recursively through represented
type constructors. Blank parameter names and unnamed parameters compare alike;
distinct named identities remain nominal. This is the identity needed when
reusing a generic procedure's final substituted signature, not ordinary
assignment identity or a substitute for separately comparing converted constant
arguments. It returns `Uncovered_Construct` when type completeness, variable-only
tuple contents, or bounded recursive traversal cannot be proven, including
legacy procedure signatures whose constant parameter values are not retained.
Invalid handles and encountered dangling name storage report errors. The query borrows the
artifact only for the call, allocates nothing, does not mutate it, and requires
that its type and scope data remain unchanged during the call. It is
deterministic and cancellation is between calls.

`retained_typeid_bind_name(artifact, type, canonical_name)` attaches a copied
canonical entity name to one nominal type; the caller must supply the exact
reference-canonical package, lexical, file and specialization provenance for the
selected build. Repeating the same binding is harmless; a conflicting binding
fails. `retained_typeid_value(artifact, type, encoding, webkit, scratch)` computes
the numeric typeid from complete retained type data, an explicitly attested
encoding, and an explicit WebKit switch workaround flag. The only supported
`Retained_Typeid_Encoding` is `Canonical_SipHash24`, the pinned reference's
canonicalization and hash rules including its fixed hash parameters; callers
must establish that the selected compiler uses those same rules. `Unknown` or
any other encoding fails closed.
It borrows the artifact for the call,
allocates canonicalization scratch from the supplied allocator, and retains no
scratch or cache. It fails closed for missing name provenance or unrepresented
canonical type facts; it does not prove runtime initialization or authorize
reflection lowering. Both operations are package-private and deterministic;
cancellation is between calls. Name bindings allocate in the artifact pool and
therefore invalidate previously borrowed pool views.
`retained_typeid_bind_package_declaration` derives that provenance from the
selected snapshot's package clause and a symbol from the same package/file
scope and file. Private declarations also require `typeid_source_paths_proven`
and an unambiguous corresponding `source_location_files` entry; the caller
must attest that this entry is the exact reference compiler's original full
source path, not a remapped diagnostic path. Its basename is retained as part
of the private canonical name. Without this evidence it returns false. It
borrows the input tree, snapshot and paths only for the call; lexical
declarations need separate provenance. Named enum resolution binds
that package provenance for both direct and transparently wrapped declarations
when the evidence is present during resolution; a later lookup of an already
resolved declaration does not retry the binding.
Completed generic record instances also bind it from their checked, ordered
parameter names and arguments when those arguments have proven canonical type
names or exact integer values; incomplete type arguments do not acquire a name.

The package-private `retained_proc_set_target_features(artifact, procedure,
required, enabled)` records the exact decoded comma-separated attribute text
for one direct retained procedure type owned exclusively by its declaration;
the caller must record it before that type is used for call or overload checks.
At most one string may be nonempty; two empty strings record nothing if no
value was recorded. Repeating the same value is idempotent and a conflicting
second value fails. Inputs are
borrowed for the call and copied into the writable artifact; allocation or size
failure records no value. An invalid handle returns `Invalid_Type`; a wrapper,
non-procedure, or legacy procedure returns `Invalid_Kind`; simultaneous
nonempty strings or conflicting values return `Invalid_Value`. Published
artifacts reject mutation. The setter is deterministic and permits
cancellation between calls. Attribute validation, target selection, strict-mode
rewriting, disabled entities, and diagnostics remain with the declaration
checker. The feature strings do not alter procedure type identity, although
they may affect call and overload checking.

`retained_proc_target_features(artifact, procedure, required_out, enabled_out)`
copies both strings into caller-owned byte buffers for a retained procedure or
its transparent/named wrapper. It returns both required byte lengths and
`Too_Small` without writing if either buffer is too short; absent metadata
returns two zero lengths. Output buffers must not alias artifact storage. A
fork owns independent copies; handles are scoped to their respective artifacts.
Invalid handles and non-retained procedures return errors, as do corrupt stored
references. The query allocates and retains nothing, is deterministic, and permits
cancellation between calls. These calls do not authorize lowering.

The retained type resolver handles ordinary parameter and result declarations,
including multiple names and shorthand single results. Earlier parameter names
are in scope for subsequent parameter and result type expressions. Explicit
conventions use the text reader when their literal requires decoding. The
selected target controls `system` and the architecture restrictions for
stdcall, fastcall, win64 and sysv; invalid target/convention combinations remain
uncovered. Bare procedures outside foreign syntax use the Odin default.
The resolver records a lone `#any_int` parameter prefix for integer and enum
parameters; it diagnoses represented non-integer types as described above.
Combinations with other prefixes remain uncovered. Procedure literals defer
concrete parameter checking to that resolver, while polymorphic parameter
forms without a proven concrete integer type remain uncovered. For an explicitly typed
parameter, the resolver checks its default expression with the declared type
as a hint and accepts a proven, representable integer, boolean, or string
constant, a checked exact compound constant, untyped `nil` assignable to a
type supported by both retained and artifact nilability checks, or a checked runtime operand assignable to
the parameter type. It records the typed constant, nil marker, or a zero-valued
runtime marker and original spelling in the artifact, and a separate checker-owned
proof tied to the exact symbol, type and default kind.
A compound default records its checker-scoped exact handle and a zero artifact
constant marker; its elements stay in checker-owned storage. Other proofs contain
artifact-scoped handles. Proofs last as long as the checker, copy independently
into trials and roll back with their values; neither the borrowed tree nor snapshot
is retained. Other default values,
polymorphic parameters and other procedure flags remain uncovered. `procedure_variadic`
returns copied `Procedure_Variadic` information for a retained procedure or
transparent/named wrapper: its zero-based index is `-1` when non-variadic.
Call consumers must distinguish variadic and C-vararg signatures from fixed
signatures; this query allocates and retains nothing.
The resolver records `-> !` as a diverging signature with no result values.
`retained_proc_diverges(artifact, type)` returns the recorded flag for a retained
procedure or named/alias wrapper; invalid handles or non-retained procedures
return an error. This query borrows without retaining or modifying the artifact,
allocates nothing, and is deterministic, with cancellation between calls. It
does not establish that an expression invokes the procedure: control-flow
consumers must separately prove a call before treating it as terminating.
`retained_proc_is_optional` has the same borrowing, error, and determinism
contract and returns the shared identity flag for `#optional_ok` and
`#optional_allocator_error`; callers obtain the second result type from the
procedure's result tuple. Procedure checking tags can accompany those tags;
other unrecognized combinations remain uncovered.

`Retained_Check_Input.foreign_syntax` is supplied by the declaration owner for
syntax parsed in a foreign block. Its omitted procedure conventions default to
C. For a foreign procedure declaration, `foreign_proc_declaration` identifies
that declaration's `Procedure_Type` node in the input tree, and
`foreign_default_convention` is the decoded block attribute or empty for C.
That attribute applies to the identified procedure, not nested procedure types
or foreign variables; explicit syntax takes precedence. The caller validates
the foreign block and attribute, supplies these fields for the appropriate
tree only, and clears them for unrelated declarations. A nonzero declaration
node requires foreign syntax, and a nonempty default requires that node. The
string is borrowed only for the call. Foreign collection must provide this
provenance; it is not inferred from source names.

The package-private retained enum constructors use an initially empty,
exclusive block scope and an explicitly supplied target description.
`retained_enum_type` accepts a typed integer base other than a 128-bit integer
or another enum, including a distinct integer base. `retained_enum_add` takes
an ordered name, exact numeric value, source span and an `implicit` flag.
The value type is either zero for the anonymous enum or a completed named
wrapper around that enum. It checks explicit values against the base; implicit
nonnegative integer values use the reference's full unsigned base-width limit,
including for signed bases. A blank name advances the source index and last
value but creates no member. Other names must be unique. Each addition copies
its name and canonical value to the artifact and uses caller scratch only for
the call. The base width from the supplied description must match the one
used at construction. Failed additions do not record a member or advance the
index. `retained_enum_finish` closes the sequence; anonymous enum identity
compares base, ordered names and values, and raw minimum/maximum source indices.
Named wrappers remain nominal. `retained_enum_member` resolves only a direct
member of the completed enum through an enum or named wrapper, without falling
back to enclosing scopes. `retained_enum_member_exact` accepts either form and copies an enum
member's value into checker-owned exact storage on first lookup and returns a
stable checker-scoped ID thereafter. A member must belong to that enum. Calls
are deterministic, permit cancellation between calls, and report allocation
failure instead of retaining borrowed source or scratch storage.

`retained_enum_bit_set` constructs an enum-element bit set from a completed
retained enum, retaining its named element identity and optional integer or
integer-array backing. It uses the target description for backing extent,
forces the lower bound to zero for a positive enum range when backing is
explicit, and rejects negative lower bounds with explicit backing. Enum bounds
must fit signed 64-bit values. The unbacked maximum width is 128 bits; explicit
backing must cover the range. Inputs and scratch are borrowed for the call;
the artifact owns the result and failures leave no bit-set type appended. Both
enum and bit-set constructions reject legacy publication until its consumers
support these representations. They do not resolve type syntax, evaluate
expressions, report source diagnostics, or establish complete checking.

`Type_Kind.Bit_Field` denotes a retained bit-field type. The package-private
`retained_bit_field_type` constructs one from an integer or integer-array
backing, ordered field names, types, positive bit widths, source spans, an
explicit target description, and optionally one decoded tag per field. Field
types are typed integers, booleans or
enums no wider than eight bytes; each width is at most 64 bits and must fit
its field type, and total widths must fit the backing. Named nonblank fields
must be unique. Multibyte endian varieties must satisfy the reference's
backing and field-consistency rules. Anonymous identity compares backing,
ordered names, types, widths and bit offsets; named wrappers remain nominal.
Extent is the backing extent. The first successful construction binds the
artifact to the supplied target layout, preserved by forks; incompatible
layouts fail closed. Field names, tags and symbols are copied into artifact
storage. Input names and tags must not overlap the artifact's text pool. The constructor borrows
inputs only during the call, uses the artifact allocator, and records no type
on validation or allocation failure. `retained_bit_field_member` accepts the
type or a named wrapper and its field symbol, and returns the zero-based bit
offset within the backing and width, or an error. It allocates and retains
nothing. Calls are deterministic and cancellation is between calls. Legacy
publication and legacy consumers reject this type.

The retained type resolver accepts bit-field syntax with a supported backing,
field types resolved by the general type resolver, constant widths and optional
decoded string tags. The field type must satisfy the constructor's scalar rules,
including for anonymous enum types. Tags do
not affect bit-field type identity and are accessible through
`retained_field_tag` using the selected field symbol. Each earlier field shadows
enclosing names while checking later fields. Unsupported type forms, invalid
widths, and bare bitwise-or width expressions remain uncovered.
`retained_lookup_field` returns a positive `bit_width` for a bit-field member
and its zero-based `bit_offset` relative to the backing. Its `offset` is the
byte offset of the containing bit field, not the member. For other selections
both bit values are zero. Through a pointer, `indirect` is true and `offset`
is zero; the bit metadata still identifies the field within its backing.
Callers must not use a bit-field selection's `offset` as the result of
`offset_of`. The path is scratch-allocated and caller-owned as for other fields.

The retained type resolver accepts anonymous enum syntax with an optional integer
base and ordered fields, and enum-element bit sets with optional backing. It
resolves the base before the fields and checks explicit field values with the
expression dispatcher; implicit values start at zero and follow the previous
value, including blanks. Earlier fields shadow enclosing names while checking
later values. Unsupported expressions and invalid enum or bit-set operands
are uncovered rather than accepted.

For a named enum declaration, `Retained_Check_Input.named_enum_owner` and
`named_enum_root` are either both zero or respectively an unbound reserved
named type in the checker artifact and the exact `Enum_Type` node in the input
tree. The declaration owner reserves the handle and clears both fields for
unrelated work. Only a type-resolution call whose input node is that exact
root may complete the owner; traversing the enum from an enclosing type leaves
it unbound. On successful resolution of that exact enum, the resolver
atomically completes the named wrapper and retargets all enum-owned constants
and member symbols, including blank values, to it; the returned type is the
anonymous enum type (the named wrapper's base) and the caller must not complete
the wrapper again. Nested or other
enum nodes do not consume the pair. Failure before completion leaves the owner
unbound, including on retries; partially built anonymous types remain
artifact-owned. No callback observes a completed wrapper during field checking.
The pair is borrowed for the call, retains no syntax storage, and must not be
reused after successful completion. Invalid pairs are rejected.

`retained_range_bit_set` constructs a bit set with a typed integer or rune
element, inclusive signed 64-bit bounds and optional integer or integer-array
backing. The only inverted bounds allowed describe an empty range. Identity
includes the element, original inclusive bounds and backing; extent uses the
selected target, including the backing when present. Without a backing, the
range may contain at most 128 elements. A backing forbids negative lower bounds
and must have at least as many bits as the range contains. The constructor borrows
the artifact exclusively, uses its allocator, and records no type on failure.
The resolver checks constant range bounds of the same integer or rune type,
defaults untyped operands, and normalizes exclusive upper bounds to inclusive.
Unsupported conversions, bounds outside signed 64-bit range, invalid or
oversized ranges, and range bit-set value operations are uncovered. Calls are
deterministic and cancellation is between calls.

The package-private `retained_check_range(input, report, is_for_loop,
require_constants)` checks the lower endpoint before the upper, supplying
`input.expected_type` to both. It returns two artifact/checker-owned operands
and whether the operator is half-open (`..<`; `..=` is closed). Identical
untyped bounds default together; one untyped bound converts to the other
bound's type using the exact-value engine. Untyped endpoints must be constant.
Matching numeric basic types,
including distinct types, and matching complete enums are covered. Constant
endpoints must satisfy `<` for half-open or `<=` for closed ranges.
Invalid constant bounds record `Invalid interval range` at the operator's
starting point and return a zeroed range with both operand modes invalid;
when constant endpoints are required, proven runtime endpoints instead record
`Interval expressions must be constant` there after type checking. Without a
diagnostic sink these findings fail closed, and diagnostic-buffer failures propagate. Consumers
must check operand modes before using a successful result.
`is_for_loop` distinguishes the reference's interval contexts, but the
covered numeric and enum types are valid in both; pointer intervals remain
uncovered. `require_constants` requires both endpoints to be constant, without
computing an iteration count. Unsupported bounds, conversions, categories and
other diagnostics fail closed, and syntax or resource failures propagate. It borrows
the input only for the call, uses scratch for exact comparison and retains no
source storage. Operand handles have the lifetime of their artifact or checker.
Range nodes are not scalar operands; statement, switch and literal consumers
must invoke this helper in their own contexts.

The retained type resolver constructs dynamic arrays with an element type.
Their identity is structural in that element and distinct from slice identity.
Legacy publication rejects retained dynamic arrays. Composite layout uses
the supplied target's integer and pointer sizes for slices, dynamic arrays,
and maps; scalar and procedure extents use the target's basic layout table.
For represented composite map keys, resolution requires a proven comparable
type and a nonzero extent under the supplied target layout. Incomparable,
zero-sized, incomplete or layout-unavailable keys remain uncovered rather than
being accepted or diagnosed by this resolver.

`retained_fixed_dynamic_array` constructs `Type_Kind.Fixed_Dynamic_Array` from
an existing element type and capacity in 0..max(i64). It borrows the artifact
exclusively, uses its allocator, and records no type on failure. Identity
compares both element and capacity and differs from ordinary fixed and dynamic
arrays. Extent places a target machine integer length after the inline elements,
with target alignment and overflow checks; the type is not nilable. The retained
type resolver accepts proven constant, nonnegative capacities in `[dynamic; N]T`.
Polymorphic capacities and other value operations remain uncovered. Legacy
publication and consumers reject this type. Calls are deterministic and
cancellation is between calls.

`retained_enumerated_array` constructs `Type_Kind.Enumerated_Array` from an
existing element type and completed retained enum index, including a named enum.
It borrows the artifact exclusively and the scratch allocator for the call,
allocates the type in the artifact, and appends no type on failure. The count is
the inclusive range of named enum values, or zero for an empty enum. Ordinary
enumerated arrays require that range not exceed the number of named members;
`#sparse` permits gaps. Identity includes the element and index identities,
count, and sparse flag, and differs from ordinary fixed arrays. Extent uses
the element's supplied target layout and this count; the type is not nilable.
The constructor returns `Uncovered_Construct` for spans whose compliance with
the selected reference's one-limb limit is not established by the conservative
count proof described below. Counts exceeding signed 64-bit range or otherwise
unsupported index types and array operations are uncovered by retained resolution. Legacy publication and
consumers reject the kind. Calls are deterministic; cancellation is between
calls.

`retained_matrix_type` constructs a matrix with typed integer, float, or
complex elements, including named types over those basics. Row and column
counts must both be positive and their product at most 64. Identity includes
element identity, both dimensions, and row-major versus column-major order;
the default is column-major. Size is the product of the dimensions and element
size, with no row or column padding. Alignment is the element alignment
clamped to the supplied target's maximum SIMD alignment. The constructor
borrows its artifact and element handle, allocates from the artifact allocator,
and appends no type on failure. Extent queries borrow the target description;
no layout is inferred from the host. Calls are deterministic and cancellation
is between calls. Retained type completeness requires these element and
dimension constraints even for matrices built by legacy constructors, including
when nested in another type. Legacy publication rejects retained matrices.

`Type_Kind.SIMD` represents a retained vector distinct from an array.
`retained_simd_type` constructs one from a typed boolean, integer other than
a 128-bit integer, float, or raw pointer element with no explicit endianness;
named types over those basics are accepted. The element count must be a power
of two from 1 through 64. Identity compares the element and count. `type_extent`
returns count times element size and aligns to the next power of two of that
size, clamped to the injected target's maximum SIMD alignment. A missing target
extent or SIMD alignment fails closed. The constructor borrows its artifact and
element handle, allocates from the artifact allocator and appends no type on
failure. Calls are deterministic and cancellation is between calls. Legacy
publication and legacy consumers reject this type.

The retained type resolver accepts fixed-array `#simd` syntax, including
repeated `#simd` directives. Invalid lengths, elements, and unsupported
polymorphic and other directive forms remain uncovered instead of accepted.

`retained_soa_type` constructs fixed, slice and dynamic SOA records from a completed
retained struct or an array of at most four elements. Fixed counts are
nonnegative and at most `max(i32)`; a slice or dynamic record uses count zero.
The dynamic form requires an explicitly supplied allocator type from the selected
runtime; other forms reject that argument. It copies struct
field tags onto the corresponding generated fields. It rejects a
field named `Base_Type`, a dynamic record's ordinary field named `allocator`,
invalid handles, and unsupported
element kinds. It copies generated field names and types into artifact-owned
storage, using caller scratch only for the call. A failed operation may leave
an unused prefix of generated scopes, symbols, and types, but returns no SOA
type. Fixed fields are arrays of the requested count; slice and dynamic fields
are multi-pointers followed by an integer length. Dynamic records additionally
contain an integer capacity and the supplied allocator. Extent uses the injected target
description. Identity compares the SOA form, count, source element identity,
and generated field identities; slice and dynamic forms are nilable and fixed forms are not.
Nested SOA records retain every generated metadata field, including duplicate
names, in physical field order. Name validation ignores collisions between
generated metadata fields only; direct name lookup selects the first field.
`soa_unzip` identifies the outer slice length by its final metadata position;
projected metadata from nested elements remains part of its result tuple.
The resolver accepts the corresponding fixed, slice and dynamic syntax, including
repeated `#soa`. Dynamic syntax requires an already resolved `Allocator` in the
explicitly selected runtime scope; otherwise it is uncovered.
`retained_soa_pointer` constructs `Type_Kind.SOA_Pointer` for a named or
unnamed SOA record, retaining the original element identity. It borrows the
artifact exclusively, allocates with its allocator, and rejects other elements.
SOA pointer identity compares that element, not an ordinary pointer's element.
Its extent is two target machine integers, aligned to one target machine integer;
it is nilable. The resolver accepts `#soa^` and repeated directives on such
pointers. Dereference, field selection and other pointer operations remain
uncovered; legacy publication and consumers reject the new kind.
`retained_lookup_field` and `using` return
`Invalid_Kind` for SOA records. Calls are deterministic and cancellation is
between calls; retained SOA records cannot be published to legacy consumers.

`retained_field_tag(artifact, symbol)` reads the decoded tag of a variable
field symbol, returning an empty string when no tag is present. The returned
bytes are borrowed from the artifact and remain valid only until its next
mutation or destruction; a fork owns an independent copy. The package-private
setter copies bytes from storage independent of the artifact, requires a valid
variable symbol and an unpublished artifact, and rejects a second nonempty tag.

`artifact_tuple(artifact, elements)` constructs an unpacked result-value tuple
from zero or more `Tuple_Element` values, each containing a valid artifact
`type` and an optional `name` (empty means unnamed). The call borrows the
input slice and names only until it returns, and copies their ordered values
into the writable artifact. `tuple_count(artifact, type)` returns the element
count; `tuple_element(artifact, type, index)` returns the element's type handle.
`tuple_element_name(artifact, type, index, output)` copies its name bytes to
caller-owned output and returns the byte count; if the buffer is too small it
returns the required count and `Too_Small` without writing. Queries require a
direct tuple handle and a zero-based index below the count. No query exposes
mutable storage. Identity compares element types in order, not names. Extent
uses the supplied target layout and ordinary unpacked alignment.

`procedure_result_type(artifact, type)` accepts a retained procedure type or
a transparent/named wrapper and returns zero for no results, the result type
itself for one result, or an artifact-owned tuple for multiple results. Tuple
element names preserve named results, with blank names treated as unnamed.
Forks own independent tuple storage. These tuples represent variable results,
not packed or constant-parameter tuples. Legacy publication rejects retained
tuples and procedures. Calls are deterministic and cancellation is between
calls; construction reports invalid handles and allocation failures.

The retained type resolver evaluates both dimension expressions in order
before resolving the element and handles `#row_major` and `#column_major`
directives, including nested directives where the outermost determines order.
Invalid dimensions, unsupported element types, and polymorphic dimensions or
elements are reported as uncovered instead of successful checking. Parsed
matrix types with an omitted row or column dimension also remain uncovered;
an absent expression is not an invalid tree.

For fixed arrays the retained resolver checks the count expression before the
element type and constructs an array only for a covered constant count. It
uses the checker-owned exact value and the artifact's operand type; unsupported
count expressions and values return an uncovered event rather than a source
diagnostic or success.

`Retained_Check_Input` supplies the checker, scope, tree and node, its matching
snapshot, an explicit target description, literal readers, and scratch
allocator. `options` borrows the caller's option strings and slices for the
call; the checker must apply the selected options to applicable checks and
must not retain their storage. `dynamic_map_calls` is the selected invocation's
map-call policy: false selects inline map helpers, true selects the dynamic
map helper. In bedrock mode neither helper is required. The caller must supply
the selected policy; it is copied by value and does not allocate.
`package_inventory` borrows package declaration
names and their byte strings for the complete check, including nested checks.
`selected_graph_complete` attests that `names` is exactly the selected
reference compiler's full package map for this compilation, including initial,
runtime, and transitive packages and excluding virtual packages not in that map.
This includes an exact inventory of parsed package names, not import aliases
or path components.
Absent that proof, missing or empty inventory names fail closed. No ordering
or uniqueness is required. The driver owns this evidence and semantic neither
retains it after the check nor discovers packages itself. `retention_owner` is an optional artifact-scoped
symbol identifying the declaration whose checked expression supplies
dependency evidence; zero means no owner is available. The caller must not
fabricate an owner for an unrelated expression. Nested declaration resolution
replaces it with the resolved declaration's symbol. `expected_type` is an artifact-scoped contextual type hint; zero
means no hint. `type_only_operand` is reserved for the type-query checker and
must be zero at external entry points. It identifies the unparenthesized root
operand whose checked type, not its exact value, the current query consumes;
it borrows that node only for the nested call. `diagnostics` optionally points to a caller-owned
`Retained_Diagnostic_Sink`, whose message, label, note and text slices and
counts the caller initializes and keeps live through use of the findings;
its optional growth allocator follows the sink contract below. A
nil sink cannot record diagnostics; checking that needs a source diagnostic
must fail closed rather than report success. The caller supplies the target
selected for this compilation and validates it before layout-dependent use.
Outside conditional selection, callers must supply already-collected file and
package scopes with all active `when` branches selected, and separately
establish lexical-scope completeness. Existing bindings resolve through the
normal lexical, file, package and universe lookup chain. Identifier and type
misses remain uncovered rather than authorizing undeclared-name diagnostics.
`entry_point_known` attests that `entry_point` is the selected compilation's
actual entry procedure, or zero when no entry exists. A nonzero symbol belongs
to the artifact and must be the resolved selected entry, not a same-named
procedure in another package. Without this evidence entry-point invocation
fails closed. The program checker establishes it after declaration checking.
`lexical_body` is reserved for the body checker and must be zero at external
entry points. It identifies call-scoped lexical evidence, not artifact-owned
storage or permission to retain a pointer after the body call.
`polymorphic_bindings: []Retained_Polymorphic_Binding` supplies the bound
names and operands for an instance-body check. Each name is the nonblank
identifier without `$`; each value is a `.Type` with a complete artifact-owned
type and no exact value, or a `.Constant` with a complete type and an exact
value owned by this checker. Inferred array or matrix counts instead use an
untyped integer constant, as selected by deduction. Names are unique. The caller must establish that
the binding set, types, converted constants and constraints are those selected
for this declaration and instance; this field is not deduction or a cache key.
For an already-bound polymorphic `$T/[]$E` or a checked type-valued call
specialization such as `$T/Box($E)`, type resolution checks the specialization
against the bound type and its distinct bases, preserving `$T`'s nominal
identity. Named aggregate instances must match their nominal identity, not
merely the structure of their fields. Unproven or mismatched bindings and other
specialization shapes remain uncovered; this check does not diagnose generic
argument mismatches.
Syntax deduction matches type-valued generic-record arguments against the
same record declaration's completed nominal instance, following distinct
wrappers. Type arguments are deduced recursively; integer, boolean, floating
and string constant arguments retain their parameter type and exact value when
deduced or compared. Other constant arguments remain uncovered. Failed
matching does not publish bindings.
For an instance, the caller must evaluate its `where` clause before entering
the body; substituted signature preparation does not evaluate that clause again.
The slice and names are borrowed immutably for the call and are never retained.
The body entry validates names against the procedure parameter declarations,
builds an independent lexical binding scope, and checks its substituted
signature and body. A polymorphic expression bound to a constant supplies that
constant; type and value contexts validate its mode separately. Missing, duplicate, contradictory or otherwise
unproven parameters fail closed; invalid handles and resource failures propagate.
For an authenticated compile-time value parameter without a default or modifier,
signature preparation uses the bound constant's type, and the body resolves its
name to that constant rather than a runtime variable. The body check publishes no
instance-completion evidence and the caller must not
mark an instance complete until all other obligations are proven. Cancellation
is between calls, and equal authenticated inputs are deterministic.
An ordinary non-C variadic parameter is bound in the body as a slice of its
resolved element type. This includes instances with an authenticated type
binding; it does not establish that a particular polymorphic call is valid.
`file_reader` optionally injects reference-compatible file access. Its provider
and `user_data` remain live for the complete check, including nested checks.
`read` receives the originating source file ID and decoded path; it resolves
relative paths using that file and the selected compilation's collections.
It borrows the path and buffers only until return and must not retain or mutate
them except for writing output bytes. `Exists` asks whether the reference can
open the file; both buffers are nil and both counts must be zero. `Contents`
requests exact bytes and the reference-visible resolved path in the two caller
buffers. `Found`, `Not_Found`, and `Permission` are authoritative reference
outcomes; use `Unknown` for unproven path or operating-system classifications.
For `Contents`, counts are byte lengths; `Too_Small` supplies the required
capacity of each buffer, with at least one greater than its current length.
On an error, neither output is consumed. The provider may allocate internally,
but releases its scratch before returning; semantic owns any copied exact
values. Cancellation is between calls. Results are deterministic for an
unchanged provider view, and the provider must preserve the selected
reference's per-compilation cache behavior. A nil callback or `Unknown` fails
closed rather than inferring a result. Semantic performs no filesystem I/O.
`target_features_proven` is false when the selected features are unknown.
It may be true only when the caller has established that the selected
reference/compiler metadata match the target component's recorded profile, the
target uses its default microarchitecture or `description.feature_defaults`
contains the verified selected microarchitecture's complete enabled-feature set,
and `description.feature_overrides` contains the exact selected override list.
This proof applies for the duration
of the call; the checker does not infer it from the host or target layout.
Proven overrides also participate in declaration-time required-feature checks.
`check_retained_expression` and
`check_retained_statement` dispatch by node kind. `check_retained_builtin`
dispatches by a nonzero `Builtin_ID` assigned consistently to a resolved
builtin entity; the ID's meaning is stable across checker sessions, and spelling
alone does not establish such an ID.
When an assembly group or template is an ordinary positional or named call
argument or an expression statement (including parenthesized forms), expression
checking records the
reference's illegal-use diagnostic at the assembly node and returns,
respectively, an invalid or no-value operand. It does not inspect the group's
members or the template's signature and instructions in this context. A direct
or parenthesized call to an empty `asm() {}` template with no arguments on a
validated amd64 or arm64 target returns a no-value, falling-through operand.
All tokens and the empty parameter, body and argument regions must be present
without synthetic delimiters. Assembly declarations, other direct callees,
and other placements remain uncovered. The enclosing call and
all other independent checking obligations remain the caller's responsibility.
The package-private `retained_check_builtin_after_callee` has the same input,
ownership and failure contract, but requires `retained_check_builtin_callee`
to have succeeded for this call and resolved operand, including recording any
legacy-alias finding. This call-specific proof permits dispatch after that
finding without repeating or suppressing it. Other callers must use the
conservative `check_retained_builtin` entry.
An expression-level `#force_inline` or `#force_no_inline` wrapping a
represented procedure literal delegates its signature and body checking to the
literal handler. For a registered local constant procedure the declaration's
inline policy is recorded against its symbol; a variable initializer does not
attach the policy to its enclosing procedure. Parentheses are transparent.
The wrapper preserves the literal's operand except for its source provenance.
For a checked ordinary procedure call, the same wrappers retain the call's
operand, dependencies, effects and flow facts, with wrapper provenance.
After successful argument checking, `#force_inline` on a resolved procedure
entity marked `#force_no_inline` records the reference conflict at the call.
Procedure variables do not inherit their initializer's declaration policy.
The entity's declaration must be resolved, or be the prepared declaration of
the current generic instance; missing diagnostics storage and procedure-group
selection remain uncovered.
Call-policy wrappers are transparent when determining whether a required
result is consumed.
An expression-level `#force_inline` or `#force_no_inline` directly wrapping
an identifier-resolved builtin call records the reference's inlining error
before checking the builtin arguments, unless a builtin-alias finding at the
same position takes precedence.
Mixed named and positional builtin arguments, unrepresented call forms, and
tailing policies remain uncovered. A builtin diagnostic at the same
position as the policy error discards findings from builtin argument checking
and fails closed rather than returning a duplicate finding. A missing sink
fails closed; recording and builtin errors propagate. The handler borrows
input and source for the call and changes only the returned operand's
provenance to the wrapper.
Unhandled dispatch returns `Uncovered_Construct`, not a source diagnostic or
successful checking. `retained_is_expression` and `retained_is_statement`
classify the kinds dispatched by their respective entries.
The retained `#reverse` statement delegates represented sequence iteration
to the range checker, preserving nested checking policies. A successfully
checked interval header records the reference reverse-range error over the
loop, then fails closed because its body remains to be checked. Invalid
intervals keep their earlier diagnostic without a reverse-range finding.
Checked map operands similarly report the reference unordered-map error before
failing closed for body checking; checked enum-type operands report the
reference enum-iteration error and remain uncovered for subsequent checks. A `#partial`
switch with a checked explicit non-enum scalar tag records the reference error
at that tag before its cases are checked. For an implicit boolean tag, the
reference span begins at the switch body's opening brace and extends four
bytes; it is recorded only when those bytes are available on one ASCII source
line. Enum and type switches and unrepresentable implicit-tag spans remain
uncovered. Lexical preparation and termination unwrap only validated `#reverse`
range and `#partial` value-switch wrappers, preserving checking-statement
policies and the enclosed statement's termination and branch evidence. Other
wrappers fail closed. The package-private `retained_control_directive_parts`
borrows a tree and snapshot for the call and returns the directive spelling
and attached statement, or a malformed-tree error.
The retained `#unroll` statement checks the argument count before the first
argument, then named-argument syntax and the first value in reference emission
order. It records supported non-constant, non-integer, below-one and
above-1024 amount findings with their original spans. With no amount or a
valid amount, it checks represented range endpoints and records interval-order
or runtime-endpoint diagnostics. Integer range depth accumulates across
authenticated nested unroll bodies; when the product reaches 1024, it records
the reference depth diagnostic. Unrepresentable counts and nested direct-entry
checks without their enclosing context fail closed. A valid integer range
below that threshold introduces immutable value and index bindings in the loop
scope and checks its body once. Fixed-array values use their positive static
length, or the explicit unroll amount when supplied, for the depth; array
elements are the loop value type. Slice and dynamic-array values, including
fixed-capacity dynamic arrays, require an explicit amount, which determines
the depth. Empty arrays and runtime-length containers without an amount and
unrepresented iterables fail closed. Nonempty constant strings without an
amount bind runes and use their encoded byte count (UTF-8) or code-unit count
(UTF-16) for depth. Empty strings, nonconstant strings and strings with an
amount fail closed. Normal declaration, control-flow and
diagnostic obligations still apply. Unsupported expression rendering and
unrepresentable target-int conversions fail closed. Sink and allocation
failures propagate; source and scratch are borrowed for the call.
The `is_package_imported` intrinsic compares a constant byte-string operand
with the authenticated full selected-graph package-name inventory and returns
an untyped constant boolean. Constant UTF-16 strings return false, as in the
selected reference; nonconstant or nonstring represented values record its
argument diagnostic. Unauthenticated inventories and unrepresented operands
fail closed. Wrong-arity diagnostics precede operand checking.
`checking_policy` supplies the currently scoped bounds and type-assertion
policy to retained checking. Its zero value enables both checks. A procedure's
`#bounds_check`, `#no_bounds_check`, `#type_assert`, or `#no_type_assert`
overrides the corresponding policy for its body; nested procedures start from
the original supplied policy rather than inheriting their parent's override.
A checking statement overrides only its named policy while checking its attached
statement, without introducing a scope, and restores the caller's policy on
return. The command-wide `-no-bounds-check` setting alone does not disable
reference compile-time index checks. Runtime array indexing and slicing respect disabled bounds checks;
constant string indexing and slicing remain checked. Unsupported index,
assertion and control-flow forms still fail closed. The policy describes
checking context only and does not authorize lowering without preserving it.
In check mode, retained `type_info_of` and `typeid_of` require a resolved
`Type_Info` type from the selected runtime scope before checking an operand.
The exact runtime declaration is looked up through the checked runtime scope;
when its binding is proven but its declaration is unresolved, the registered
declaration resolver supplies the type. Unproven runtime lookup remains
uncovered.
Proven type operands produce values of pointer-to-that-type and `typeid`,
respectively; `type_info_of` also accepts proven values of `typeid`. Other
proven values receive the reference argument diagnostic. Unproven types and
missing runtime identity fail closed. These check-mode operands do not claim
canonical exact typeid encoding, runtime initialization, RTTI materialization,
or lowering; the later consumers must establish those facts independently.
Typeid values are recognized in both supported basic-type representations.
An untyped nil value receives the argument diagnostic without requiring a
default type or recording an RTTI dependency.
With a retention owner, the queried default type is recorded as a type-info
dependency; `type_info_of` additionally records its result pointer type. A
typeid value operand requires the resolved runtime `__type_info_of` procedure
and records its runtime-support dependency. A previously collected helper can
be resolved through the checked runtime scope and registered declaration.
A missing or unproved helper fails closed.
The existing no-RTTI diagnostic precedes runtime type and operand checking.
In a proven procedure scope, this diagnostic also precedes runtime-package
identity lookup; outside such a scope the package identity remains required.
Calls in the selected runtime package are checked when the current scope is
within a procedure scope; other runtime-package contexts remain uncovered.
Written type constructors dispatch through the retained type resolver and
return a type operand with the original node provenance. Unsupported type
forms and failures retain the resolver's uncovered and error behavior.
The retained `len`, `cap`, `size_of`, and `align_of` handlers check argument
count before evaluating arguments and use the written callee for supported
arity diagnostics. Their single argument is checked without an expected-type
hint, as an expression or a type; parenthesized type syntax is resolved through
the type checker. Fixed-array lengths and capacities, including through one
pointer, are untyped integer constants; SIMD and fixed SOA
lengths and capacities, enumerated-array lengths, and fixed-capacity dynamic
array capacities are likewise untyped integer constants. Constant string lengths
count UTF-8 bytes or UTF-16 code units through the exact-value representation.
Length of a complete nonempty enum type counts named members, including
duplicate values; its capacity is the inclusive minimum-to-maximum value
range, computed exactly even when the result exceeds 64 bits.
Length of a slice, string, fixed-capacity dynamic array or SOA slice and
length or capacity of a dynamic array, SOA dynamic array or map
produce runtime values, with an `int` or `uint` contextual hint when supplied
and `int` otherwise. A type argument is accepted only for a constant result.
Size and alignment default untyped operands and query the injected target;
their results are untyped integer constants. Recognized basic-domain length
errors are recorded in the supplied sink. A direct address-of argument to
`size_of` records the reference warning and suggestion before checking the
operand; an outer parenthesis suppresses that warning. A missing sink fails
closed when the warning is required. Named and spread arguments, domains
whose rules are not represented, and runtime C-string length dependencies
fail closed as uncovered. Generated constants
are owned by the checker; syntax, diagnostics, target and scratch are borrowed
for the call. Existing allocation, failure, determinism and cancellation rules
apply.
The retained `raw_data` handler returns a value of multi-pointer type for
slices, dynamic arrays, typed strings and UTF-16 strings, and pointers or
multi-pointers to fixed or enumerated arrays, SIMD vectors, fixed-capacity
dynamic arrays or matrices. Container element identity is preserved;
strings use `u8` or `u16`. Basic values outside those domains report the
reference-shaped error; untyped string literals are not defaulted first.
Other operands whose diagnostic or type rules are not represented fail closed.
Constructed pointer types belong to the semantic artifact. Input lifetimes,
allocation, determinism, cancellation and failure follow the dispatch contract.
The retained `type_of` handler returns the original type identity for values
of covered typed basic and composite types, including distinct wrappers.
Non-basic types must pass the shared concrete-type proof, including for
complete enums, recursive named types, and procedure signatures.
Untyped basic values report that their type cannot be determined at the
argument. Type operands, polymorphic composites, tuples and
other unrepresented domains fail closed. Its result has type addressing mode
and no exact or symbol handle.
The retained `real`, `imag`, `jmag`, and `kmag` handlers extract components
of covered numeric constants through the exact-value representation. Untyped
numeric constants yield untyped floats, including zero components not present
in the input. Typed complex and quaternion values yield the corresponding
component-width float; `jmag` and `kmag` require a quaternion when typed.
Supported invalid basic arguments record a source diagnostic. Unrepresented
domains and argument forms fail closed; component results and their artifact
types are owned by the checker and artifact respectively.
The retained `min` and `max` handlers check value arguments in source order.
For represented ordered basic constants, they compare exact values and return
the selected operand's type and exact handle, choosing the later operand on
equality. Runtime numeric and string arguments with one consistent typed domain
convert untyped values through the assignment conversion rules and produce that type.
Complete integer-backed enum values participate in constant comparison and
same-type runtime operations, preserving their nominal type.
Supported invalid basic values and the single-value arity error record source
diagnostics. Single type arguments yield typed limits for represented integer,
floating, and complete nonempty enum types, using the injected target for
machine-sized types. Extra arguments after those type operands report an error.
Represented nonordered basic type operands report their domain error before arity.
Represented string type operands report arity first, then reject a single type.
Mixed, represented basic typed domains report the first adjacent mismatch;
untyped arguments sharing one domain are first converted to the first typed
domain when those conversions are proven. Truncating a represented untyped
rational into a basic integer reports the operand, destination and exact
value when the expression can be rendered. Other mixed domains, conversion
errors and unrepresented domains fail closed.
The retained `clamp` handler requires three arguments and reports arity using
the written callee. It checks ordered values in source order. Constant results
choose the lower bound when the value is below it, otherwise the upper bound
when above it, otherwise the original value, preserving the selected type and
exact handle. Runtime numeric and string conversion follows the same covered
rules as `min` and `max`. Runtime mismatches among represented basic typed
arguments report all three types at the call after proven untyped conversions;
other untyped mismatches, unrepresented domains and conversion errors fail closed.
The retained `swizzle` handler covers fixed-array operands and constant
integer indices, checking each index in source order without truncation. It
reports nonconstant or noninteger indices, negative and out-of-range indices,
and insufficient index counts. A result with the original element count
preserves the input array type; an applicable contextual array type takes
precedence, otherwise a new array type is owned by the artifact. Variable
arrays produce swizzle-variable operands and other values produce swizzle-value
operands. SIMD swizzles return a newly constructed SIMD value and require a
power-of-two result length within the retained SIMD type limit; invalid
lengths report the corresponding diagnostics after checking all indices.
Unrepresented array/operand forms and other diagnostics fail closed. Inputs
and failure behavior follow the builtin dispatch contract.
The retained `offset_of` handler accepts a struct type and field name or a
value selector on a struct or single pointer to one. Its type argument may be
a checked type-valued expression. It resolves direct and
promoted non-pointer fields with the selected target layout and produces a
typed `uintptr` constant in bytes. Promoted pointer fields, bit-field members
at nonzero bit offsets, missing fields, unsupported selectors and other
unrepresented diagnostics fail closed.
`offset_of_by_string` similarly resolves represented ordinary struct fields
from a checked type or type-valued expression and a non-empty constant string,
and produces a byte offset as a typed
`uintptr` constant. Represented nonconstant or non-string fields are
diagnosed. Indirect fields, bit-field members at nonzero bit offsets, and
unrepresented diagnostics fail closed.
The retained `conj` handler preserves complex or quaternion type identity,
folds constant imaginary components through exact arithmetic, and returns a
runtime value for represented arrays or matrices of these types. Invalid
represented basic operands report a diagnostic; other domains fail closed.
The retained `complex` handler checks two arguments in source order. Covered
numeric constants are converted to double-precision components and produce an
untyped complex constant; runtime arguments must resolve to one normal
floating-point domain, with covered untyped conversions. A compatible
contextual complex type is preserved. Unrepresented conversions, mismatches,
and operand diagnostics fail closed; arity reports the written callee.
The retained `quaternion` handler covers four consistently named components,
in either xyzw or real/imag/jmag/kmag form and any source order. It checks
component expressions in source order, applies the first typed component's
conversions, and stores constants in real/imag/jmag/kmag order. Compatible
contextual quaternion types are preserved. Duplicate fields and arity have
diagnostics; mixed naming styles, positional forms, and other unrepresented
diagnostics fail closed.
The retained `compress_values` handler checks the first operand before checking
all operands in source order. A single represented value preserves its mode,
type and exact handle with call provenance. Multiple values, including elements
of represented tuple operands, preserve a matching contextual array type when
all values are assignable to its element. With a scalar first operand,
identical value types instead form an artifact-owned array, defaulting an
untyped element type. Other represented inferred results form an artifact-owned
struct with fields `v0`, `v1`, and so on in value order and defaulted field
types. Zero arguments report arity using the written callee. Empty or singleton
tuples, contextual structs, `any` element conversions and unrepresented
diagnostics fail closed.
The retained `expand_values` handler returns a value operand of the element
type for a one-element fixed array or the sole field type of a represented
one-field struct, including distinct wrappers. Larger arrays produce an
artifact-owned tuple of unnamed element types; larger represented structs
produce a tuple of their field types and names in declaration order. The
conservative entry checks the callee operand's builtin identity and records
legacy-alias findings. The checked-callee entry uses the caller's proof and
does not repeat findings. Empty aggregates, unproven callee identities and
unrepresented diagnostics fail closed at either entry.
The retained `soa_zip` handler checks named or positional slice operands in
source order. It constructs an artifact-owned SOA slice whose element is
either an inferred struct with named fields, or `_0`, `_1`, and so on for
positional arguments, in source order. A contextual SOA slice's element is
used when each direct field matches by name and type for named arguments,
regardless of argument order, or by position and type for positional arguments.
Mixed arguments, duplicate or blank names, nonslice operands and unrepresented
diagnostics fail closed.
The retained `soa_unzip` checks its input twice and accepts a represented SOA
slice with at least two fields. It returns an artifact-owned tuple of ordinary
slice types in field order. Other SOA forms, shorter tuples and unrepresented
diagnostics fail closed.
The retained `byte_swap` intrinsic checks its operand twice and covers basic
integer, boolean and floating types, including distinct wrappers. It defaults
and checks untyped values, returns a value of that type, and uses the selected
target's byte extent. It also covers nonconstant SIMD integer/boolean vectors
whose total target extent is at least two bytes. One-byte basic types report
an error at the argument; named one-byte types, smaller SIMD vectors, other
domains, and conversion diagnostics fail closed. SIMD floating elements
report the reference's integer-like-element diagnostic and retain a vector
value for recovery.
The retained bit-count intrinsics `count_ones`, `count_zeros`,
`count_leading_zeros`, `count_trailing_zeros`, `count_leading_ones`, and
`count_trailing_ones`, and `reverse_bits`, accept represented scalar integer
and boolean values, including distinct basic types, and return the defaulted
operand type. Integer constants are folded for the six counts with the
selected target's 1-, 2-, 4-, 8-, or 16-byte width, using the reference's
magnitude interpretation for negative constants. Reverse bits and boolean
values remain runtime values. Nonconstant represented SIMD operands with
integer or boolean elements return the original vector type. SIMD constants,
constant enum and bit-set counts and unsupported conversions remain uncovered.
Represented enum and bit-set runtime operands preserve their original type;
`reverse_bits` also preserves that type for constants as a runtime value. Scalar floating
operands and SIMD floating elements report the reference's integer-like type
diagnostic at the operand and preserve its value-type recovery; other operand
diagnostics remain uncovered.
`byte_swap` preserves represented enum and bit-set operands with a target extent
of at least two bytes as runtime values, including constant operands. Smaller
enum and bit-set diagnostics fail closed.
The retained `simd_add` intrinsic checks its first operand before checking both
operands with the first type as the second's hint. Matching SIMD values with
integer or floating elements return a value of the first type. Represented
non-vector operands report the reference diagnostic at the offending argument;
unrepresented conversions, mismatches and element diagnostics fail closed.
The same represented numeric rule covers `simd_sub`, `simd_mul`, `simd_min`,
`simd_max`, floating `simd_div` and even-lane `simd_pairwise_add`/`sub`;
integer division, odd pairwise lanes and their diagnostics fail closed.
The retained `simd_lanes_eq` and `simd_lanes_ne` intrinsics check matching SIMD
values with boolean, integer or floating elements. The `simd_lanes_lt`, `_le`,
`_gt`, and `_ge` intrinsics require integer or floating elements. Each returns a SIMD value with the same lane count
and unsigned elements of the same target byte width. Constructed mask types
belong to the semantic artifact. Scalar broadcasts, named vector wrappers,
mismatches, unsupported element widths and unrepresented diagnostics fail
closed.
The retained `simd_reduce_and`, `simd_reduce_or`, and `simd_reduce_xor`
intrinsics return the original element type,
including distinct identity, for represented SIMD boolean and integer values.
Named vector wrappers, other element types, argument forms and unrepresented
diagnostics fail closed.
The retained `simd_bit_xor`, `simd_bit_and`, `simd_bit_or`, and
`simd_bit_and_not` intrinsics return the original SIMD type for
matching boolean or integer vector operands. Other operands, named vector
wrappers, scalar broadcasts and unrepresented diagnostics fail closed.
The retained `simd_shl` and `simd_shr` intrinsics accept represented vectors
with matching lane counts, integer value elements and unsigned count elements,
and return the value vector's original type. Scalar counts, named vector
wrappers and unrepresented diagnostics fail closed.
The retained `simd_shuffle` checks the first operand twice, then the second
with the first's type hint. Matching SIMD values and constant integer indices
produce a new SIMD value whose lane count is the index count and whose element
type is the input element type. Index range, sign, constantness, count and
vector-domain and renderable type-mismatch findings follow the reference order;
unrepresented operands and diagnostics fail closed. Argument dependencies remain independent
of the result.
The retained `unaligned_load` and `unaligned_store` intrinsics require an
ordinary pointer, including a distinct pointer wrapper. A load returns the
pointee type; a store checks its second operand with that type as a hint and
returns no value. Non-pointers report at the first operand; tuple operands and
unrepresented assignment diagnostics fail closed.
The retained `volatile_load` and `volatile_store` apply the same pointer and
assignment rules with their own diagnostic names. Loads return the original
pointee type and stores return no value; neither folds constants. Volatile
loads and stores have distinct direct effects and must be retained. Evaluation
of each operand and its dependencies remains independent of that effect.
Invalid represented cross-scalar constant conversions report the reference
conversion diagnostics; failed stores recover as
invalid operands and have no successful-call effect evidence.
Represented integer and floating overflow and rational-to-integer truncation use the
reference conversion messages and preserve the original argument wrappers.
Type operands and `nil` supplied to a proven non-nilable pointee report their
reference errors; `nil` assigned to a nilable pointee remains valid.
The retained `has_target_feature` folds represented constant strings into
untyped booleans only when `target_features_proven` establishes the selected
configuration described above. It borrows the exact string for the target
validity and enabled-state queries. With a diagnostic sink, the first invalid
feature name is reported at the argument and the calculated constant remains
available for recovery. Without
a sink, invalid names fail closed. Represented nonconstant byte strings and
non-string scalar values or types report the expected constant-string-or-procedure
diagnostic and recover with the untyped constant `true`; a missing sink fails
closed. Procedure operands and procedure type operands use their checked
required or enabled feature string; a procedure without either reports the
reference diagnostic and recovers with true. Unknown configurations and other
unrepresented diagnostics fail closed.
The retained `atomic_load` checks an ordinary pointer to a represented atomic
basic, enum, bit-field, bit-set or pointer-like type and returns a value with the
original pointee type.
Represented non-pointers and struct pointees are diagnosed; other unrepresented
atomic domains fail closed. The caller must retain the atomic read as an effect.
The retained `atomic_thread_fence` and `atomic_signal_fence` require one
constant of the selected nominal `Atomic_Memory_Order` type. Acquire, Release,
Acq_Rel, and Seq_Cst succeed with no value; Relaxed and Consume report the
reference illegal-order finding and recover with no value. Other invalid
orders follow the shared atomic-order diagnostics. Each successful fence has
its own effect classification and must be retained. Missing identity and
unrepresented operands fail closed.
The retained `atomic_exchange_explicit` and
`atomic_compare_exchange_weak_explicit` dispatchers diagnose represented wrong
argument counts before examining arguments. An exchange checks its pointer,
replacement assignment and a constant value of the exact selected intrinsics
`Atomic_Memory_Order` type, accepting the verified order range and returning a
value of the pointee type. Represented bit-set pointees are accepted with their
original type when their target extent is 1, 2, 4, 8 or 16 bytes.
`atomic_compare_exchange_weak_explicit` checks both
assignments, both constant nominal orders, comparability and the reference's
allowed success/failure order pairings; an invalid pair reports at the success
order expression and preserves its optional-ok pointee result for recovery.
Out-of-range nominal constant orders report their exact signed integer value;
wrong-type and nonconstant orders report their rendered type and, for
compare-exchange, whether the order is for success or failure. Each reports
at the order expression and returns an invalid operand. Unsupported assignments,
non-value operands, invalid operands without a newly recorded error,
unrenderable types, missing
identity, named or spread arguments and unrepresented callee spellings fail
closed. The caller retains the atomic read-modify-write as an effect.
The retained `mem_copy`, `mem_copy_non_overlapping`, `mem_zero` and
`mem_zero_volatile` intrinsics
check the destination twice, then any source and the byte count. Ordinary,
multi- and raw pointers and integer byte counts produce no value. Represented
non-pointer, non-integer and negative-count diagnostics are reported at the
operand; unrepresented conversions, large constant counts and tuple operands
fail closed.
Volatile zero carries a distinct direct effect and must not be treated as an
ordinary removable zeroing operation.
The retained `trap` intrinsic accepts no arguments and returns no value.
Its call remains an observable trap; checking the call is not permission to
remove it, and graph composition must account for its effect.
The retained `__entry_point` intrinsic accepts no arguments and returns no
value. Given proven entry identity, it records a reference dependency from the
retention owner to that procedure; its direct effect is entry-point invocation.
If the entry is absent, a non-runtime use is recorded in checker-owned storage
for the program checker's post-body no-op diagnostic, while runtime use is
permitted. Missing entry or package evidence fails closed. Trial checkers own
independent copies of the pending uses. Calls and spans require their source
and artifact owners to remain live; allocation failures propagate.
The retained `unreachable` builtin likewise accepts no arguments and returns
no value. Graph composition must preserve its control-flow semantics.
Runtime C-string `len` requires the appropriate runtime helper symbol with a
resolved procedure type, resolving registered declarations through the checked
runtime scope as necessary; if a retention owner is supplied, the checker records
its runtime-support edge. Missing, unresolved, or non-procedure helpers fail closed.
The retained `type_info_of` and `typeid_of` handlers check arity before their
disabled-RTTI diagnostic, and report it before checking the argument when the
enclosing package is known and differs from the injected runtime package. The diagnostic
uses the canonical builtin name even through an alias. Runtime package scope
and unknown package identity fail closed. Retention alone does not represent
the queried type or runtime address for lowering.
The retained `overflow_add`, `overflow_sub` and `overflow_mul` intrinsics
check the first operand before checking both operands in order, and convert
untyped values toward a typed counterpart. Matching native-endian integer
operands produce an artifact-owned two-element tuple of the integer type and
`bool`. Matching untyped and basic non-integer, wrong-endian and mismatched
types report at the first operand. Mixed untyped integer, rune and float operands
follow reference numeric promotion before that diagnostic; other mixed untyped
types, other diagnostics and tuple operands fail closed.
`saturating_add` and `saturating_sub` apply the same represented operand and
diagnostic rules, returning a runtime value of the original integer type rather
than an overflow tuple.
The retained `type_is_array`, `type_is_integer`, `type_is_unsigned`,
`type_is_proc` and `type_is_internally_pointer_like` intrinsics inspect
represented type operands and return an untyped boolean constant. They follow
distinct wrappers; unsigned enum queries inspect the enum's base type. A
represented non-type operand reports at the operand and recovers with false.
`type_is_comparable` uses the proven type-comparability rules and fails closed
for an incomplete or otherwise unproved operand type.
`type_is_float`, `type_is_numeric`, `type_is_ordered`,
`type_is_ordered_numeric`, and `type_is_enum` classify represented types;
numeric arrays and complete enum bases follow their element or backing types.
`type_is_enumerated_array` and `type_is_union` classify their represented
type constructors through distinct wrappers.
`type_map_cell_info` checks a proven type argument and returns a runtime value
of pointer-to-`Map_Cell_Info` from the injected runtime scope. Missing runtime
type evidence, non-type arguments and unproven types remain uncovered. The
returned operand alone does not materialize the type-specific cell data.
`expect` checks two represented boolean, integer, enum or bit-set values,
converting an untyped operand toward its typed counterpart. Equal proven
types produce the first argument's value, preserving its exact constant when
present; a nonconstant second argument reports at that argument. Other type
conversions and diagnostics remain uncovered.
`simd_reduce_min`, `simd_reduce_max` and the add/mul bisect, ordered and
pairs reductions return the represented SIMD vector's integer or floating
element type as a runtime value; other cases fail closed.
`simd_indices` returns a runtime value of its represented integer or floating
SIMD type operand; other types and operand diagnostics fail closed.
`simd_select` accepts a represented boolean or integer SIMD mask and two
same-type SIMD values with the mask's lane count, returning that value type.
Other operands and diagnostics fail closed.
`type_bit_set_elem_type` returns the element type of a represented range or
enum bit set and reports non-type and non-bit-set operands.
`type_elem_type` extracts one element from proven pointer, array, slice,
dynamic-array, or SIMD types and selects the component type of represented
complex and quaternion basics. Other proven types remain unchanged; unproved
types and operand diagnostics fail closed.
Mixed untyped string/numeric operands converted to one represented basic
domain report the reference's conversion error at the argument, preserving
its rendered spelling and exact value. Runtime conversions follow the
reference's pairwise argument order, including untyped numeric promotion and
incompatible untyped string/numeric diagnostics.
`sqrt` checks represented runtime scalar and SIMD floating operands with
target-compatible byte order and preserves their defaulted type. Nonnegative
scalar constants fold to the reference's double-precision square root while
preserving their type, including signed zero. For negative nonzero numbers
and negative infinity, `Retained_Check_Input.sqrt_negative_nan_bits` is an
optional binary64 quiet-NaN result whose bits the caller must establish for
every such input under the selected reference's floating environment. Zero
means unknown and fails closed; a nonzero non-quiet-NaN encoding is invalid.
The checker does not infer this compiler-host behavior from the target.
`sqrt_quiets_nan_preserving_bits` may be true only when the caller has
established that the reference quiets each binary64 NaN while preserving its
other sign and payload bits; false fails closed for NaN inputs.
Unrepresented domains fail closed.
`type_struct_field_count` returns an untyped integer count for represented
ordinary structs, including blank fields, and reports a non-struct with zero
recovery. Unrepresented types, argument forms and diagnostics fail closed.
`type_proc_parameter_count` and `type_proc_return_count` count the ordered
parameter and result symbols of a complete retained procedure, including blank
names. A represented non-procedure reports the reference error and recovers
with zero; incomplete or legacy signatures fail closed.
`type_proc_parameter_type` and `type_proc_return_type` select a zero-based
member type from a proven non-polymorphic retained signature for an in-range
constant integer index. Invalid inputs and unrepresented diagnostics fail closed.
`type_polymorphic_record_parameter_count` counts the checked, ordered arguments
of a completed retained generic record instance, including through aliases and
distinct wrappers.
Represented non-record types and value operands report the reference error and
recover with zero.
Unspecialized templates, ordinary records and unrepresented diagnostics fail closed.
`type_polymorphic_record_parameter_value` selects a checked type or copied
exact constant argument from such an instance at an in-range constant integer
index. A represented non-record type, value operand or resolved unspecialized
template reports the reference error and returns an invalid operand without
checking the index. A negative or
out-of-range index representable as target `int` reports
the reference diagnostic at the index expression and returns an invalid operand;
represented nonconstant or noninteger value indices report the reference's
constant-integer diagnostic, including represented enum and bit-set values.
Other invalid indices and unrepresented diagnostics
fail closed.
`atomic_compare_exchange_strong_explicit` shares the weak form's nominal
memory-order checks, ordering-pair rules and direct read-modify-write effect.
`atomic_load_explicit` checks the same nominal constant order and rejects
release and acquire-release while retaining the reference recovery value.
Illegal-order findings for an unparenthesized implicit selector use its name
span without the dot; parenthesized and qualified order expressions retain
their full written span. This applies to explicit load/store and fence checks.
`atomic_store_explicit` checks the assigned value and nominal constant order,
rejects consume, acquire and acquire-release, and reports a direct atomic-store
effect only on a clean call.
The explicit-order atomic add, sub, and, nand, or and xor operations check
the pointer and replacement assignment, then the nominal constant order before
the integer-like and target-endianness checks. They accept all six valid orders,
preserve the pointee type, and classify clean calls as atomic read-modify-write
effects. The same unsupported domains and failure behavior as the corresponding
non-explicit arithmetic operations remain uncovered.
`constant_log2` computes the reference bit-count-minus-one of the magnitude
of a constant integer, including zero and arbitrary-precision inputs. Represented
enum and bit-set operands report the reference's constant-integer diagnostic.
`type_is_specialization_of` returns false for identical, fully proven types;
it returns true for a completed generic record instance and its own bare
template. Other non-identical patterns require the reference substitution
relation and fail closed.
`type_is_superset_of` accepts two proven type operands. Identical types or
identical underlying types answer true. Complete represented enums compare
their base types and each sub-enum member's name and exact integer value;
enums with unrepresented blank members remain uncovered. Proven unions compare
nil policy and the ordered variant prefix. Different kinds, other distinct
type kinds and unrepresented argument diagnostics remain uncovered. Results
are checker-owned exact Booleans; borrowed input and failure rules are those
of retained builtin checking.
`constant_utf16_cstring` accepts represented exact string operands and returns
a runtime value of its cstring16 hint, when present, or a multipointer to u16.
Its `utf16_cstring_source` is a checker-scoped exact handle to the original
string bytes, retained only on the direct operand and transparent parentheses;
zero means no such evidence. Represented nonconstant or nonstring values with
renderable simple expressions report the reference's constant-string diagnostic;
unrepresented arguments and diagnostics fail closed.
`retained_utf16_cstring_source(checker, operand, output) -> (count, Error)`
copies those bytes, including embedded NULs, into caller-owned storage and
returns the byte count; it does not append a terminator. The checker and operand
must remain live and paired, and the operand must retain a nonzero source handle.
An undersized output returns `Too_Small` without writing; invalid handles or
non-string values return `Invalid_Constant`. The call borrows its inputs only
for its duration, allocates nothing, is deterministic, and permits cancellation
between calls. Lowering must encode the copied bytes as the reference's UTF-16
code units and append a terminating zero; checking itself creates no backing
storage or lowering proof.
Fixed-point multiply/divide and saturating variants accept matching represented
typed integers, including distinct integer types, and a positive constant integer
scale no larger than the selected target width. The result is a runtime value of
that integer type. At widths of at least 64 bits they require both signed `modti3`
and `divti3`, or unsigned `umodti3` and `udivti3`, from the selected runtime
scope, recording runtime-support dependencies in that order when a retention
owner is supplied. Missing or unproved helpers fail closed. Nonpositive or
out-of-range scales representable as target `int`
report the reference diagnostic, including for wider integers, before runtime
dependency lookup. Represented nonconstant or noninteger value scales report the
constant-integer diagnostic, including represented enum and bit-set values.
Other unrepresented inputs fail closed.
The retained `type_bit_set_underlying_type` intrinsic returns an explicit
bit-set backing type unchanged, or the unsigned basic type matching the
target-layout extent of an inferred backing. Non-type and non-bit-set inputs
report at the operand and produce an invalid result; unrepresented bit sets
fail closed.
The retained `type_has_field` and `type_field_type` intrinsics resolve
represented ordinary struct fields, including promoted pointer fields.
Type-valued expressions are consumed from their checked operand.
`type_has_field` produces an untyped boolean; `type_field_type` produces the
selected field type. Nonconstant or non-string field arguments are diagnosed.
Missing fields are diagnosed using the underlying structural type spelling,
including the renderer's abbreviation of structures over 16 fields; other type
domains and unrenderable diagnostics fail closed.
The retained `abs` handler preserves the type of represented basic integer and
floating values and folds constants through the exact-value engine. Runtime
complex64/128 and quaternion128/256 values produce their floating component
type and retain the appropriate procedure-typed runtime helper when an owner is
supplied. Missing or unresolved helpers fail closed. Typed constant results
are checked for representability; failures whose diagnostic is not available
fail closed. Basic nonnumeric values report a diagnostic. Constant complex and
quaternion arguments, smaller runtime forms and unrepresented domains fail closed.
For these numeric builtins an invalid first operand fails closed after its own
diagnostic, because the reference can also report a builtin-domain diagnostic.
An identifier resolves the symbol selected by ordinary scope lookup, preserving
shadowing. Installed universe symbols produce their type, constant, value or
builtin operand; other registered constants resolve in their declaring-file
context, with their cached exact values. Registered lexical variables and
parameters use `retained_lexical_operand`, preserving its addressing mode and
shadowing rules; unregistered bindings remain uncovered. Usage tracking and
parameter write/address diagnostics remain the caller's obligations. A
resolved type name produces a type operand using `retained_resolve_type`.
Every successful identifier has use-site provenance; unknown or unsupported
entities fail closed. The blank identifier as a value records the SEM025
finding and returns an invalid operand. Without a diagnostic sink, that
finding instead fails closed as an uncovered construct. An identifier resolving
to a registered import records the reference's bare-import-name error at that
identifier and returns an invalid operand. An unregistered import or a missing
sink fails closed; scratch allocation and diagnostic recording errors propagate.
Parentheses preserve
the child's operand and contextual input while changing provenance to their
own node; errors and uncovered child events propagate unchanged. Numeric,
text, and rune literal expressions produce constant operands with checker-owned
exact values and artifact-owned untyped identities; contextual hints do not
by themselves convert the literal. Literal decoding starts with scratch sized
to the token's byte span; a reader's `Too_Small` retries with larger buffers
up to the source-snapshot byte length. Exact numeric output grows independently
when necessary. Scratch is released before returning and allocation failures
remain errors. A decoded invalid imaginary magnitude
produces an invalid exact component on its specified axis, preserving the
reference's non-reflexive comparison behavior. If creating its type fails, a decoded value
may remain owned by the checker until destruction. An uninitialized literal
produces a value operand of untyped uninitialized type without an exact value;
its consumers must separately check whether that use is permitted. Non-imaginary decimal
exponents outside the exact engine's represented bounds also remain
uncovered; malformed decoder data remains an input error.

The package-private `retained_expression_diagnostic_text` renders identifier,
literal, parenthesized, dot-selector, call and optional-exit expression trees
in reference diagnostic form, normalizing call separators, named arguments
and optional-exit spacing. Call spread markers are omitted, matching the
reference renderer. It borrows
the live tree, matching snapshot and caller-owned output buffer for the call;
it allocates and retains nothing. Text can exceed the source span. Unsupported
forms and expression/list traversal depths of 64 or more return `Invalid_Kind`,
malformed handles or shapes return `Invalid_Value`, and insufficient output
returns `Too_Small`.
On failure the buffer may contain a partial prefix. This renderer does not check
or resolve the expression; callers must separately establish its semantic facts.

`retained_report_nonvalue` records the type-as-value or no-value-call finding
for an expression whose caller has established that classification. It borrows
the input tree, snapshot, expression node, sink and scratch only for the call;
temporary text uses scratch and is released before return. A missing sink or
unrenderable spelling remains uncovered; allocation, syntax and diagnostic
failures propagate. Results are deterministic and cancellation is between calls.

The implicit `context` operand uses the caller's explicit availability and
enclosing procedure signature; unknown availability fails closed. Outside a
procedure it records the reference error and returns an invalid operand. In a
procedure it resolves the runtime `Context` identity from the injected runtime
scope and returns a context operand; unavailable context additionally records
the reference error while retaining that operand for recovery. A missing
runtime type or a required but absent diagnostic sink fails closed. The
statement checker must establish availability before checking a `context`
assignment's left side, including parenthesized forms. The
package-private `retained_expr_context` borrows the validated input and node for
the call, retains no input storage, and propagates runtime lookup and diagnostic
recording failures.

Package selectors with an identifier import base and `.` look up only direct
members of the imported package. Exported, registered constants use declaration
resolution, resolved type entities retain their type, and intrinsic entities
retain their builtin ID. Successful operands use the whole selector as
provenance. After complete collection of the target package, a missing member
with at most one close spelling records the reference diagnostic at the whole
selector, with the single suggestion if present. A known private member instead
reports that it is not exported.
The caller must supply a fully collected package scope, including active
conditional declarations and imports. At least one target file scope must
appear in `declaration_files`, distinguishing source-backed packages from
virtual packages with partial inventories; this is not itself a completeness
proof. Collection-time guarded lookups, builtin and intrinsic packages, using
edges in the target scope, non-ASCII names, multiple suggestions and absent
diagnostic sinks remain uncovered.
The retained type resolver accepts a selector at any nested type position by
checking it through the expression dispatcher; only a type-valued result supplies
the artifact-owned type handle. Other results remain uncovered. Selector lookup
and dependency recording retain their ordinary expression semantics.

When `retention_owner` is nonzero, successful resolved identifier and package
member references, including nested type names, record a `.Reference` dependency
on the actual declaration symbol, with the identifier or member span. Universe and intrinsic operands
are not recorded; unresolved or invalid operands do not produce an edge. The
package-private `retained_reference_dependency` borrows the validated input
and source span and requires a declaration symbol in the checker's artifact.
It appends through the artifact's retention API and propagates allocation and
other recording errors. A zero owner is a no-op. These records are partial
evidence, not a complete reachability graph.

Field selectors also support value, variable and context operands of retained
struct types and pointers to them. They resolve non-private variable fields,
including members promoted through `using` structs, pointers and arrays.
Selecting through a pointer at any step or from a variable produces a
variable; direct selection from a context preserves context addressing, and
selecting from another value produces a value. The selected symbol
and field type belong to the artifact, and provenance is the outer selector.
The lookup path is allocated from input scratch and released before return;
it is not retained in the operand.
Constant struct selectors project checker-owned exact elements along proven
non-indirect field paths. An empty compound produces the reference's invalid
exact value; it is available only as the direct operand of a type-only query,
including transparent parentheses, and otherwise remains uncovered. Constant
selectors on other aggregate kinds, private paths and other struct selector
forms are uncovered.
The same selection rules cover direct retained bit-field values and pointers.
The returned symbol identifies the selected field, but `Variable` mode does
not make a bit-field field addressable. Assignment consumers must separately
use the field's bit width and the reference's representability rules, while
address-of consumers must reject taking its address. Both direct and promoted
bit-field selections require these checks; the selector result alone does not
authorize assignment, address-taking or lowering.
Single-component selectors `x`/`r`, `y`/`g`, `z`/`b` and `w`/`a` on
fixed arrays of one through four elements resolve only when the component is
within bounds and its element type is proven. Aliases and one pointer layer
are followed; a pointer yields variable addressing, while a direct array
preserves value, variable or context addressing. The resulting operand has
the element type, zero symbol (the component is synthetic), and whole-selector
provenance. Array component and swizzle selection requires a proven base
type. Two- through four-component swizzles of fixed arrays require all
components to use the same coordinate or colour naming family and lie in
bounds. They return swizzle-value or swizzle-variable mode, with an array of
the selected length; a matching expected array type takes precedence only
when proven, then the original array identity when lengths match. Context
operands, invalid swizzles and missing components remain uncovered. Swizzle
assignment and addressability require separate consumer checks and this
result does not authorize lowering.
Dynamic-array and map values expose an `allocator` component of the explicitly
injected runtime `Allocator` type. Proven array and allocator types are
required; aliases, distinct wrappers and one pointer layer follow the same
addressing and provenance rules as array components. Missing runtime identity
remains uncovered.
Other missing selectors on proven slices, dynamic arrays, fixed-capacity
dynamic arrays and maps report at a simply rendered value base using the
proven type spelling, including aliases, named types and one pointer layer.
Composite type spellings with unsupported or unproven nested names remain
uncovered.
Missing selectors on proven boolean, integer, floating-point, string, cstring
and UTF-16 string values report at a simply rendered base with the proven type
spelling, including aliases, named types and one pointer layer. Unrenderable
types and bases remain uncovered.
Missing selectors on proven named unions and one pointer layer report with the
named union or named-pointer spelling at a simply rendered value base.
Anonymous or unrenderable union identities remain uncovered.
Runtime `any` values expose synthetic `data: rawptr` and `id: typeid`
components. Typed `any` aliases and one pointer layer are followed with the
same addressing and provenance rules as array components; other names are
uncovered. A component of a registered mutable lexical variable, a proven
writable-indirect value, or a pointer to `any` carries writable provenance for
assignment. Immutable direct values do not. The artifact owns the newly created
component type handle.
Runtime typed quaternion values expose synthetic `w`, `x`, `y`, and `z`
components of `f16`, `f32`, or `f64` for quaternion64, quaternion128, and
quaternion256 respectively. Aliases, completed distinct types, and one pointer
layer are followed with the same addressing and provenance rules as array
components; other names, `xyz`, and constant quaternion values remain uncovered.
The artifact owns the component type handle; checking does not authorize lowering.
An explicit selector on a complete retained enum type, or an implicit selector
with such a type as its hint, resolves a direct enumerator and returns its
artifact-owned type and checker-owned exact value. An underlying enum hint also
accepts a member with the same underlying enum and preserves its nominal type.
An absent member of a complete retained enum type, or a selector on another
proven type, reports the reference's type-selector error at a simply rendered
identifier, qualified selector, or parenthesized type base. Qualified bases
are rendered from identifiers, dots, and parentheses without whitespace;
other token kinds, incomplete types, unrenderable bases or a missing diagnostic
sink remain uncovered.
An absent field of a proven, named ordinary struct, after lookup of all
promoted `using` fields, reports at a simply rendered value base when no
direct-field suggestion is needed, or when ASCII spellings yield one close
direct-field suggestion. Promoted names are not suggested. One pointer layer is
supported and has no suggestions. Multiple suggestions, ambiguous spelling and
unproven fields remain uncovered.
The package-private `retained_enum_selector` borrows the input, node and member
spelling for the call. The node must describe `input.node`; the enum type is an
artifact-scoped handle. It uses that outer node for provenance and resolves the
type through named wrappers. In a complete named or renderable underlying enum context, an absent implicit
member reports the reference diagnostic at its name when the ASCII member names
have at most one close suggestion. Other missing members, incomplete or unsupported
types report uncovered; handle and allocation failures propagate. When the input has
a retention owner, the resolved enumerator is recorded as a reference dependency
at the selector's span.
An implicit selector without a hint records the reference diagnostic at the
written name, or fails closed if the sink is absent. An implicit selector
hinted by a proven non-distinct enum-based bit set records the reference's
enum-to-set error and composite-literal suggestion, regardless of member lookup.
Distinct bit sets follow their own nominal type rules.
An implicit selector
hinted by a non-distinct typed basic type, a proven nominal distinct or struct
type, or a proven pointer or collection with renderable element types records
the reference invalid-type diagnostic at the written name, without accepting it as a value;
a missing sink fails closed and recording failures propagate. A selected enum
member whose recorded type is not identical to the expected enum type remains
uncovered, including incomplete named-member bindings and unresolved named
type hints.
The package-private `retained_selector_underlying` borrows its artifact and
returns an artifact-owned underlying type handle without allocating; unresolved
named types report uncovered, while invalid handles propagate.
A retained union hint recursively selects a member when exactly one variant
resolves it, returning the selected complete enum's operand and recording its
reference dependency. An ambiguous nested union contributes no match to its
parent; a proven union with no unique outer match reports the reference
invalid-type diagnostic at the selector name when its type can be rendered.
Incomplete variants, excessive depth, unrenderable union types and legacy union
policies fail closed. Other implicit-selector type rules
remain uncovered. Comparisons
accept operands of the same complete retained enum type, folding constants
through exact comparison and yielding an untyped boolean. If exactly one
comparison operand is a direct or parenthesized implicit selector, its hint
is inferred from the opposite complete enum operand, which is checked first
when the implicit selector is on the left. Equality and inequality also infer
from an opposite proven comparable union value when the resolved enum is a
direct, unique union variant; nested variants and non-comparable unions fail
closed. An unhinted runtime conditional
similarly infers a single implicit enum branch from its opposite branch.
An explicit matching enum hint allows both conditional branches to use it.
Membership checks the right operand before the left, and uses the retained
bit-set element type as the left operand's hint and assignment destination.
Bit-set assignment findings use the unparenthesized left operand's provenance;
map membership preserves the written operand.
For proven runtime operands, `in` and `not_in` return a nonconstant untyped
boolean; one pointer layer to a bit set is accepted. Constant enum membership
in a constant retained enum-element bit set folds to an untyped boolean. The bit set's exact integer is a
nonnegative bit mask, indexed from the enum's minimum for inferred backing and
from zero for explicit backing. A direct or parenthesized implicit left
selector obtains its enum hint from the checked right operand. Constant folding
requires matching enum identity and an ordinal inside the declared bit-set
bounds; unsupported value kinds, out-of-range constant keys, and unrepresented
membership domains fail closed. A proven map or pointer-to-map accepts a key
checked and assigned against its key type, returning a nonconstant untyped
boolean. Map membership records the selected inline or dynamic runtime helper
dependencies, except in bedrock mode; missing helpers and unrepresented key
conversions fail closed. Invalid key assignment uses the map-specific
`in`/`not_in` context. A runtime typed integer used as a key for a complete
enum-element set or enum-key map records the assignment error with nominal
type spelling when both spellings and the expression can be rendered;
distinct enum keys likewise report a mismatch, with the direct-cast suggestion
when their complete underlying enum types match. Ambiguous spellings and other
unrepresented conversions fail closed.
The checker borrows input and operand
storage for the call, uses the supplied scratch allocator for integer
arithmetic, and stores folded booleans in checker-owned exact storage; allocation
and handle failures propagate. It is deterministic with cancellation between
calls. This checking creates no lowering or runtime-effect evidence.
Other implicit comparison and unhinted conditional inference cases fail
closed. Runtime conditional branches check calls against the same deferred-free
callee proof as `or_else` fallbacks; unproved or deferred callees fail closed.
`retained_complete_enum_operand` borrows the artifact and operand,
allocates and retains nothing, and returns whether a value, variable, context
or constant has a complete retained enum type through named wrappers;
invalid handles propagate. A unary operator whose child is invalid fails
closed because the reference can add an enclosing recovery diagnostic.

Standalone `#assert`, `#defined`, `#config`, `#exists`, `#load`, `#load_hash`,
`#load_directory`, `#load_or`, and unknown basic directives record their
reference error at the hash token and return an invalid operand. They allocate message scratch
only for the call; a missing sink fails closed and recording failures propagate.
Standalone `#caller_expression` outside a parameter declaration records its
reference error at the hash and returns a string-typed value; parameter-default
contexts follow the default rules below and a missing sink fails closed. Outside a parameter declaration, a
zero-argument `#caller_expression()` returns a string-typed value, and one
non-identifier argument records the reference error at that argument and
returns the same value. Identifier arguments and multiple arguments fail closed.
`Retained_Check_Input.source_location_policy` explicitly supplies the selected
reference's source-location mode; its zero `Unknown` value never assumes a
default. `source_location_files` borrows a mapping from snapshot file IDs to the
exact normal-mode UTF-8 path bytes observed by the selected reference, across
all declaration files consulted by the call. The driver owns the mapping and
must keep it stable during the call; paths are not canonicalized or otherwise
normalized by the checker. A missing file mapping fails closed, and duplicate
or empty mappings for the selected file are invalid. For `#file`, `Normal`
returns those exact bytes, `Filename` returns their final slash-separated
component, and `None` returns an empty string. For `#directory`, `Normal`
returns the prefix through the last slash or backslash, `Filename` returns
the final slash-separated component of that prefix, and `None` returns an
empty string. For `#line`, `Normal` and
`Filename` return the hash token's one-based source line and `None` returns
zero. These are untyped checker-owned exact string or integer values. Invalid
positions and allocation failures propagate; lines beyond signed 32-bit range
fail closed. `Unknown` and `Obfuscated` fail closed. The pinned Windows
reference's normal file paths use forward slashes; filename mode strips the
directory, while none clears both fields. Corpus path normalization applies
only to documented machine-specific diagnostic paths, never these values.
`#procedure` in an authenticated, directly registered package procedure body
produces an untyped constant string: the declaration name under `Normal` or
`Filename`, and the empty string under `None`. The input must match the
registered body scope, signature, owner, tree and snapshot, and the directive
must be a descendant of that body without an intervening nested procedure.
Unknown or obfuscated location policies and other procedure contexts remain
uncovered. A directive in file/package scope with no enclosing procedure
syntax records `#procedure may only be used within procedures` at the hash;
absent diagnostic storage fails closed. These rules borrow inputs only during
the call, allocate exact values using the checker allocator, retain no source
buffers, perform no I/O, and are deterministic with cancellation between calls.
In a procedure parameter default, `#caller_location` and
transparent parentheses around it use the proven `Source_Code_Location` type
from the selected runtime scope. An explicit type must be identical; other
assignment conversions remain uncovered. The checker records a runtime-support
dependency when an owner is supplied and proves the omitted argument without
inventing a call-site location. Its runtime default proof and source spelling
do not establish lowering or construct the eventual value. Missing runtime
type evidence, other caller-location contexts, `#location`, and other
context-dependent directives remain uncovered.
`#caller_expression`, its zero-argument call, and a call naming a proven
earlier variable parameter provide a string-typed declaration default.
Parentheses around the directive are transparent, but parentheses around its
identifier argument are not accepted by the reference. Invalid or unproven
targets remain uncovered. The stored default remains unproven for calls until
the call-site expression text can be retained; declaration checking does not
invent that text. Omitted defaults on checked ordinary and non-C variadic
calls can capture the referenced positional or named argument, or the whole
call for the bare directive. Missing referenced arguments produce the
reference's empty string. The renderer preserves parentheses and uses the
reference spacing for represented expressions; unrenderable expressions,
spread arguments, arrow receivers and the zero-argument directive call remain
uncovered. The checker copies each captured string into its exact-value storage
and records the call's file-scoped node reference, parameter symbol, and exact
ID. These records and values belong to the checker, survive only until its
destruction, copy independently into generic trials, and roll back together.
They retain no syntax or source pointers and do not authorize lowering.
Capture borrows inputs and scratch for the call, propagates allocation errors,
is deterministic for identical inputs, and permits cancellation between calls.
Runtime-valued parameter defaults require a checked context operand or a
resolved entity rooted outside the parameter scope; arbitrary runtime
expressions and parameter-derived defaults remain uncovered. Procedure
signature checking derives context availability from the written calling
convention, including nested signatures. A bare context is not accepted as a
result default. These checks retain the default proof, not a call-site value.
An explicit nil default is validated with the retained nilability predicate,
including retained basic raw pointers, C strings and `any`, and dynamic arrays.
Its typed-nil marker and written spelling are artifact-owned, and the proof is
checker-owned; calls must recheck the parameter type against that proof.
Non-nilable or unresolved destinations remain uncovered.

Selectors on a checked SIMD value or pointer record the reference's single- or
multi-element extraction error at the base and return an invalid operand.
Missing diagnostic sinks fail closed. Message storage is borrowed from the
diagnostic sink, with temporary scratch allocation; input syntax is borrowed
only for the call. Allocation
and diagnostic capacity failures propagate, and cancellation is between calls.
Selectors on directly represented typed boolean, integer or floating values
record the reference's missing-field error at the base when its expression can
be rendered; named types, aliases, pointers, other basic types, unrenderable
expressions and missing sinks fail closed.

Fixed-array composite literals with an explicit or contextual type, a proven
non-tuple element type (including chains of nonempty arrays), and exactly
the required number of positional values are checked in source order. An
explicit plain `[?]T{...}` infers its array count from positional elements,
provided each is checked as a single non-tuple value. The inferred count is
private to that literal's type resolution; `[?]T` outside a literal remains
uncovered. Unlike parentheses around the whole literal, parentheses around
its written type do not supply an inferred-count context in the reference.
Tagged inferred arrays, empty or keyed inferred literals and tuple expansion
remain uncovered. Each
value receives the element hint and must have the identical element type
after covered untyped conversion, or a proven runtime assignment relation.
Untyped nil uses the assignment checker's nilability proof. SIMD vector
composites use the same element checks and permit fewer elements, with omitted
lanes zero-initialized. If at least one element is nonconstant, the result is a
runtime value of the array or vector type with whole-literal provenance.
Constant arrays and vectors retain ordered checker-owned exact element handles;
the vector type determines its full lane count, including omitted zero lanes.
The element list is copied into generic trial checkers and released on rollback
or checker destruction. Fixed arrays also accept constant integer keys and
integer inclusive or half-open key ranges when they are in bounds and do not
overlap. Mixed untyped numeric interval bounds use the reference promotion order
before defaulting and checking the resulting bounds. Sparse arrays are covered
for basic integer and Boolean elements. Sparse constant arrays retain a zero
exact-value handle for each omitted element, distinct from an explicit zero
value. An omitted index is not a constant array element in the reference;
consumers must not interpret that handle as a value.
Keys and values are checked in source order;
constant entries are retained in index order, and any runtime value makes the
result runtime-valued. Invalid or otherwise unproven keys remain uncovered.
Parenthesizing an entire key range is not transparent in the
reference; parentheses on the range bounds are transparent. Operations that do
not represent compound values remain uncovered. A nonempty short positional array literal whose array count
fits in a signed 64-bit integer checks all its elements first; if all are
covered and a diagnostic sink is supplied, it records the reference count
error at the literal span and returns an invalid operand. With no sink, it
remains uncovered. Empty arrays, excess vector elements, other keyed values, tuple expansion,
assignment failures and other unrepresented composite forms fail closed.
Explicit type resolution records written type dependencies for the retention
owner; element checks record their own dependencies. The caller supplies
contextual type hints and is responsible for dependencies from their written
declaration or type expression.
Positional slice composites with the same supported element types use the same element
checks and produce a runtime slice operand when any element is nonconstant;
empty and wholly constant slices whose element type can be constant retain
ordered exact element handles. A slice of `any` is runtime-valued even when
empty. Union and raw-union element constantness remains uncovered; this
classification does not establish lowering or slice storage lifetime.
Proven enum- or range-based bit-set composites similarly check positional values
against their element type, using its underlying type as the expression hint,
including for implicit enum selectors. Invalid selectors and represented typed
enum-element assignment mismatches retain their diagnostics, and subsequent
elements are still checked. Constant elements
must be in range: enum sets use the enum minimum, or zero with an explicit
backing, while range sets use the declared lower bound. Constant-only and empty
sets produce an exact integer mask using the exact-value engine; duplicates are
idempotent. Masks exceeding the bounded scratch buffer remain uncovered.
Any nonconstant element yields a runtime value after all constant elements are
validated. Out-of-range constants, keyed elements, direct binary `|` elements
requiring the reference's suggestion, and failed conversions remain uncovered.
Checking borrows the tree, hint and readers for the call and retains no source
buffers; child exact conversions use checker-owned values.

An empty composite with a proven union type yields a checker-owned constant
compound value of that exact type, including tagged, shared-nil, no-nil and
empty unions. It does not fabricate a nil exact value or establish comparison
or lowering semantics. Nonempty union composites remain uncovered.

Struct composites with an explicit or contextual proven struct type produce a
constant compound operand when empty, including for raw unions and empty
structs. The checker stores an empty element list, not synthesized field zeros;
constant field projection remains uncovered. A missing or unproven type remains
uncovered. Nonempty retained non-SOA, non-raw-union struct composites cover
positional initialization of every non-private, nonblank supported field and
direct keyed initialization of such fields. At least one nonconstant value
permits a subset of keyed fields; constant results require every field and retain
exact elements in declaration order. The caller must supply a completed struct type.
For too many positional values, an available diagnostic sink receives the
reference error at the first excess value after all preceding literal values
have been checked and converted; the excess value is not checked. A nonempty
short positional literal without `#all_or_none` records the reference error at
the closing-brace point after all its literal values are checked and converted.
Missing sinks and nonliteral preceding values remain uncovered.
Keyed elements are checked in source order; duplicate, unknown and promoted
keys remain uncovered. Nonempty composites with fields with recorded defaults,
attached legacy aggregate policies, tuple elements, partial positional
initialization and partial keyed constant structs remain uncovered. A partially
keyed `#all_or_none` struct also remains
uncovered; supplying every field satisfies its policy. `#simple` does not alter initialization.
Field types are copied into call-local scratch before
checking elements, in source order; converted exact values belong to the
checker, and the result type belongs to the artifact. Allocation and child
errors propagate and neither source storage nor scratch is retained.
The package-private `retained_composite_basic` classifies an artifact-scoped
field type without allocation or retention and propagates invalid-handle
failures. `retained_composite_element` checks one child with that field's
expected-type hint and returns its operand only after a supported conversion
and type-identity check; unsupported results report an uncovered event on the
outer composite. It borrows input and source for the call and follows the
expression checker's exact-value, allocation and diagnostic lifetimes.

Call dispatch routes a direct `#config` directive by its parsed name to
`retained_decl_config`, including when whitespace follows `#`. For `#config`
`#defined`, and `#assert`, it diagnoses incorrect argument counts at the call.
For `#assert`, the first argument is checked before the arity diagnostic when
present; uncovered checking or unproven error recovery fails closed. A missing
sink fails closed. `#load`, `#load_hash`, `#load_directory`, `#exists` and `#hash`
diagnose wrong argument counts without checking operands. Their finding points
at the first argument, or at the closing parenthesis when there is no argument;
`#exists` always points at the closing parenthesis. Other semantics of these
directives are independent of this count check. A correct-arity `#defined` with its reference-required
identifier or selector grammar reports the reference procedure-only error when
the current file or package scope and tree prove it is outside a procedure.
Otherwise it remains uncovered without complete scope and definition-usage
evidence. Parentheses are transparent; the argument is not evaluated before
either its grammar diagnostic or this context diagnostic. Non-identifier and
non-selector forms produce a grammar diagnostic when their reference syntax
description is known, and otherwise fail closed.
`#panic` checks its first argument before an arity diagnostic. A represented
nonconstant or non-string operand receives the reference constant-string
diagnostic. `Retained_Panic_Policy` is explicit selected-build evidence:
`Unknown` attests nothing, `Ignore` attests ignored compile-time panics and
`Report` attests normal reporting. `panic_policy` is copied from program to
nested check inputs. Under `Ignore`, a constant-string panic returns a
diverging no-value operand; its following-statement checks remain active. Under `Report`,
when file or package scope and source ancestry prove no enclosing procedure,
a constant byte string without a newline reports its text at the call; a NUL
ends the reported text. A proven named top-level procedure body additionally
reports its reference signature note using its authenticated procedure handle.
Other procedure contexts, multiline text, unknown policy and unsupported
string representations fail closed.
`#partial` composites delegate ordinary array, slice and struct values to the
same expression checks, preserving their type, mode and dependencies and using
the directive's provenance. Enumerated arrays and other results fail closed.
For the file directives, a correct-arity call checks the path operand before
filesystem access; `#load_hash` then checks its hash-name operand. A checked
nonconstant value or non-string constant is diagnosed at the argument when the
reference type spelling is known. The latter `#load_hash` diagnostic uses the
path operand's type spelling, as observed from the selected reference.
Other operand kinds and unsupported exact string representations fail closed.
`#hash` performs the same ordered constant-string checks as `#load_hash`.
For `adler32`, `crc32`, `fnv32`, `fnv32a`, `fnv64` and `fnv64a`, it returns
the reference-compatible unsigned hash as an untyped exact integer. Other
algorithm names remain uncovered. Hashing uses the exact input bytes, borrows
the checker-owned operands for the call, allocates only its result, and is
cancellable between calls.
`#load_hash` reads through the same file capability after checking both
arguments, diagnoses proven read failures before considering the hash name,
and hashes the retained bytes with the same supported algorithms.
With a known file-reader result, `#exists` returns an untyped constant boolean:
true for `Found`, false for `Not_Found` or `Permission`. Invalid or unsupported
path-resolution evidence remains uncovered.
`#load` checks its optional explicit type or contextual type before reading.
It accepts proven string types and slices of proven load-safe scalar or array,
SIMD and matrix elements, retaining the supplied type; an invalid contextual
type instead selects `[]u8`. An unproven type or invalid explicit type fails
closed. On `Found`, the checker copies the exact file bytes to its own
constant storage, retaining no reader buffer. On a proven missing or
permission result, it records the reference diagnostic at the directive's
hash, using the provider's resolved path. `Too_Small` retries with the
provider's required byte capacities; impossible counts fail as invalid input.
The package-private
`retained_expr_assert` checks a direct `#assert` call whose condition is a
constant boolean, optionally followed by a string literal (including a
parenthesized literal). It checks the condition without a type hint and returns
a checker-owned exact boolean with an artifact-owned untyped bool type and call
provenance. False conditions report the reference assertion at the call when
both argument spellings are representable as single-line simple expressions
and a diagnostic sink is present. An authenticated named top-level procedure
adds its exact reference signature note; unproven procedure context and
unrepresentable spellings fail closed. Nonconstant
conditions and other messages fail closed rather than omit their required
diagnostics, except that a checked
nonconstant or nonboolean value and a nonliteral message receive their
reference diagnostics when their expression spelling and a sink are available.
The condition is checked first, and a message is inspected only after a
constant boolean condition has been established. Message parentheses are
transparent. It borrows the input tree
and snapshot during the call, uses the expression checker's allocation and
diagnostic behavior, and is cancellable between calls. Other direct directive
calls remain uncovered. Ordinary call dispatch checks the callee
without a result-type hint. After a successful callee check, a resolved builtin
operand is routed by its stored ID to `retained_check_builtin_after_callee` with
the original call input; argument checking belongs to that builtin. The public
direct builtin entry remains conservative. The package-private
`retained_check_builtin_callee` uses the resolved builtin symbol to diagnose
the replaced `expand_to_tuple` spelling before dispatch. It borrows the input
and argument list, records no diagnostic for mixed named and positional
arguments, and fails closed when the resolved identity or required sink is
absent, or when the callee is not an identifier, selector, parenthesized form,
or a constant `when` whose two branches have such forms. It propagates syntax,
symbol and diagnostic failures. An invalid callee
fails closed because argument checking can add reference recovery diagnostics. A
value or variable with a retained, non-variadic procedure type whose calling
convention is valid for the supplied target can be called with the exact number of positional and named
arguments. Named arguments follow positional arguments, name distinct
parameters, and may be reordered. Each argument receives its parameter's expected-type hint; covered
arguments must have the identical type after representable untyped conversion,
except that pointer and multipointer values may be assigned to non-distinct
`rawptr` parameters. This applies to fixed and variadic elements and expanded
tuple elements without boxing. A proven single-pointer or multipointer value
may also bind the opposite pointer kind when their element types are identical,
including distinct pointer wrappers, for resolved non-polymorphic calls. Group
trial ranking remains separate. Matching-width typed floats also bind complex
and quaternion parameters, including distinct numeric wrappers. An untyped `nil` value also converts to a
proven nilable parameter type, including named and variadic arguments; other
nil conversions fail closed.
Unknown and duplicate names are diagnosed at their whole named argument after
all argument expressions check without findings; duplicate values receive the
parameter hint but are not converted. This also applies to proven `#any_int`
parameters. A missing parameter is reported first.
Binding failures with more than one missing parameter fail closed because the
selected reference's recovery order can vary. Without a missing parameter,
the declared result type is preserved for surrounding error recovery; a missing
parameter produces an invalid operand. Diagnostic recording failures roll back
this call's binding and missing findings.
Too many positional arguments to a fixed signature are diagnosed after all
arguments check without findings. The expected count is a range from required
parameters to all parameters when defaults exist; each default must have a
current checked proof. The actual count includes expanded tuple values.
When a positional argument follows a named argument, the first such argument
is diagnosed before checking any argument or comparing argument counts; the
result is invalid. Variadic signatures must first pass the proof checks below.
The diagnostic spans the positional expression, excluding a
spread marker. A missing sink fails closed and recording errors propagate.
For an arrow call through a checked procedure-valued field, the receiver is
checked once and reused as the first argument. This applies when the fixed,
non-variadic signature has supplied or proven defaulted arguments and the
receiver already matches its first parameter. Positional and named explicit arguments
receive their expected types; when all explicit arguments are named, the first
parameter must have a non-blank name. Spread, unproven defaults, invalid binding, and
mismatched receiver arguments fail closed. The selector borrows the checked
operand only for this call and does not retain it.
For an integer `#any_int` parameter, a nonconstant checked integer or enum
argument may differ in type. This includes named arguments, fixed parameters
of variadic calls, and tuple elements. Differently typed constant integer or
enum arguments are accepted only when their exact value is representable in
the parameter type. Enum parameter conversions and unproved constant
conversions remain uncovered.
Ordinary variadic calls with proven signatures, proven defaults, and no
parameter modifiers other than `#any_int` bind each required parameter once, and zero or
more positional variadic elements using the element type as their expected type. A final spread
argument instead binds one slice of the declared variadic slice type; a named
variadic argument also binds that slice type. Positional tuples expand across
the fixed and variadic parameters in order. Unbound fixed parameters use proven
defaults, including those after a non-final variadic parameter; those trailing
parameters are bound by name or by their defaults, not by positional elements.
After the supplied arguments check without findings and bind
distinct parameters, an available sink receives the
reference error for the first missing fixed parameter at the call span; the
result is invalid. Unknown and duplicate named bindings are checked and
diagnosed with the same ordering, result recovery and rollback rules as fixed
calls. A named variadic binding after positional variadic elements or a spread
reports the reference conflict at the call span before other binding findings,
with an invalid result; recording failures roll back all these findings.
Named bindings may follow a spread. All values must match after representable
untyped conversion; an integer argument of a different type to `#any_int`
still fails closed pending a retained conversion. Child findings, mixed
element/spread bindings, missing sinks and other unsupported
conversions fail closed. An unspread slice is not a variadic
element unless its type matches the declared element type.
C-vararg calls without defaults use the same checked matching, named binding,
conflict and missing-parameter diagnostics for fixed and named slice arguments,
and check positional variadic elements, including expanded tuple elements,
against their declared element type. A C-vararg spread whose argument is a checked matching slice and whose
other required arguments are valid reports the reference spread error at the
marker. The callee's resolved symbol supplies the diagnostic name. Other
spread errors, including spreads with binding conflicts, fail closed.
Diverging signatures with no result symbols use the same argument
checks; invalid or stale result scopes remain uncovered.
On successful checking of a resolved callee with no new error diagnostics, a
diverging signature returns `No_Value` with
`Retained_Operand.diverges = true`. The same flag is set for a successful
zero-argument `unreachable` or `intrinsics.trap` builtin call. Unrepresented
panic entities are not inferred by spelling. Parentheses preserve the flag;
value-requiring conditional and automatic-cast expressions reject no-value
children rather than claim divergence. This evidence does not authorize
removal of a trap or other runtime effect.
Optional-result signatures fail closed before argument matching until call
checking can retain and promote their optional operand semantics.
One positional argument may supply all parameters as a multiple-result tuple;
its elements must have identical parameter types in order.
The result is no-value for a void procedure, or a value with the plain result
type or artifact-owned named tuple from `procedure_result_type`. A tuple denotes
multiple result values, not a scalar; consumers must account for its arity.
Binary expressions and runtime/compile-time conditional branches fail closed
on tuple-valued operands rather than treating them as single values.
`or_else` supports checked optional operands with a success value and boolean
or nilable failure status, including multiple-result values or map indices, using the success
type as the fallback hint and producing a value of that type.
Non-boolean, proven non-nilable failure statuses report the reference
optional-value diagnostic at the left operand, then check the fallback.
Unresolved nilability remains uncovered. Diagnostic storage follows the
retained checker's sink contract. An invalid fallback with a newly recorded
error propagates an invalid result without additional fallback or no-value
findings; an invalid fallback without such an error remains uncovered.
An evaluated type fallback reports the reference type-as-value finding and
produces an invalid result. A proven nondiverging, fall-through no-value call
fallback reports the reference call-as-value finding and also produces an
invalid result; unproven no-value expressions remain uncovered.
For any status-only operand and a checked value
fallback, the no-value finding is recorded at the left operand, consuming
an error-budget slot. A union adds the reference type-assertion suggestion,
using an identical expected variant as its hint when present. Unrenderable
expressions or hints remain uncovered. Supported fallbacks pass the retained
assignment proof, including nilability, exact
constant representability, pointer-to-`rawptr`, and scalar array broadcasts.
An independently proven diverging no-value fallback needs no assignment;
its conditional evaluation does not prove that the entire expression diverges.
With a status-only left operand this yields a no-value expression, usable as a
nonterminating statement.
Conversions boxing a fallback in `any` remain uncovered when a retention
owner or no-RTTI policy is present; their type-information dependencies and
policy are not represented by this check.
Uninitialized fallback values remain uncovered. Calls in a fallback require
either a builtin or a resolved direct procedure whose checked declaration
and live source prove no deferred-procedure attribute. Procedure variables,
unmatched or stale declarations, and deferred attributes remain uncovered.
`Retained_Check_Input.conditional_call_tree: syntax.Tree` and
`conditional_call_root: syntax.Node_ID` borrow the tree and subtree root
whose runtime-conditional calls require this proof. A zero root disables the
context; the conditional tree can differ from `tree` during cross-file declaration resolution.
Otherwise the caller must supply a live tree and a valid root in that
tree for the duration of checking. The context applies only to descendants in
that tree, not to declaration resolution in a different tree or outside that
subtree. Invalid ancestry reports an error.
Nested fallback calls are checked independently and unknown callees fail closed.
Other optional values, unproved status types, and mismatched or unsupported
conversions remain uncovered.
Type assertions diagnose constant or untyped operands before resolving the
asserted type when the operand spelling can be rendered by
`retained_simple_expression_text`. These findings require a diagnostic sink;
explicit assertions of proven values or pointers to `any` to a proven type
produce an optional-ok operand of that type. They record its type-info
dependency and, unless type-assertion checks are disabled, both context-appropriate
runtime assertion helpers. Unknown context, unavailable helpers and disabled
RTTI remain uncovered. Explicit assertions of represented unions or pointers to unions accept a
proven identical variant and retain type information for both the original
operand type and the variant. Nonvariant and inferred assertion types remain
uncovered.
For a supported fixed procedure call whose provided positional and named values
bind distinct parameters with matching types, an available diagnostic sink receives the
reference error for the first missing parameter at the call span; the
resulting operand is invalid. Provided multiple-result tuples expand in order
when their element types match the corresponding positional parameters or
qualify for the checked `#any_int` conversion above.
Unbound parameters with a checker-proven default are satisfied by
that default; the first remaining unbound parameter receives the missing
diagnostic. Default proof must still match the symbol, type and artifact-owned
constant, nil, or runtime marker. Tombstones without proof, unchecked defaults, stale proof, and unsupported
parameter modifiers fail closed. With no sink a missing diagnostic is uncovered.
A fixed non-polymorphic procedure with no parameter defaults and too many
positional arguments records the reference count error after all arguments
check as ordinary values, counting the elements of tuple-valued arguments.
Its parameter and result types must be proven, and a
missing sink, unrenderable callee or child diagnostic fails closed. Message scratch is
borrowed for the call and recording or allocation failures propagate.
Other arity mismatches, invalid or unsupported spread arguments,
unsupported conversions, polymorphism and other tuple argument expansion fail closed. Odin-convention calls require
proven available context and a resolved injected runtime `Context` type;
unknown or unavailable context fails closed. This expression
result alone does not establish call effects, dependencies or liveness roots.

Index and slice dispatch checks constant strings with constant, representable
integer bounds, using UTF-8 bytes for `string` and UTF-16 code units for
`string16`. Index results are typed `u8` or `u16`; slices retain the underlying
string type and copy their exact contents into checker-owned storage. Missing
slice bounds select the corresponding endpoint. Negative or out-of-range index
findings are copied to the diagnostic sink, but remain uncovered because the
reference's error-recovery operand can cause additional enclosing findings.
For constant strings and addressable fixed arrays (including pointers), known
nonnegative integer slice bounds beyond the inclusive length record each
reference-shaped finding in source order when the bound can be rendered by
the expression renderer. The bounds are clamped to that length before checking
order; reversed known integer bounds also
record the order finding, including for runtime slices and strings with unknown
length. These findings remain uncovered because surrounding error recovery can
produce further diagnostics. Multiple findings are rolled back if recording
fails. Other invalid index/bound operands and unsupported slice bounds remain
uncovered. Other indexing and slicing rules are not implied by this contract.
The package-private `retained_index_convert` borrows the input and operand for a
call, converts an untyped index to target `int` using the operand algebra, and
leaves a typed index unchanged. It propagates conversion and allocation errors.
Runtime indexing supports value and variable arrays, slices, dynamic arrays,
strings and pointers to those forms, with constant, value or variable integer
indices.
Array elements are variables only when the base is addressable or indirect;
slice and dynamic-array elements are variables, while string elements are
values. Array indices carry writable-origin evidence for an already-proven
base, a symbol-free indirect base, a matching registered lexical variable,
a resolved writable global, or a matching registered lexical value when indirect. Slice and dynamic-array
indices carry it for an already-proven base, a symbol-free value, or a matching
registered lexical value or variable or resolved writable global. Other named origins remain readable
without authorizing assignment. With bounds checking enabled, known constant
indices must be nonnegative except on multi-pointers and, for fixed arrays,
in bounds. Invalid or unsupported indices remain uncovered; no compile-time
finding is claimed for runtime bounds in this subset.
Proven multi-pointer indexing also yields an element variable. Its writable
indirect evidence requires either a symbol-free pointer value or a matching
registered lexical operand or resolved writable global; a named origin without
that proof remains readable but does not authorize an assignment.
Runtime map indexing accepts a value or variable map, including a pointer to a
map, when the map type and key validity are proven. The key is checked with
the declared key type as its hint and must have the identical type after
covered untyped conversion. It returns a `Map_Index` operand of the map value
type with the whole index expression as provenance. Unsupported key conversions
remain uncovered.
Runtime slicing of these types returns a value; arrays must be addressable or
accessed through a pointer. Successful known bounds must be nonnegative,
ordered, and within a fixed array where applicable. Other runtime slice forms
fail closed.
Two-coordinate matrix indexing accepts a value or variable matrix, including
a pointer to a matrix, when its type and both integer coordinates are proven.
Known coordinates must be within their respective dimensions. An indirect or
variable base yields a variable operand; other bases yield a value. This does
not establish writable-origin evidence, and invalid or unsupported bases and
coordinates remain uncovered.
Single-coordinate indexing of a proven runtime matrix returns an array of
columns for row-major storage or rows for column-major storage. Its index is
bounded by the corresponding number of rows or columns when bounds checking
is enabled. Addressing mode follows the matrix base and pointer indirection;
it does not establish writable-origin evidence.
A proven multi-pointer, or pointer to one, retains its multi-pointer type when
the upper bound is omitted; with an upper bound it produces a slice of the
element type. Unrepresented bounds remain uncovered.
The package-private `retained_runtime_bound` checks and converts one explicit
bound without a contextual hint; it returns its nonnegative constant value and
`known=true`, or `known=false` for an integer runtime value. With explicit
unbounded policy it also returns `known=false` for integer constants that do
not fit the nonnegative count representation. It borrows inputs for the call,
uses checker and scratch storage for conversion, propagates child errors and
recorded findings, and reports unsupported bounds as uncovered.

Dereference checks its operand without an expected type. A regular pointer to a
non-union target produces a variable operand of its element type with writable
indirect evidence; invalid
operands propagate. Dereferencing a type or an ordinary basic value records the
reference-shaped error at the operand when its spelling is available, otherwise
the operation remains uncovered. Union targets and other pointer forms remain
uncovered.

Explicit `cast` resolves its type first and passes it as a hint to the operand.
Representable untyped basic numeric and boolean constants convert through the
exact engine into the requested basic type, including distinct and named
wrappers, retaining that requested type. Untyped string constants convert
through the same engine to string, C-string and UTF-16 variants, including
distinct wrappers; exact values retain the engine's UTF-8 or UTF-16 representation.
Representable typed integer constants
also convert between integer types through the exact engine. A call whose
callee is a type and has one argument uses the same covered conversion rules;
unsupported arities, argument forms and unrepresentable values remain uncovered.
An authenticated nonconstant operand supplies nonconstant-origin evidence
for the resulting runtime value in both cast and type-call forms.
Identity casts on typed basic boolean,
integer, and float operands preserve constants and yield non-addressable runtime
values. Nonconstant typed boolean and integer operands, including distinct
wrappers, can be cast to another such type and produce a non-addressable value.
An untyped nonconstant boolean, such as a runtime comparison, can likewise be
cast to a typed boolean or integer.
Nonconstant native `f16`, `f32`, and `f64` values, including distinct wrappers,
cast among these float types as non-addressable values. Conversions from `f16`
retain the `gnu_h2f_ieee` and `extendhfsf2` runtime procedures; conversions to
`f16` retain `truncsfhf2`, `truncdfhf2`, and `gnu_f2h_ieee`. These helpers are
required roots and, when an owner is supplied, runtime-support dependencies,
in reference order. Missing or unproved helpers leave the conversion uncovered.
Other floating formats and constant nonidentity conversions remain uncovered.
Proven nonconstant single-, multi-, and raw-pointer values can also be cast
among those pointer types or to and from `uintptr`, including distinct
wrappers. Proven integer-backed pointer constants can be cast among those
pointer types or to and from `uintptr`, preserving their exact value after
checking it fits the injected target's pointer width. Other integer-pointer
conversions remain uncovered.
Nonconstant `cstring` and `cstring16` values also cast to and from raw pointers
or single/multi-pointers to `u8` and `u16`, respectively; distinct pointer
elements and constant string operands remain uncovered.
Nonconstant `cstring` to `string` and `cstring16` to `string16` conversions,
including distinct wrappers, retain their matching runtime helper as a
runtime-support dependency when an owner is supplied, without creating an
unconditional root. A missing or unproved helper leaves the conversion uncovered.
Nonconstant slices with identical `u8` elements cast to `string`, `string16`
or `cstring16`, and slices with identical `u16` elements cast to `string16`.
Distinct slice and destination wrappers are preserved, but distinct element
types and constant slice operands remain uncovered. The resulting value is
non-addressable; no runtime helper is implied by these conversions.
Explicit identity casts fail closed when cast vetting is requested or the
file has a tag that could alter vetting. `auto_cast` preserves its checked operand
without a hint; with a hint it supports the same constant and identity conversions,
but does not perform explicit-cast vetting.
The package-private `retained_cast_value` borrows its inputs for the call and
returns a converted operand or uncovered when its rules or vet policy are unknown.
For runtime scalar values, casts between string types and numeric or boolean
types instead record the reference error at the operand, preserving nominal
source and destination spellings; a missing sink leaves the case uncovered.
The package-private `retained_cast_untyped_constant` borrows its inputs for
the call, allocates converted values in checker-owned storage, and reports
unsupported or unrepresentable conversions as uncovered rather than emitting
an incomplete finding. Transmuting an untyped constant records its diagnostic;
transmuting a typed basic constant to the identical type preserves its exact
value. A nonconstant typed value of proven non-tuple type transmutes to a
proven destination with the same target-explicit byte extent, yielding a
non-addressable value. Size mismatches and unproven cast-vet policy stay
uncovered; file tags with proven non-vet behavior do not block checking.
Other casts and transmutes remain uncovered.

For unary `+`, `-`, `!`, and `~` over supported basic operands, expression
dispatch checks the child first and folds constants through the exact engine.
Results keep the outer node as provenance; nonconstant results have value mode
and no entity or exact handle. `!` produces an untyped boolean result.
Address-of checks its child without a contextual type and produces a value
of artifact-owned pointer type for a variable with a proven concrete type,
excluding bit-field members. A checked composite literal with a proven concrete
type is also addressable, including through parentheses, regardless of whether
its elements are constant. The pointer is nonconstant and retains expression
provenance; a named constant containing a composite is not thereby addressable.
A checked map index instead yields an optional-ok pointer to the value type.
Unrepresented addressability and diagnostics fail closed. Later graph
composition and lowering must preserve temporary storage and address escape.
Applicable source findings are copied to the caller's diagnostic sink. When
a required expression spelling, type rule, or exact result is not supported,
dispatch reports an uncovered construct instead of fabricating a finding.

Binary dispatch checks supported scalar operands, promotes untyped numeric
identities, validates operator categories, and folds constants with the exact
engine. Comparison and logical results have untyped boolean identity.
For represented ordinary binary operands, a checked typed left operand supplies
the right operand's contextual type; an untyped left operand does not invent a
typed hint. Implicit-selector evaluation retains its separately checked order.
Identical proven bit-set operands support `+`, `-`, `&`, `|`, `~`, and `&~`;
addition forms a union and subtraction removes members. Constant operands
fold through the exact integer engine. Equality compares masks, while ordered
comparisons use proper or inclusive subset relations. Nonconstant operands
produce a runtime set or untyped Boolean, with ordinary provenance proof;
unproven value operands remain uncovered. Multiplication and division report
the reference bit-set operator error at the operator when a sink is supplied.
Nonconstant equality and inequality also accept identical proven typeid,
pointer, procedure, bit-set, and bit-field types, without inventing comparison
helpers for aggregate values.
Nonconstant equality and ordering comparisons between proven ordinary,
multi- or raw-pointer operands are covered when their types are identical or
the shared assignment relation proves a pointer-to-raw or cross-pointer
conversion in either direction, including context-derived fields. Other
pointer relations remain uncovered.
Addition, subtraction, multiplication and bitwise operators on two nonconstant
fixed arrays of the same proven type are covered when their recursively nested
leaf type is an integer of at most eight bytes. The same operators accept an
array and a scalar in either order when the scalar has the identical leaf type
or is an untyped constant converted exactly to it. The result retains the array
type and nonconstant operand provenance; other array operations remain uncovered.
All covered runtime binary results use the same operand provenance proof for
nonconstant initializer diagnostics, including these pointer comparisons.
Equality and inequality against untyped `nil` also accept a nonconstant
value or variable of a proven nilable type, in either operand order, and
produce a nonconstant untyped boolean. Two nil operands, non-nilable types,
ordered comparisons and unrepresented operand modes remain uncovered.
Integer zero-divisor behavior uses the supplied checking option. Supported operator
and zero-divisor errors are copied to the diagnostic sink; rules that cannot
be determined or represented return an uncovered construct. Operand storage
is borrowed during checking; successful exact results remain checker-owned.

The package-private `retained_compound_binary` borrows a real assignment-node
input, a previously checked mutable local or writable-indirect operand and its real node ID, the
real RHS node ID, and the caller-validated assignment operator token. The caller
must validate that these nodes and token belong to that single-target assignment.
It checks the RHS with the LHS type hint and returns the synthetic binary result
and converted RHS separately; the result has no fabricated provenance and the
RHS retains its real provenance. Constant conversions use checker-owned exact
values. The result is operand-checking evidence, not a lowering node; a caller
that lowers the assignment must separately retain the real operator and the
effective integer zero-divisor policy. Integer arithmetic and bitwise assignment
are covered for basic operands up to eight bytes; wider operands retain the
registered-variable RHS restriction. For proven bit sets, `+=`, `-=`, `&=`,
`|=`, `~=`, and `&~=` check the RHS with the left type as its contextual hint,
require the identical set type, and yield a nonconstant set value. This covers
writable indirect targets as well as mutable locals. Other bit-set operators,
unrepresentable or mismatched RHS values
remain uncovered. Zero-divisor diagnostics use the real RHS span and require
a sink and known file feature policy. Invalid child results propagate as invalid;
other unsupported forms record an uncovered event. Scratch, syntax, and operands
are borrowed for the call, allocation and sink failures propagate, and no I/O
or cancellation occurs within the call.

The package-private `retained_prepare_procedure_signature` prepares a signature
for one direct collected package procedure, including represented `private`,
unvalued `require_results`, runtime `builtin`, and proven-false `disabled`
attributes. A `disabled` attribute requires a checked constant boolean and a
zero-result signature; true, invalid and unproven forms remain uncovered.
`input.node` is its
real procedure-expression node, `retention_owner` is its registered procedure
symbol, and `scope`, tree and snapshot must match exactly the unique entry in
`declaration_files` for its registered declaring file. It validates that the
registered declaration's sole value is that expression, allowing transparent
parentheses and represented `#force_inline` or `#force_no_inline` wrappers
around it. The checker records the declaration's inline policy with its
registered symbol; calls with unrepresented inline-policy interactions remain
uncovered and no lowering is authorized by this fact. Forked trial checkers
copy the policy and rollback removes policies created after the checkpoint.
For a bound polymorphic instance, checked target-feature attributes are copied
to its fresh substituted signature, as for a non-polymorphic procedure.
Calls through feature-bearing signatures check the proven target's architecture
and effective features. A required feature must be valid and enabled; enabled
features must be valid for the target. An inlined call additionally requires
the caller's enabled-feature list to contain the callee's exact items, or
reports the reference finding and suggestion. Declaration and call-site inline
policies determine inlining; calls whose target or policy is unproven fail closed.
These checks do not authorize lowering.
It accepts a direct
block or a region containing one block, and a fixed, non-polymorphic
signature with no defaults or explicit calling convention. A `-> !` result
marker is prepared as a diverging signature; its body obligations remain
separate. Parameter and result
types are checked by the retained type resolver. Unsupported associations,
types and syntax record an uncovered event; malformed handles and allocation
failures return their errors. On success it returns an artifact-owned retained
procedure `Type_ID` and the real body `Node_ID` in the borrowed same-file tree.
The type remains valid for the artifact lifetime; the body ID requires the tree
to remain live. Inputs and scratch are borrowed for the call; no I/O or internal
cancellation occurs. Equivalent inputs and artifact state yield deterministic
results. The type resolver allocates in the artifact and may leave allocations
on failure; the caller must publish no association from a failed call.
Preparation does not publish an owner-to-signature
association, check the body or other attributes, resolve the declaration, or prove
control flow, completion or lowering. The caller owns those obligations and
must not use this result as evidence of a complete declaration.

Non-polymorphic file-level procedure declarations accept a checked nonempty
string-valued `deprecated` attribute. The checker retains the symbol and exact
message in checker-owned storage, copies them into trial checkers and rolls them
back with their values. Uses of a recorded deprecated symbol, including aliases,
package selections and procedure-group members, remain uncovered rather than
omitting the reference warning. This declaration fact does not prove a use or
change procedure-body, warning or lowering obligations. Invalid or unproven
attribute values remain uncovered.

Procedure `private` attributes accept the represented unvalued or literal
`file`/`package` forms only when collection's symbol privacy and scope agree.
An unattributed procedure collected from a selected file-level conditional
has no declaration attributes; its signature and body remain separately checked.
Represented procedure `require`, `export`, `link_name`, `link_prefix`,
`link_suffix`, and `linkage` attributes retain their checked values with the
procedure. Explicitly required and exported procedures record distinct
retention roots; a false value records neither. `require` overrides the
declaration's inline policy with no-inline. Link strings use checker-owned
exact values, and linkage facts are copied by checker forks and removed by
rollback. A proven non-Boolean constant for `require` records the reference
diagnostic at its argument and creates no retention root; without a diagnostic
sink it remains uncovered. Other invalid or unproven attributes and conflicting link-name affixes
remain uncovered. Link-name uniqueness and reserved-name checks are separate
whole-graph obligations after body checking; their facts do not authorize
successful compilation or lowering.
Unvalued `init` or `fini`, optionally with `private`, on a nonblank
file-level procedure with a valid contextless signature and no parameters or
results records the corresponding initialization or finalization retention
root. The caller must separately preserve reference source order for
initialization and reverse order for finalization, check the body and effects,
and discharge all other graph obligations. Unsupported attribute combinations,
signatures, conventions and disabled lifecycle checking remain uncovered.
The recorded root alone does not authorize lowering or execution.
Represented deferred-procedure attributes on non-polymorphic declarations
resolve a nondeferred procedure target, including one with a represented inline
policy, and validate its parameter types against the selected input and output
types, including pointer variants. A checked
attribute records its target dependency and checker-owned procedure facts;
forks copy those facts and rollback removes facts added after a checkpoint.
Calls through the original procedure entity remain uncovered until implicit
scope-exit effects are represented. Unsupported targets, combinations,
signature mismatches and polymorphic cases remain uncovered. These facts do
not authorize lowering or omit checking the target body.
An unvalued `no_instrumentation` attribute or a checked true Boolean disables
instrumentation for that procedure; a checked false Boolean explicitly enables
it. A supported `#+no-instrumentation` file tag supplies the disabled default,
which an explicit procedure attribute may override. The checker retains this
per-procedure policy, copies it in forks, and
removes new facts on rollback. A named nested procedure's checked policy is
recorded against its lexical symbol while that symbol is being resolved.
Instrumentation policy does not alter body checking. A direct call with
explicitly enabled instrumentation remains uncovered until its possible hook
effects are represented.
The absence of this attribute does not establish an effective instrumentation
policy or authorize lowering. Non-Boolean and unproven attribute values remain
uncovered.
Unvalued `no_sanitize_address`, `no_sanitize_memory` and `no_sanitize_thread`
attributes record their respective per-procedure exclusions alongside the
instrumentation policy, including through trial forks and rollback. Generic
headers may validate them without instantiating their bodies; generic
instantiations with exclusions remain uncovered. The exclusions do not alter
checking of non-generic procedure bodies. Direct calls retain the callee
dependency without treating its exclusions as call effects. The exclusion
facts do not establish the selected sanitizer configuration or authorize
lowering. A supplied argument is diagnosed at the argument without evaluating
it, and the exclusion is still recorded; without a diagnostic sink the argument
remains uncovered. Duplicate exclusions remain uncovered.
Checked procedure `optimization_mode` values `none` and `favor_size` are
retained independently of type identity. A `none` attribute combined with
`#force_inline` records the selected reference's conflict at the procedure
name; without diagnostic storage it remains uncovered. Other or unproven
attribute values remain uncovered. Forks copy the checked policy and rollback
removes facts added after the checkpoint; the policy does not itself authorize
optimization or lowering.
An unvalued `require_results` attribute on a checked procedure signature with
results is retained by the checker against that exact artifact-scoped type
handle, without changing structural type identity. A call through that
signature is checked only where the result is proven consumed; unhandled or
unrepresented uses remain uncovered. A signature with no results records the
reference error at the procedure type when a diagnostic sink is available;
otherwise it remains uncovered. Other attributes, duplicates and valued
`require_results` forms remain uncovered. Forked trial checkers copy these facts, and rollback removes
facts created after the checkpoint before type IDs may be reused. The checker
owns the facts until destruction; no source storage is retained and these facts
alone do not establish body checking or lowering.

The package-private `retained_register_procedure_body_scope(input, body_scope,
report)` associates the direct procedure above with its newly created root body
scope. The caller creates a `.Procedure` scope under the input file scope and
then a `.Block` under that procedure consecutively, with no intervening artifact
allocations or bindings, and calls immediately with the original input. The
operation verifies their kinds, parents, freshness, absence of symbols, using
edges and type ownership, and repeats direct signature preparation. If a
source procedure handle was prepared before registration, it authenticates
that handle and returns its signature; otherwise it returns the freshly
prepared signature. The body checker must use that returned signature, not a
structurally equal earlier one, as its enclosing procedure. It stores the
association only after every check succeeds. Repeating
the identical registration returns the same signature and body; attempting to
associate the scope with a different owner, file, expression, tree, snapshot
or enclosing procedure is uncovered. Each checker owns its association table,
which is destroyed with the checker; the immutable tree and source snapshot
are borrowed and must remain alive until the association is released or the
checker is destroyed, whichever comes first. All handles and IDs
must belong to the checker's artifact and source tree. Allocation uses the
checker and artifact allocators; failures propagate without publishing an
association, although signature preparation may leave unused artifact entries.
After such failure the caller abandons the new scopes. There is no I/O or
internal cancellation; equivalent initial state and inputs have deterministic
results.

The package-private `retained_prepare_nested_procedure(input, report)` accepts
only a procedure expression directly in the value list of a local declaration
directly in an associated procedure body. Its scope, enclosing signature,
owner, tree and snapshot must exactly match that association. It prepares the
same limited syntax and basic-name signature as above and returns the
artifact-owned signature, real body node, and a new `.Nested` scope parented
to the associated body scope. Repeated preparation of the same expression in
that scope returns the same triple. Lookup past this boundary hides outer
procedure variables and labels while retaining visible outer constants and
package/file bindings; a local recursive constant is not hidden merely for
being outside the nested body. The signature's parameter and result scopes are
not installed into the new lexical scope. Callers must separately establish
parameter bindings, declaration timing, body-scope provenance, and capture
diagnostics before checking a body. Other lexical blocks, attributed declarations
and all unproved forms remain uncovered. Failure
publishes no nested association but may leave unused artifact allocations.
Checker, tree and snapshot lifetimes, allocator and determinism rules above
apply. These associations prove only source/scope identity and a capture
boundary: they do not prove declaration completeness, checked values or bodies,
control flow, liveness, retention, recursion validity or authorization to lower.
In particular, resolving basic names in these provisional signatures does not
prove that all nearer declarations have been collected. Before treating any
name-resolved signature as semantically checked, the consumer must independently
prove that every relevant nearer scope is complete; otherwise it must remain
uncovered. An empty signature does not require that name-lookup proof.

The package-private `retained_register_nested_procedure_body_scope(input,
body_scope, report)` registers the real body of an already prepared nested
literal. The input is the same enclosing-body input used to prepare that
literal; the caller creates a new, empty `.Block` directly under the returned
`.Nested` scope and registers it immediately, without intervening scope
creation. The operation validates the enclosing association, prepared literal
identity, new scope, absence of symbols, using edges and type ownership. It
returns the prepared signature and real body node and publishes the body
association only on success. A repeat with identical inputs is idempotent;
registering the same literal with a second body scope is uncovered. Parameter
bindings may already be installed in the `.Nested` scope, but their correctness
is a separate caller obligation. The body association permits preparation of
direct local-declaration literals in that body by the same rules, recursively;
it does not itself authorize checking or lowering. Allocation failure propagates
without publishing the body association; after failure the caller abandons the
new body scope. Checker, borrowed source/tree, cancellation and determinism
rules are the same as for direct body registration.

The package-private `retained_release_procedure_body_scope(checker, body_scope)`
releases one registered direct body association and every descendant nested
body and literal association, leaving unrelated roots unchanged. It allocates
nothing, cannot fail for a live checker and registered root, and repeated
release is a no-op. It does not dereference the borrowed tree or snapshot.
Consumers must release the root on every exit before either borrowed owner is
destroyed. No association or authorization survives release: a caller must not
retain association records or treat previously returned IDs as provenance
proof. Artifact-owned scope and type IDs remain allocated but do not by
themselves establish any source association.

The package-private `retained_is_direct_procedure_body_child(input, report)`
queries the checker-owned body associations without allocation or mutation.
It returns true only for the exact associated scope, owner, tree, snapshot and
enclosing signature when the input node is a direct child of the associated
body. False adds no uncovered event and grants no proof about that input;
invalid inputs return their validation error. This says nothing about nested
blocks, grammatical validity, declaration completeness, body checking, effects
or lowering. Tree and snapshot must remain live as specified above; the query
performs no I/O and has no internal cancellation.

`retained_prepare_scope_independent_procedure` takes the same inputs except
that `input.node` is the registered declaration node. It validates the owner
association and permits only procedure literals, including transparent
parentheses and represented calling conventions, with an empty parameter list
and no results, so preparation cannot depend on unresolved type names.
Other syntax reports an uncovered event; all lifetime, allocation, failure,
determinism and non-publication rules above apply. The returned pair does not
prove that surrounding package scopes are complete or the declaration is
valid in the whole program.

Conditional dispatch checks the condition before its branches. A `when`
requires a constant boolean and checks only its selected branch, preserving
that branch's operand with outer-node provenance. An `if` or question-form
conditional checks both branches and produces a value operand; supported
basic contextual hints convert both representable constant branches, while
an `any` hint preserves their inferred type. Condition findings go to the
diagnostic sink. Cases requiring other type or conversion rules are uncovered.

The package-private `retained_literal_exact` decodes one literal node using
the injected readers and exact-value engine. It returns a checker-owned exact
ID and does not assign a type or emit a finding. The caller supplies a matching
tree and snapshot, authentic literal readers, and scratch allocator. The call
borrows those inputs only for its duration; temporary decoding and output
buffers use scratch, and the result copies its value through the checker
allocator. Invalid inputs and reader, arithmetic, allocation, or size failures
return an error without adding a value. Buffer growth is deterministic,
performs no I/O, and permits cancellation between calls.

`retained_default_type(artifact, type)` returns the reference default type for
an untyped basic type and leaves other types unchanged, including untyped nil
and uninitialized values. The input and result are artifact-scoped handles;
defaulting allocates a fresh basic type in a writable artifact, while an
unchanged result allocates nothing. Invalid handles and allocation failures
propagate as errors. It borrows no storage after return, performs no I/O, and
has deterministic results modulo the artifact's handle allocation order.

`retained_operand_is_tuple(artifact, operand)` checks whether the operand's
direct type handle denotes a tuple; a zero type is not a tuple. It borrows
both inputs only for the call, allocates nothing, and propagates invalid
nonzero type or artifact handles. It does not unwrap named types or emit
diagnostics.

`retained_convert_to_typed(input, operand, destination)` accepts a valid
value operand, an artifact-scoped destination and an explicit valid target
description. It converts untyped basic constants with `exact_convert`,
checks representability, and copies a successful converted value into
checker-owned exact storage. Untyped strings convert to the selected UTF-8
or UTF-16 basic representation, including embedded NULs and the exact engine's
null UTF-16 result for invalid UTF-8. Nonconstant untyped basic values are retagged;
already typed operands are preserved unchanged, without checking assignment.
The source operand is unchanged, and the result preserves its provenance.
Unsupported categories return `Invalid_Kind`; incompatible values,
truncation, overflow, invalid handles, allocation, and target errors propagate
as errors without a diagnostic. Input storage and scratch are borrowed only
for the call. Successful exact values live until checker destruction.

`retained_is_assignable_to(input, operand, destination, allow_array_programming)`
checks identity, nil and uninitialized values, basic constant representability,
basic nonconstant categories, `any`, pointer/multi-pointer conversion and
array or square-matrix scalar broadcast. It borrows the operand and inputs
without changing either or retaining scratch; its boolean result is valid only
when the error is `None`. Cases requiring unresolved type properties, subtype,
union, polymorphic, or other unsupported rules return `Invalid_Kind` rather
than a potentially incorrect answer. Invalid handles, targets, exact values,
and allocation failures are errors. No diagnostic is recorded.

The package-private `retained_type_assignable(artifact, source, destination)`
answers typed value assignment for proven identities, named procedures,
single/multi-pointers, matching union variants, and selected basic conversions.
Aliases are transparent and distinct names remain nominal except where the
reference permits an underlying procedure or cross-pointer conversion.
Incomplete, polymorphic, recursive anonymous, legacy aggregate, subtype-dependent,
and other unmodeled cases return `Uncovered_Construct`, not a guessed boolean.
Contiguous single- and multi-pointer, SOA-pointer, slice, dynamic-array, fixed
array, enumerated array, fixed-capacity array, SIMD, matrix and map value chains
do not consume the recursive proof budget; their ultimate element, each
enumerated array's index and each map's key are still checked, including
incomplete names.
Array lengths and fixed dynamic capacities below 32768 are conservatively
proven against the pinned reference's one-big-integer-limb rule, whose supported
limb widths are at least 15 bits; larger counts fail closed until the selected
reference build's limb width is explicitly established. The same bound applies
to enumerated-array spans, fixed SOA lengths and SIMD counts within composite
proofs. This is not a language diagnostic or an assertion that larger counts
are invalid. Array and fixed-dynamic type resolution also stops uncovered on
unproven counts, and other uses of integer values are unaffected.
Legal recursion through reserved named types can be proven regardless of
whether the query starts at the nominal wrapper or an underlying procedure or
other component. A repeated cycle must contain a reserved named type;
anonymous cycles fail closed. Callers must already have validated named declaration resolution and
inline-cycle legality; this predicate cannot establish either from the type
graph alone.
The caller excludes type, builtin, context, nil, uninitialized, untyped, and
other non-value operands; exact conversion, array-programming policy, diagnostics,
and runtime conversion ownership remain with the caller. Handles belong to the
borrowed artifact, which is not changed. The operation allocates nothing,
retains no storage, and is deterministic; cancellation is between calls.

The package-private `retained_type_assignment_relation(artifact, source,
destination)` classifies the same typed-only domain without treating an
assignment decision as a complete operand conversion. Both entry points use
the same assignment rules; the boolean query can prove an assignment even when
classification cannot uniquely select a union variant. A successful result is
`Not_Assignable`, `Identity`, `Procedure`, `Cross_Pointer`, `Pointer_To_Raw`,
`Numeric`, or `Union`. An identity includes aliases and structurally identical
anonymous types but not distinct nominal types. For a union injection, `variant`
is the selected member's original artifact-owned type handle and
`variant_conversion` gives the typed relation from source to that variant.
Pointer-to-raw also covers a distinct raw-pointer source when the destination
is the canonical raw-pointer type; the reverse conversion is not implied.
Exact identity has priority; non-identity selection is covered for a
single-member union and for a procedure when all other variants are proven
ineligible. Nested union injection and other variant selection, including
ambiguous matches, return `Uncovered_Construct`.
Non-union results carry zero `variant` and `Not_Assignable`
`variant_conversion`. Type validation, borrowing, allocations and cancellation
follow `retained_type_assignable`. The caller owns operand-specific checks,
exact values, diagnostics, target-dependent lowering and retention.

`retained_procedure_assignment_on_target(artifact, source, destination,
description)` classifies typed procedure assignment as `Identity`,
`Procedure`, or `Not_Assignable`. In addition to ordinary procedure signature
rules, it proves a parameter pointer subtype only when its by-value `using`
path has zero byte offset under the supplied target. Pointer-valued carriers
and other unproven subtype paths fail closed; this is deliberately stricter
than ordinary pointer-value subtype assignment. Both handles must belong to
the borrowed artifact and denote proven procedure types. It allocates and
retains nothing, is deterministic, and permits cancellation between calls.
The result does not itself record a checked expression or authorize lowering.

`retained_record_pointer_subtype(artifact, source, destination, description)`
proves the reference's first depth-first `using` or `#subtype` path for a pointer to
a retained struct converting to a pointer to an embedded struct. It covers
by-value struct carriers and a final field whose pointer type is identical to
the destination. A pointer field before the final step, SOA, unproven types
and cycles fail closed. The selected path uses the original field symbols and
records the target-dependent total byte offset; `load_pointer` says whether the
final field's pointer value must be loaded rather than its address used.
A match returns an artifact-scoped nonzero
handle; no match returns zero and false without recording anything. Matching
does not imply that expression checking or lowering has retained the
conversion. Scopes must be completed and have collision-free promoted names.
The operation borrows inputs, allocates with the artifact allocator and
leaves the recorded prefix valid on failure.

`retained_pointer_subtype_info` and `retained_pointer_subtype_step` read copied
metadata and individual outermost-to-innermost symbol handles from that
artifact-owned record. They require the same target layout and recheck the
selected path, byte offset and final load against the current artifact, failing closed if
it has changed. Handles survive an artifact fork with the same numeric values
but belong to their respective artifact. These queries allocate nothing,
retain no input, and permit cancellation between calls.

The package-private `retained_type_comparable(artifact, type)` answers the
reference type-comparability predicate for proven typed basics, pointers,
procedures, arrays, matrices, bit sets, bit fields, retained records and unions. Raw unions require
simple-comparable fields unless validated `#simple` metadata supplies that
property. A singleton tuple has its element's simple-comparability; other tuple
arities are not simple-comparable. SOA records are not generally comparable,
but SOA pointers are.
Slices, dynamic arrays, maps, fixed-capacity dynamic arrays, tuples,
and `any` are not generally comparable. Operand-specific rules, including
nil comparisons, remain with the caller. Incomplete, polymorphic, unsupported,
or otherwise unproven types return `Uncovered_Construct`. It borrows without
mutating or retaining the artifact, allocates nothing, and is deterministic;
cancellation is between calls.

`retained_check_assignment(input, operand, destination, context_name,
allow_array_programming, report)` applies defaulting, supported conversions,
and assignability to a value operand; destination zero requests defaulting
without an explicit target. The context name is the caller's reference
diagnostic context, borrowed only for the call. A successful result preserves
provenance and uses artifact-scoped types and checker-owned exact IDs; an
already invalid operand is propagated. Supported source failures append an
ordered finding to the caller's sink and return `None` with invalid operand
mode. If no sink is available, or if conversion, type spelling, expression
spelling, suggestions, or another rule is not covered, the call instead
records an uncovered event and returns `Uncovered_Construct`. Invalid input,
sink exhaustion, allocation, and target errors propagate as errors. Scratch,
context strings, trees, and report storage are borrowed only during the call;
no external I/O occurs and cancellation is possible between calls.
An untyped nil value with no exact value is accepted for an explicit, proven
nilable destination. Its result retains the untyped nil type for non-basic
destinations and for `any`, and uses the destination type for other basic
destinations. An absent, non-nilable or unproven destination remains uncovered.
Nonconstant typed values also use proven type-assignment relations, preserving
the source operand after a successful assignment check.
Typed basic assignment failures retain nominal names, rather than replacing
them with their underlying basic type. If the underlying types are identical,
the finding includes the reference's direct-cast suggestion. When two named
types have the same spelling, declaration file and package-scope provenance
supplies the package names in the finding. Missing provenance leaves the
assignment uncovered; borrowed declaration snapshots and trees are not retained.

`retained_unary_allowed`, `retained_binary_allowed`, and
`retained_comparison_allowed` classify one basic type, including distinct
types through their underlying type, against an exact-engine operator. They
return a category-level answer only: callers must separately check operand
identity, shift counts, untyped complement restrictions, constant-only string
concatenation, and other contextual conditions. Unsupported types return
`Invalid_Kind` rather than a negative answer. These helpers borrow the
artifact only for the call, allocate nothing, and perform no I/O.

Runtime shifts of typed scalar integers retain the left operand's type and
produce a value. The amount must be an untyped integer constant or a typed
unsigned integer; constant amounts are checked for negativity and the
reference's 1024 limit even when the shifted operand is not constant. An
untyped constant left operand with a runtime amount is checked against an
integer hint, or against the target's default integer when there is no hint;
the latter remains untyped. Unsupported amount types and WebAssembly
128-bit helper dependencies remain uncovered.

The package-private `retained_integer_zero_policy` maps the supplied checking
options to the exact engine's integer zero-divisor policy. `Unspecified`
selects the reference default, `Trap`; invalid enum values return
`Invalid_Kind`. The call allocates and retains nothing, performs no I/O, and is
deterministic.

`Uncovered_Report` belongs to the caller. For each uncovered syntax dispatch,
it records a count and the first span by kind, plus a total. For each uncovered
builtin dispatch it records the ID, count and first span in caller-provided
`builtins` storage, in first-observed order, plus a total. `first_kind` and
`first` describe the first event across both categories; `first_is_builtin`
and `first_builtin` distinguish and identify a builtin event. A new ID without
capacity returns `Exhausted` without recording it; count overflow returns
`Too_Large`. An uncovered event returns `Uncovered_Construct` after recording.
When the caller opts in with `capture_origin`, `first_origin` also records the
Thor file, procedure and one-based source line of the call that first records
an uncovered event; expression wrappers forward their caller's location. These
strings are immutable compiler-generated constants valid for the executable's
lifetime, not pointers into checker or input
storage. Without the option they remain empty. This is a development
observation of the reporting callsite, not a proof that no lower helper
returned an unrecorded error. It changes no checking or error behavior.
All handles, callbacks, buffers and report storage are borrowed for a call;
no tree or source pointer is retained. The report's spans and IDs remain
values after the call, but interpreting IDs requires their owners. A caller
must stop compilation on an uncovered event; a development probe may continue
solely to count events. The calls are deterministic for the same inputs and
report state and allow cancellation between calls. Handler implementations
may allocate through the supplied checker and scratch allocators and report
failures as `Error`; an uncovered event is a tool failure, not a language error.

`Retained_Diagnostic_Sink` is caller-owned storage for an ordered sequence of
structured findings. Its message, label, note, and byte buffers are writable,
nonoverlapping, and remain live and immutable while findings are consumed.
With a nil `growth_allocator`, these buffers have fixed capacity. Otherwise
recording and preflight may allocate larger buffers from that allocator and
copy the recorded prefixes. The caller owns every resulting allocation and
keeps every previous buffer generation live until all sink snapshots and
findings are discarded; this preserves by-value sink rollback and references
inside copied messages. The allocator and its state live through that period.
The caller initializes all counters to zero and provides exclusive access during
checking. The package-private `retained_record_diagnostic` validates one finding
whose input storage must not overlap those buffers and copies its strings,
labels, and notes into them; the recorded
messages borrow only sink storage, never the input. `error_limit` is a
nonnegative number of errors (zero means unlimited). `warnings_as_errors`
promotes warnings before budgeting and recording. `error_count` counts emitted
errors plus the first error exceeding a positive limit; that first over-limit
error is not recorded and sets `budget_stopped`. The append returns
`Diagnostic_Limit`, as do subsequent appends of any severity. Unpromoted
warnings and information do not consume the limit. The budget is stored by
value, so copying and restoring the complete sink also rolls it back.
Reaching the limit does not by itself authorize a source rejection: the caller
must establish the reference's phase and event ordering. Invalid sink state or an
invalid finding returns `Invalid_Value`. Insufficient fixed capacity returns `Exhausted` without changing the sink or
its buffers. Growth allocation failure returns `Allocation_Failed` without
changing the sink or its buffers; any allocations already made during that
attempt remain owned by the caller. The call performs no I/O, is deterministic
for equal inputs and allocator behavior, and permits cancellation between
calls. This is diagnostic collection, not source-error recovery or proof of
successful checking; ordering and publication belong to the driver.

The package-private `retained_diagnostic_reserve` preflights additional counts
of messages, labels and notes and additional text bytes. Counts are
nonnegative; invalid sink state returns `Invalid_Value`, count overflow or
insufficient fixed capacity returns `Exhausted`, and an unrepresentable
allocation returns `Too_Large`. It grows buffers when a
growth allocator is supplied, committing all new buffers together; an
allocation failure leaves the sink unchanged. It does not change diagnostic
counts, error budgets or stop state. It has the sink's allocator, ownership,
lifetime, determinism and cancellation requirements.

Types build structural identity over fresh IDs with no interning.
`type_identity` resolves transparent aliases to canonical IDs while
`types_equal` compares canonical structure, so identical composites match
and distinct bindings never do. Contiguous pointer, slice, dynamic-array,
fixed-array, enumerated-array, fixed-capacity array, SIMD, matrix and map value
chains are compared iteratively, including in procedure-shape matching.
Enumerated array index types and sparse flags and map key types remain part of
identity.
Ordinary operands must already exist;
reserved named types can refer forward as described above. Machine-sized
integers use the supplied target's `int_size`; pointer-sized integers use its
`pointer_bits`, never the host. The nominal
`uintptr` spelling stores the reserved `UINTPTR_BITS` width so
structural identity keeps it distinct from `uint`, with widths,
layouts, casts, and conversions treating it as an unsigned
pointer-sized integer and only renderers and identity seeing the
reserved width. Aggregates build
over member scopes whose field symbols reuse lookup and duplicate
checking; procedure types carry parameter and result scopes with opaque
conventions. Separately declared aggregates compare nominally while
aliases stay transparent; procedure signatures instead compare
structurally over parameter/result shapes plus the normalized calling
convention, so separately declared identical signatures are mutually
assignable and comparable. Named procedure types render nominally
with structural fallback. Legacy matrix `matrix[R, C]T` types mint beside
arrays with element and dimension equality, structural rendering
(`matrix[2, 2]f32`, never nominal), unpadded extents of rows times columns
times the element extent, and element substitution that preserves both
dimensions. Multi-pointer `[^]T` types
mint beside pointers with element equality, pointer-sized extents,
slice-like indexing, pointer-like nilability, and `[^]element`
member rendering; dereferencing one is a driver-level error while
casts and slices fail closed, and substitutions rebuild the element.
Polymorphic type variables
mint fresh Poly kinds pooling their declared `$` name, so identity is
the Type_ID and identically named variables never compare equal;
unsubstituted variables fail closed everywhere except inference,
substitution, and their own spellings. `pattern_has_poly_var`
reports whether a pattern mentions a variable at any depth
(unreadable types answer true), so the driver can leave
polymorphic values untyped in generic body walks. `substitute_poly`
rebuilds patterns around inferred types for the driver's per-call
slots, keeping unlisted and uninferred variables identical.
`artifact_boolean` appends an artifact-owned Boolean type for a width of
8, 16, 32, or 64 bits; other widths return `Invalid_Kind` and append nothing.
It borrows the writable artifact for the call, returns an artifact-scoped ID,
and can fail with the ordinary allocation and artifact errors. Plain `bool`
uses width zero and has a distinct identity from each sized boolean. Sized
booleans compare structurally by width and use the corresponding injected
integer extent for target layout. Untyped boolean constants can acquire a
sized boolean type; typed boolean identities remain distinct.

Plain `Any`, `CString`, and `Typeid` kinds mint beside the other
builtins with no storage: `any` holds any value with its runtime
tag and is never simply comparable, `cstring` is a read-only
nil-terminated string pointer that compares cleanly against
literals and pairs, and `typeid` names a type identity that
compares cleanly for equality but takes the pairwise ordered
shape. All three accept `nil` for equality and as a value at
every conversion site (declaration, call, assignment, return)
through the shared nilable predicate; conversions and casts to
`any` take every value while casts from `any` keep the cannot
shape, and transmutes, slices, and layout fail closed for them
while substitution, generic matching, and
declaration-compound checks treat them as atomic leaves.
`check_poly_call` answers the substituted result type and, when
given one slot per variable, reports the inferred types back for
per-instantiation body walks. Read-only `symbol_type`,
`symbol_scope`, and `symbol_kind` answer a symbol's recorded type,
owning scope, and kind, so consumers of declaration checkers can
implement declared-type lookups on Handles. Read-only
`scope_parent` answers a scope's parent (zero for roots), so
declaration checkers can walk the scope chain on Handles.
`symbol_span` returns the recorded source span by value for an artifact-scoped
symbol. It borrows the artifact for the call, allocates and retains nothing,
reports invalid artifacts and symbols, and is deterministic; cancellation is
between calls.
Invalid symbols fail with Invalid_Symbol and contribute no findings.
`artifact_assign_symbol_type` fills a recorded-but-uninferred type once
its value checks, so drivers can record names before values and keep
forward references working; both IDs must already exist.
`artifact_assign_symbol_kind` promotes a recorded symbol to a valid
kind, so a driver can name a type once its constant value resolves
as one.

Constants evaluate exactly over canonical text: arbitrary-precision
integers and normalized rationals with truncated division, floored
modulo, arithmetic shifts, and exact cross-kind comparisons. Right-shifting a
negative integer by at least the bit length of its magnitude produces -1,
including counts much larger than the magnitude; non-negative integers produce
zero at or beyond their bit length. `big` values live in explicit scratch
allocators for one call and never escape;
every scratch-taking entry point pins `context.allocator` to scratch
first, because `big` frees through the ambient allocator and any other
allocator would corrupt or leak across mismatched alloc/free pairs;
integer decimal output uses at most the caller's output-buffer length for
digit staging, rather than a growing digit-group allocation. Insufficient
output returns `Too_Small` for retry with a larger buffer; its contents may
have been modified, so exact-operation operands must not overlap it.
Truncation, overflow, and rounding policy comes from reference probes,
never the host. Conversions constrain integers to target widths with
overflow errors, report rationals as truncation, and round floats to
nearest even with subnormals. Creation composes literal digit values
without re-lexing.

`check_constant_modulo` accepts two untyped integer constants and computes
`%%` in a writable artifact using the shared exact floored-modulo operation, with a nonzero result's
sign following the divisor. A zero divisor reports `SEM009` at the caller's
divisor span. Typed, runtime, nil, boolean, and other operands return
`handled = false` without findings or allocation. The artifact and diagnostic
buffers are borrowed for the call; the folded constant belongs to the artifact.
Temporary arithmetic uses the supplied scratch allocator and does not escape;
invalid handles, allocation failures, size overflow, or exhausted diagnostic
buffers return errors. The caller supplies a valid source span. The operation
is deterministic and cancellation is between calls.

Enums build over a member scope with an integer base and record each
value as an `Enum_Value` row pairing the `Constant`-kind member symbol
with its integer constant; implicit values continue from the last
recorded one and conversion failures report `SEM004`. Small signed
64-bit decimals step and fit-check textually without big-arithmetic
scratch; anything else keeps the exact big-arithmetic path, and
allocation failures propagate as errors, never as `SEM004`. Untyped
string conversions toward an enum goal carry `Did you mean?` member
notes in declaration order (ten shown, then an `... and N more ...`
tail); every other source keeps the head-only shape. Unions record
each variant as a blank member symbol with duplicate detection
reporting `SEM005` and non-pointer variants under `#shared_nil`
reporting `SEM006`. Bit sets record their width in bits with range
bounds in `Bit_Set_Range` rows; bad elements and backing fail
construction. Layout policy attaches once per aggregate with `SEM007`
for tag conflicts, and array counts check with `SEM008`, keeping the
reference's negative-versus-shape split. Matrix dimensions validate
through the driver's walk with semantic formation checking under
`SEM035`: non-constant dimensions take the constant-integer shape
with a `got` tail (absent for non-integer constants), negative
ones the negative array shape, oversized ones the too-large shape
bounded by the measured dimension limit, zero ones the row/column
shapes, wider shapes the 64-cell cap, and non-integer/float/complex
elements the limited-domain shape. Matrix indexing checks single
indices against the row count answering a row array and double
indices against each dimension answering the element, with
array-style negativity and bounds findings; slicing a matrix
reports the cannot-slice shape naming the structural type.
Matrix operators check through the binary and unary entries:
addition, subtraction, and multiplication take same-shape
matrices (multiplication additionally takes inner-dimension
matches answering the outer shape) and untyped numeric scalars
that convert toward the element type, bitwise operators take
integer matrices alike, division and remainder never apply, and
typed outsiders mismatch in the matrix style naming the left
spelling; equality takes the same pairs answering the boolean
type while every other comparison takes the ordered shape.
Matrix compound assignments take the same shapes with compound
operator spellings under `SEM016`. Matrix conversion and
assignment compare structurally through distinct bindings.
Identical anonymous structs convert structurally â€” same field
names in order with recursively equal types, named sides never
mixing â€” and compare cleanly for equality; same-shape struct
mismatches suggest a direct cast. Fixed-array arithmetic takes
same shapes with generic mismatch spellings while slices keep
the numeric-only shape. Same-shaped boolean arrays, including nested
arrays and named element types, reject arithmetic and remainder, accept
bitwise and/or/xor and complement, and reject bitwise and-not and unary
signs; equality remains independent of these operator-domain rules.
Same-typed fixed arrays with recursively non-comparable elements report an
incomparable-type error for equality and ordering, including zero-length arrays;
pointers remain comparable without examining their pointees.
Same-typed structs and unions also check their fields and variants recursively
for comparability before equality or ordering diagnostics.
Structurally identical anonymous structs use the same check even when their
type handles differ.
Anonymous unions with plain tagged layout match by their ordered
variant types for comparisons; named unions retain nominal identity.
Typed union values compare for equality with a matching typed variant in either
order; incomparable operands report in source order, and ordered comparisons
report both operand types.
Untyped comparison operands use the unique best union-variant conversion;
successful comparisons check union comparability and use the selected variant
name for ordered diagnostics. An untyped boolean prefers plain `bool` over
sized boolean variants, including through distinct wrappers; variants with
equal underlying widths remain ambiguous.
Constant boolean comparison results use this same variant ranking and
conversion diagnostics, including the false-value suggestion.
Runtime boolean results match boolean variants without preferring a width;
multiple matches are ambiguous. Without a boolean match, `any` receives a
conversion diagnostic if present; otherwise the union variants are listed.
Ambiguous or unmatched untyped comparisons report the conversion at the
untyped operand, with ordered variant notes and the declared union name.
An untyped boolean with one close integer variant reports that variant; false
adds the empty-literal suggestion.
Unmatched untyped numeric zero reports a `nil` suggestion when an enum or
distinct enum variant appears in the list of accepted union types.
Equality with `nil` accepts a nilable union even when its variants are not
comparable. Ordering with `nil` on the right reports an incomparable union;
with `nil` on the left it reports incomparable untyped `nil`.
Comparison mismatches name declared unions nominally and anonymous unions
structurally.
Arithmetic mismatches likewise preserve declared union names.
An array on the left compared to a matching leaf scalar reports the array's incomparable type;
with the scalar first, its own incomparable type is reported instead.
Comparison mismatches render array types with composite elements structurally.
Named union elements retain their names in comparison mismatches.
Equality and inequality permit a comparable struct array and its matching leaf
scalar in either order; ordered comparisons report the operand types.
Comparable union and procedure arrays also permit equality and inequality with
their matching leaf scalars in either order; ordered comparisons report both
operand types, preserving named union and procedure elements in array spellings.
When a typed comparison involves an array and an `any` scalar or array leaf,
the first non-comparable operand reports before an incompatible-type mismatch.
An array whose direct element is a slice, map, or `any` reports its incomparable type
when compared with `nil`, in either operand order.
Arrays with direct pointer, multi-pointer, raw-pointer, procedure, enum, bit-set,
`cstring`, or `typeid` elements compare for equality with `nil` in either order; ordering
reports the array type for both operands. Nested arrays reject `nil` conversion
using the full array spelling.
Arrays with direct nilable union elements report a mismatch against untyped
`nil` in operand order, retaining the union element's declared name.
For a direct non-nilable union element, a right-hand `nil` converts against
the union element, while a left-hand `nil` converts against the whole array.
An array with an `any` leaf likewise reports incomparability against an
untyped string in either operand order.
Untyped numeric and boolean comparisons with `any` arrays instead report
conversion to `any` at the untyped operand, retaining its spelling.
Boolean arrays apply the same binary rules to untyped boolean values,
boolean-result expressions, and scalar values of their leaf element type;
typed scalar identities that differ from that element still mismatch. Ordered
comparisons name both written types for fixed scalars, and the array type on
both sides for untyped or flexible boolean values.
Unary signs on fixed arrays with string or pointer leaf elements are
rejected, including through nested arrays; bit-set array signs also reject,
and integer-array signs remain valid. Complement accepts arrays with integer,
boolean, and bit-set leaf elements, including through nested arrays.
Same-shaped fixed arrays with integer, enum, or bit-set leaf elements take
binary bitwise operators, including through nested arrays. Boolean arrays
exclude and-not; invalid float-array and-not uses its integer/bit-set message.
Same-shaped string arrays reject subtraction, multiplication, division, and
remainder; pointer and struct arrays reject arithmetic and remainder; enum
and bit-set arrays reject remainder, while bit-set multiplication/division
use the bit-set-specific diagnostic.
String-array addition reports nonconstant concatenation when its left array
is not a constant; a constant left array retains the ordinary checking path.
Remainder on same-shaped floating-point arrays, including nested arrays,
and on a floating-point array with an untyped numeric scalar reports the
integer-only operator error when the scalar fits the element; an overflowing
scalar reports conversion failure, and differently typed operands mismatch first.
Fixed arrays of integer or float elements also broadcast typed scalar operands
whose identity matches the leaf element, including through nested arrays; other
typed scalars mismatch. Integer operators, float remainder/bitwise rejection,
and ordered-comparison diagnostics retain their respective domains.
Enum and bit-set arrays also broadcast typed scalars matching their leaf
identity for equality, bitwise operations, and permitted arithmetic;
remainder and bit-set multiplication/division retain their domain errors.
Matching typed string and pointer scalars broadcast for equality; arithmetic
and bitwise checks retain their respective element-domain diagnostics.
Untyped string scalars broadcast for equality and use array-domain operator
findings. String concatenation accepts a constant leading array, or a typed
constant scalar followed by a constant array; an untyped leading scalar or
nonconstant leading array reports nonconstant concatenation.
Untyped numeric scalars convert against the leaf element of nested arrays;
overflow fails before operator checks, and ordered comparisons name the
array type on both sides after a successful conversion.
Type assertions check `v.(T)` and `v.?` under `SEM036`: unions
answer matching variants (inferred assertions need exactly one)
and `any` answers every asserted type, while constants, nil,
types, and other bases report their own shapes. Extents compute on demand from
the supplied `target.Description`, never the host. Sizes, alignments, and
field offsets are `u64` byte counts; basic extents come from its layout table
and composite layout remains in semantic analysis. The driver validates the
target before checking. Queries borrow the artifact and description for the
call, retain nothing, and report missing extents or overflow as `Error`;
`type_extent`, `field_offset`, and `union_tag` allocate nothing. Results are
deterministic and cancellation is between calls. `check_transmute` takes the
same description instead of a separate primitive table.
`struct_field_location` resolves one named field to
its cumulative byte offset following `using` promotion, flagging
resolutions that cross a pointer instead of offsetting. Construction errors carry no span; drivers attach
expression sites when rendering diagnostics. Struct composite
literals answer ordered fields for entry checking: unknown and
repeated names, keyed/positional mixture, positional arity, and
per-value conversion with the shared rules report `SEM027`. Untyped numeric
zero toward a boolean field or element adds the `false` suggestion to its
conversion diagnostic.
Fixed-array literals check positional values against the element
type with per-entry bounds (`check_array_extra`), whole-literal
short counts (`check_array_few`), constant-integer designators
with entry-span bounds and repeats (`check_array_designator`,
`check_array_field`, `check_array_duplicate`), and the same
shared conversion with the array place tail; slices check the
same without counts, and map literals check keys and values
with positional entries rejected (`check_map_positional`). Bit-set
literals check entries toward the element type (`int` for range
sets): typed values must match exactly, untyped values convert
through the shared entry, and integer constants over range sets
must sit inside the recorded bounds with the inclusive display
range; keyed entries, range entries (quoting the operator), and
`nil` report at their own spans while duplicates stay clean.
Range-form bit sets render inclusive (`bit_set[0..=2]`, backing
appended).
Scalar and enumeration goals take the scalar rule
(`check_composite_scalar`): empty lists conclude cleanly as
the zero value while valued lists report at the whole
literal, the illegal form naming the unwrapped base for
integers, floats, booleans, and strings and the invalid form
naming the head spelling for enumerations; every other goal
answers unhandled.

Operators check over classified operand sides borrowed for the call:
When a binary conversion takes an untyped numeric zero toward a typed
boolean operand, its conversion diagnostic adds the `false` suggestion.
Arithmetic, comparison, and logical conversions of untyped numeric operands toward
distinct boolean types retain the nominal goal and the folded `got` value.
Comparison of a distinct boolean with an untyped boolean retains its nominal
type for ordered-operator diagnostics and produces a boolean comparison result
for equality, including constant folding.
Comparisons of two values of the same distinct boolean type use the same
boolean result and constant folding; ordered comparisons name their nominal type.
Logical operations on a distinct boolean and an untyped boolean retain the
distinct result type and fold constant operands.
Logical operations also accept typed boolean operands through distinct wrappers,
including differing boolean types; the first fixed typed operand determines the
result type and constant operands fold.
Logical operations between a distinct boolean and a typed integer, float, or
string report the binary mismatch naming both operand types at the operator point.
`Operand.boolean_result` marks a comparison or logical-negation result
that can be assigned to any boolean width; its `type` carries the default
boolean identity, and its optional constant remains artifact-owned. The
expression remains untyped in diagnostics and type queries until a context
chooses a boolean type. Negation accepts boolean values through distinct
wrappers and defaults a resulting inferred variable to plain `bool`; minting
that type and its optional folded constant can fail through the artifact's
ordinary allocation errors. Logical conjunction and disjunction use the first
typed operand, or the second when the first has no fixed boolean type.

`check_binary` and `check_unary` take artifact-owned constants and types
plus caller-owned diagnostic buffers, retain nothing, and return folded
constants only when both sides are constant. Fixed arrays and matrices
take element-wise arithmetic: same-shape `+ - * / %` (matrices
reject `/` and `%`; matrix `*` additionally takes matching inner
dimensions answering the outer shape), untyped numeric scalars
that convert toward the element type, integer-only bitwise
operators (boolean arrays also accept and/or/xor), and clean same-shape equality, with structural matrix
shapes through distinct bindings and nominal array identity.
Typed operands never convert implicitly; untyped operands convert on use, never into enums.
Finite typed-float results that overflow the width round to a signed
infinity, while untyped overflow fails at the typed conversion. Failed
conversions always convert toward the typed side, or toward the right
side when both sides are untyped: the converting side keeps its
written spelling in the diagnostic head and its own span. Conversions
toward a typed goal take the `got` tail with the canonical fold,
except an untyped boolean toward a typed integer, which keeps the
plain untyped-value shape; both-untyped failures keep the plain
shape. Typed goals name the declared spelling (`int`, `i64`, `f32`,
`bool`, `string`, `any`, `cstring`, `typeid`); aggregate and nominal goals name the nominal
spelling (`S`, `E`, `map[string]int`, `^int`, `[]int`) rendered
through the member renderer, except bit-set goals, which render
structurally (`bit_set[E]`) even through aliases per the reference;
untyped values convert toward that structural goal while typed
outsiders mismatch, and every other valid typed pairing
with an aggregate side mismatches in the caller's style; bitwise
typed bitwise operands first require identical types. Equal scalar
float, string, aggregate, pointer, slice, and map types report the
operator-domain diagnostic at a point at the operator, as do boolean
operands for `&~`; mismatched types report both domains at that point.
Equal integer, enum, and bit-set types remain valid. Distinct scalar
types check against their underlying domains while retaining nominal
identity and result types.
Untyped numeric sides unify before checking the operator: fractional
conversion to an integer reports truncation, representable whole values
convert and fold, and float domains report the domain error. Untyped
strings toward enums carry member suggestions; bit sets keep the plain
conversion finding. Two nil operands report the bitwise domain error.
operators convert exactly one string side
like arithmetic and reject string-against-string with the
integers-booleans-bit-sets shape. Numeric overflow toward a typed
integer or float takes the numeric-value head (canonical value,
written spelling, declared goal, untyped source) with the
bound/negative/suggestion notes for integer goals and head-only
for float goals; fractional values toward integer goals take the
truncation shape with the written spelling and the pair rendering. String constants hold raw bytes;
`+` over two strings concatenates, every comparison folds byte-wise,
and all other string spellings unify like booleans with
double-quoted value rendering. String constant pool text is the
unquoted value; drivers render folded string spellings with their
quotes. Rational pool texts are integer pairs with a positive
denominator, lowest terms above one; whole-valued decimal literals
additionally record as `num/1` (so `3.0` arrives as `3/1`) so their
float domain survives recording, and drivers normalize other decimal
literals to lowest-terms pairs (`1.5` arrives as `3/2`, whole values
with a denominator above one such as `20/10`); the checker divides
exactly, accepting whole values wherever integers convert.
Binary violations report `SEM009` and unary violations `SEM010`;
non-constant concatenation locates a point at the operator,
except a constant leading side, which locates the whole binary
(`check_binary_wide` takes the operator, whole, and both operand
spans plus both spellings; `check_binary` passes the operator span
for every span). Typed clashes under comparison operators report
the comparison wording with both operand domains across the
whole binary; ordered boolean comparisons name the operator
with both domains the same way. Comparisons against `nil` check
through `check_nil_comparison`, which builds the nil side
directly (the driver keeps `nil` as an untyped marker instead
of an operand) and classifies only the live side: `nil`
against `nil` never compares, equality against a non-nilable
goal converts the nil spelling toward the goal at the nil span
while nilable goals (pointers, procedures, maps, slices,
enums, bit sets, unions, `any`, `cstring`, `typeid`) answer
the boolean type, and ordered operators never order against
`nil`, naming `nil` at the whole comparison except slices
and maps on the right of the operator, which name the goal
itself, right-`nil` `any`, which names `any` incomparable,
`typeid` from either side, which takes the pairwise shape,
and right-`nil` `cstring`, which answers the boolean type.
Non-comparison
operators with a `nil` side check through `check_nil_binary`,
which builds the nil side the same way: both-`nil` keeps the
numeric-only shape at a point at the operator, a typed live
side converts `nil` toward its goal at the nil span unless
the goal accepts `nil`, which mismatches in the binary style
at a point at the operator, an untyped live side converts
toward the right side at the left span, and shifts aim a nil
count at the untyped-integer count goal. Unary operators over
`nil` check through `check_nil_unary`, which reports from the
operator and the spelling: signs name the spelling in the
not-allowed shape, logical not keeps the boolean-only shape,
and complement keeps the integers-booleans-bitsets shape,
all at a point at the operator. Same-canonical-type
aggregate pairs check through `check_same_aggregate` before
unification: slices and maps report the incomparable shape
under equality and order, pointers order cleanly answering
the boolean type, structs, unions, procedures, and arrays
take the pairwise ordered shape with nominal names, bit sets
conclude cleanly answering the boolean type for equality and
order alike, same-typed bit sets conclude cleanly answering
the set under `+`, `-`, `|`, `&`, `~`, and `&~` while `*` and
`/` take the dedicated bit-set shape at the operator point,
bit-set shift counts validate before the base (bad counts
report at the count, clean counts reject the base),
`any` names itself incomparable for both alike,
`cstring` concludes cleanly for both alike, `typeid` concludes
cleanly for equality but takes the pairwise ordered shape,
and
integer-base distinct values order like their base with
folding only for textual sides; mixed types keep the
established paths, except a typed side against `any`, which
names the `any` side incomparable. `cstring` against an
untyped string literal concludes cleanly under comparison
while `+` with a literal or another `cstring` takes the
non-constant concatenation shape; untyped values toward an
`any` goal convert in the `got` shape with the canonical fold
at the literal span for every untyped class. All other operators name the
written expression with both operand domains at a point at the
operator (`Mismatched types in binary expression 's % x' :
'string' vs 'int'`), falling back to the plain wording when a
spelling is missing;
diagnostic wording that quotes reference source or type spellings is
a documented delta in `operator-checking.md`. Multi-result calls as
unary operands report through the call-operand shape: signs name the
call text, while logical not and complement name their operand domains. Logical-not over an integer operand appends the
suggestion notes naming the written spelling; other operand kinds
keep the head alone.

Selection resolves struct fields through one pointer dereference and
`using` promotion in edge order, returning the field symbol's type,
and swizzles arrays by `x`/`y`/`z`/`w` and `r`/`g`/`b`/`a` letters
bounded by length, answering the element type or a fresh array;
unions, deeper pointers, and other bases report the missing field
under `SEM011`. Missing-field findings locate at a caller-supplied
base span with the driver-rendered domain and close-field
suggestions for direct structs (case-insensitive edit distance at
most two over scope members); the procedure declared-by shape keeps
the whole-selector span. Selection through a named type answers enum
members with the member's enum type and its recorded integer
constant, and reports `Type 'T' has no field 'f'` for any other
type or an unknown member, never answering struct or union
members. External selection hides private fields.
`check_implicit_enum_selector` instead resolves an enum member in an explicit
enum or distinct-enum context, returning the requested type and recorded constant.
An absent member reports `SEM011` at the caller's span, with close-name notes.
It borrows the artifact and caller buffers for the call; notes borrow scratch
until consumed. Invalid types and exhausted buffers return errors, not findings.
`implicit_union_enum_member` borrows an artifact and a union or distinct-union
type, counts variants whose underlying enum declares the requested member, and
returns that variant's typed constant only for a unique match. It allocates
nothing, retains nothing, and returns an error for invalid types.
Void calls as
selection bases report the 0-value shape, and multi-result calls
the missing-field shape with the driver-joined result types.
Anonymous structs render structurally (`struct {x: int}`) wherever
a nominal name is absent. Indexing covers
arrays with constant negativity and length checks, slices and strings
without static bounds, pointers onto arrays, multi-pointers like
slices answering the element type, and maps with
convert-or-equal keys, returning the element or value type; `u8` for
string bytes. Index violations report `SEM012`: bounds carry the
`got` fold, string folds render quoted, and structural types render
from driver spellings. Negativity and length findings answer the
caller's bounds policy while conversions and target failures
report regardless. Slice expressions take optional bounds with
driver-rendered bound spellings, index conversion, and inclusive
limits; they report each failing bound, check constant order, and
fold constant strings in range, with limit and order findings
likewise answering the bounds policy. Selection and indexing borrow
operands for the call and retain nothing.
Untyped booleans and flexible boolean-result indices and slice bounds report
the untyped conversion to `int`; a constant false value includes the
empty-literal suggestion. Typed booleans retain the non-integer finding.
`check_index` accepts an explicit `index_is_nil` flag for untyped `nil`,
ignoring the index operand in that case. Array, slice, string, pointer, and
matrix indices report conversion to `int`; map keys accept it only for nilable
key types and otherwise report conversion to the key type. The result retains
the indexed element type after conversion failure.
Its `index_is_type` flag reports ambiguous type-as-value use for an indexable
base, ignoring the index operand and retaining the element or matrix-row type;
invalid bases retain their own diagnostic instead.
`check_matrix_index` accepts separate nil and type flags for each coordinate,
ignores a flagged operand, and checks both coordinates independently after a
valid matrix base is established. It retains the element type on findings.
The base may also be a pointer to a matrix (including a distinct matrix
pointee and distinct pointer wrappers); its coordinates use the pointee's
matrix dimensions.
`matrix_index_base_type` borrows a valid type handle and artifact for the call,
follows up to 17 alias/distinct/pointer steps and at most one pointer, and
returns the element handle and pointer-crossing flag for a matrix, or zero
element for another or deeper type. It allocates and retains nothing; invalid
handles return an error. Results are deterministic for the artifact snapshot.
An invalid nonconstant matrix-index base reports the matrix-index-specific
`SEM012` at the base span before coordinate checking.
`check_matrix_type_base` reports `SEM012` at the supplied span for a type used
as a matrix-index expression base. It borrows the spelling and caller-owned
diagnostic buffers for the call, copies its message into the text buffer,
allocates nothing, and returns `.Exhausted` if the buffers cannot hold the finding.
`check_matrix_nil_base` has the same buffer and failure contract for an
untyped-nil base; it reports the written spelling and `untyped nil` domain.
`check_matrix_constant_base` classifies a caller-proven scalar constant and
reports the written spelling and its type at the supplied span. It borrows the
artifact and caller buffers for the call, allocates type-rendering text from
scratch, and copies the finding into the diagnostic text buffer. Invalid
operands and exhausted buffers return errors; it retains no input.
`check_slice` accepts explicit `low_is_nil` and `high_is_nil` flags for
untyped `nil` bounds; each flagged bound reports conversion to `int`, and
the corresponding operand is ignored. Absent bounds remain distinct from nil.
Its `low_is_type` and `high_is_type` flags report ambiguous type-as-value use
for a sliceable base and use zero for subsequent bounds-order recovery; flagged
operands are ignored. Invalid slice bases retain their own diagnostic instead.

Casts convert values into a resolved target type with constant
representability enforced: integers check range, floats round once
with overflow rejected, booleans pass only bools and runtime integers,
strings pass strings and u8 slices, enums convert through their base
without variant checks, distinct bindings convert through their base
domain keeping the nominal spelling, and pointers convert through
unsigned pointer-sized integers. Representable constants fold;
transmutes reinterpret bits between equal-sized types from explicit
extents and never fold. Cast violations report `SEM013` and transmute
violations `SEM014`. Cast heads quote the driver-supplied source
spelling when present, else the canonical value, with no trailing
period; failures carry the cannot note (fractional rationals toward
non-integer goals render through the truncation renderer, whole
pairs name the reduced integer), integer goals add the violated bound
worded as the maximum, and unsigned integer goals with small negative
constants the negative and wrapped-suggestion notes instead;
non-constant sides stay head-only. Cast goals and sources name
nominal definitions where they render, falling back to structural
(`^int`, `[4]f32`, `struct {x: int}`, `proc(^int) -> int`) and
operand-type spellings; platform integers keep their declared
`int`/`uint` names instead of resolved widths. Typed float-bits
truncations carry
our exact decimal expansion, a documented delta: the reference prints
unrelated text there. Conversion calls check arities through
`check_conversion_arity` with the same goal spelling: missing and
extra arguments, lone `field = value`, and mixed arguments. Union
conversion calls convert with declaration-style diagnostics through
`check_union_convert` (unique fits and nil conclude while ambiguous,
close, and rejected shapes report); every other union outcome keeps
the cast path. Type-query builtins (`size_of`, `align_of`) check
arities other than one at the call-end point through
`check_type_query_arity`, non-type non-value arguments at the
argument span through `check_type_query_expected`, lone
`field = value` calls at the whole call through
`check_builtin_field_call`, and mixed positional and named
arguments at each mixing argument through
`check_builtin_field_mixture`; all report `SEM013`. Builtin
length queries (`len`, `cap`) report domain mismatches at the
call span through `check_builtin_unsupported`, suggesting `card`
for bit sets. `render_len_domain` renders the reference domain
spelling for those diagnostics, naming untyped classes, nominal
types with aliases resolved, structural composites, and bit
sets. Only nominal `uintptr` converts to and from pointers, with
the conversion guidance note naming the required spelling.
Reflection queries (`type_info_of`) check arities other than one
at the call-end point through `check_type_query_arity`, and
non-type, non-typeid arguments at the argument span through
`check_type_info_expected`; all report `SEM013`.
Math builtins (`min`, `max`, `clamp`, `abs`) check through
`check_min_max_call` and `check_abs_call`: arities other than the
required count report at the call-end point through
`check_math_builtin_arity` (`min` and `max` with exactly one
argument report the two-or-more shape at the whole call through
`check_min_max_pair_arity` instead), lone `field = value` calls at
the whole call, and mixed positional and named arguments at each
mixing argument; all report `SEM013`. Orderedness reports `SEM009`
at the whole call (`max` reports later operands at their own span),
naming untyped classes, nominal types, and `invalid type` for
failed operands; failed operands past the domain root stay silent
and suppress folding and conversion. All-constant calls fold to
the winning operand (ties take the second; incomparable kinds
keep the `min` second and the `max` first; `clamp` folds as
`min(max(v, lo), hi)`); mixed typed domains mismatch pairwise at
the previous argument with `SEM009`; untyped rest converts toward
the first typed domain through the shared binary unification
(untyped strings toward string domains conclude). `abs` folds
constants to their magnitude (representability enforced for typed
integers with the bound note) and answers the operand type
otherwise; non-numeric operands report `SEM009`. Untyped zero
toward an enum goal carries the `nil` suggestion in binary and
builtin position.
Offset queries (`offset_of`, `offset_of_by_string`) check arities
through `check_offset_of_arity` (missing at the call-end point,
any other count at the first argument span) and
`check_offset_by_string_arity` (any other count at the call-end
point), selector shapes
through `check_offset_invalid_expression` and
`check_offset_chained`, value bases that are types through
`check_offset_not_expression`, parenthesized non-types through
`check_offset_expected_type`, non-identifier values through
`check_offset_not_type`, named values through
`check_offset_used_as_type`, non-identifier field arguments
through `check_offset_expected_identifier`, and non-constant
field strings through `check_offset_expected_string`; resolved
fields locate through `struct_field_location` (cumulative offsets
following `using` promotion, flagging pointer crossings), misses
report through `check_offset_field_missing` (suggesting close
direct fields), and pointer crossings through
`check_offset_embedded`; all report `SEM013`.

Calls match positional and named arguments against parameter symbols
in order: extra positionals fail once with exact counts and suppress
bound-argument conversion, unknown and
duplicate names fail each against the whole named argument while
value failures span the value, only the first missing parameter without
a recorded default fails, defaults fill the rest, and a positional
argument after a named one fails once at that argument through
`check_positional_after_named` with every other argument finding
skipped by the driver pre-scan. Failed calls keep
reference value shapes: overflows (extra positionals) answer
empty so outer positions collapse to the undetermined single
value, while every other failure (missing, unknown, duplicate,
or conversion) keeps the declared result type so outer positions
still check against it. `check_call_trial` classifies one failed
call silently for the driver, answering whether it overflowed
and whether it had binding failures. Missing fixed-array parameters with
scalar or union leaves render their structural array spelling and preserve
nominal union and distinct leaves. Other missing nominal parameter types retain
their declared names. Pointer chains to scalar or nominal leaves render their
structural prefixes and leaf names. Slices and maps with scalar components
render structurally. Typed arguments must equal the parameter
type; untyped constants convert
with representability enforced and score exact defaults first, then
same-domain, then cross-domain conversion, while untyped bools toward
integer goals (aliases resolved, distinct bindings unwrapped) report
the legacy shape and rank closer than hard failures.
Untyped numeric zero toward a boolean parameter adds the `false` suggestion
to the conversion diagnostic without changing argument ranking. `any` goals
take every value at every conversion site through the shared
converter, except compound assignment, which keeps strictness:
untyped values convert strictly, nil and typed outsiders take
the binary mismatch shape, and `any` values take the numeric
domain error. Drivers read
result counts to decide value positions and fill ordered result
types for expansion; void calls and calls with three or more results
used where one value is required report through the result-use
shapes, while pairs expand through driver-owned arity wordings.
Void calls as unary operands or as compound-assignment values and
indices report through their own shapes. Procedure groups
take driver-supplied members in declaration order with rendered
signatures, qualified names, declaration sites, and parameter
spellings; members naming groups are rejected by membership
validation. `render_group_signature` renders one concrete
procedure type as a candidate signature: named (`name: type`,
defaulted named parameters appending the written `= value`) or
bare parameters, a bare result for one synthesized result or a
parenthesized list otherwise (blank results render `: `-prefixed),
and no convention; unnamed defaulted parameters render bare without
their default, and unrenderable types, empty default spellings on
named defaulted parameters, overfull scopes, and unreadable members
fail closed. Default spellings arrive recorded with the parameter
constant as pool text. A single member checks
directly; multiple members trial silently with rollback, eliminate
binding-blocked candidates, and rank survivors by hard failures, then
close failures, then score. Concrete members trial here;
driver-triaged generics arrive classified (clean, failed, or
blocked) with a zero procedure type and never trial: a clean
concrete winner beats everything, without one a clean generic wins
by member index, without either failed generics cancel concrete
surfacing, and several hard failures never surface (a lone
concrete failure rechecks only with no failed generic). Single values splat toward fixed array
goals with the element conversion rules (fractional values fail
without truncation; slices never splat), scoring past the element
conversion so exact matches win. Conversion failures toward enum,
fixed array, slice, and struct goals report the legacy shape;
other goals keep the `got`, numeric, and assign shapes with
reference spellings for the composite goals. Type 0 goals (stubbed
unresolvable signatures) never fit and take the plain assign shape,
spelling the goal `invalid type`. Zero survivors and hard-tied survivors
fail with the no-match diagnostic, clean-tied survivors with the
ambiguous diagnostic, and a unique lone survivor rechecks with errors
surfacing unless fully clean, in which case it answers the first
result type, or the zero operand for void; generic winners answer
the member index with a zero type for the driver's instantiation
walk. The no-match diagnostic
lists display-filtered members: with a typed composite or nominal
first argument only members with an identical first parameter,
otherwise members whose first parameter could take the first
argument (scalar, pointer, distinct, and polymorphic goals, or no
parameters), falling back to every member when the filter empties;
calls without arguments list every member. The winner answers the
selected member's procedure type so callers fan out results exactly
like a direct call, or zero when no member was selected. No
supplied members report the no-match head with the argument lines
but no suggestions. When some member would take a positional
argument's address, the no-match head names that mismatched
argument (`mismatched argument #<n> in call to '<name>'`) at the
argument span and a suggestion block (`\tSuggestion:`,
`\t\t<name>(<args with & on the target>)`) replaces the
argument-type lines ahead of the candidates. The scan takes the
first positional slot (positional order, so named arguments never
shift it) where a concrete member's parameter is a pointer whose
element the argument converts to exactly: typed arguments by
identity, untyped constants by exact representability through the
shared conversion rules (untyped bools toward integer goals
count). Anything unreadable, unevaluated, named, spelling-free, or
past every member's arity takes the plain no-match. A typed
non-constant addressable direct argument against a pointer goal
naming exactly its type hints ``&<spelling>`` on the assign
diagnostic instead of the cast note; untyped values keep the
conversion shapes. Unevaluated arguments carry no type: their
bullets are omitted and display falls back to every member rather
than failing the diagnostic. `render_member_type` renders one member type
in reference spelling for membership diagnostics (legacy and retained basic
types, fixed, dynamic, fixed-capacity dynamic, enumerated and SIMD arrays,
slices, pointers, multi-pointers, SOA arrays and pointers, matrices, maps, bit
fields, bit sets, enums, brace-list unions, and retained variadic procedure
signatures). Nominal types use their definition name with aliases resolved.
An alias alone does not name an anonymous procedure or bit field. For other
nominal-capable types, the legacy fallback is the first type-name when every
candidate is an alias. Unrepresented decorations and other types not rendered
exactly fail closed. Completed checked generic record instances use the
definition name and declaration-ordered labelled arguments, for example
`Pair($T=int, $U=string)` or `Count($N=3)`; nested type arguments use the same
renderer. Parameter names are copied into artifact-owned storage. Alias identity
resolves to the instance. Incomplete instances, missing argument metadata, and
constant arguments other than represented integers fail closed rather than
printing an unverified spelling. Anonymous records with more than 16 fields use
the reference shorthand. Procedure signatures render every parameter and result
in declaration order, and union spellings render every variant in declaration
order, without fixed member-count limits. `render_group_signature` likewise
renders each parameter and result in order without a fixed count limit.
Intermediate spellings and the result use caller scratch, and allocation failure
returns false. Contiguous pointer, slice, array, SIMD, matrix, enumerated-array
element and map-value constructors render iteratively with no fixed chain-length
limit; invalid references fail closed. Branching index/key and other recursive
type shapes retain a diagnostic depth guard.
`render_deref_type` renders one
dereference-operand type for the `Cannot dereference` diagnostic:
unions, procedures and bit fields keep their nominal definition name where
available; anonymous procedures render their signature, bit sets render as
`bit_set[Elem]`, and anything else renders through `render_member_type`, failing when
nothing renders so callers stay silent instead of guessing. `proc_shape_match` compares
procedure shapes for duplication (parameter and result types in
order, ignoring names, defaults, and the outer procedure's convention while
respecting conventions on procedure-valued parameters and results, with any
polymorphic variable equal to any other). Group diagnostics span the
callee name (the suggested argument for mismatched-argument heads)
and carry continuation lines (argument types, candidate
overloads) in diagnostic notes for verbatim structured rendering;
no-match candidate lines align the `::` and `at` columns while
ambiguous ties carry no padding.
Call violations report `SEM015`. Call checking borrows operands and
caller diagnostic buffers for the call and retains nothing except
scratch-owned note storage living as long as the diagnostics.
`check_call_callee` reports one call against a non-procedure callee,
naming the callee with its member spelling at the given span:
typeless constants answer their untyped domain while values keep
their nominal or structural spelling.
Single-note emitters copy through `own_note` so escaping slices
outlive the call; a stack-backed note slice would dangle and fail
rendering validation.

Polymorphic calls bind positionally and by name with the call
slice's binding diagnostics, infer variables from bound arguments
in parameter order with first binding winning, and convert bound
arguments toward substituted patterns with the shared conversion
rules. Untyped sides bind their default type and typed sides bind
exactly; specialization patterns match composite kinds and bind
nested variables, mismatching with their own diagnostic and
skipping conversion for that argument. Fixed array lengths match
exactly in patterns and specializations: plain-pattern conflicts
report `Cannot determine polymorphic type from parameter` while
specialization conflicts reuse the constraint diagnostic, both
with `[<count>]<element>` argument spellings. Array lengths bound
from `$N` arguments descend without count-matching when the element
mentions no polymorphic variable, so conversion reports the length
failure against the driver's composed `[V]element` goal spelling;
variable elements keep the inference miss. Length values read from
call arguments through `poly_length_value` in element counts,
distinguishing bound, negative, overflowing, non-constant, and
non-integer shapes for the driver's instantiation diagnostics. The
`$` declaration and call shapes (parameter defaults, non-constant
arguments, invalid counts and bounds) live beside the other
`SEM024` emitters. Variables no argument
determines report at their first defaulted parameter; defaults never
infer. The first failing driver-evaluated where condition reports at
its declaration span with the condition, the definitions, and the
caller location in notes. Result types answer substituted. Result
types naming undeclared variables report at declaration with the
previous declaration as a label when known. Where verdicts,
condition text, definitions, and caller renderings arrive evaluated
from the driver, which owns `$` scopes and syntax. Polymorphic
violations report `SEM024`; reused binding and conversion
diagnostics keep the call slice's codes. Poly checking borrows operands and
caller buffers and retains nothing except scratch-owned note
storage living as long as the diagnostics.

`check_or_else_value` checks one evaluated, non-poisoned fallback against a
nonzero result type using declaration conversion rules. Typed mismatches use
`in or_else`; untyped false-to-integer failures include the empty-literal hint.
Untyped numeric zero toward pointer, multi-pointer, slice, map, or procedure
results suggests `nil`; other untyped failures retain the untyped-value head.
Zero toward raw pointers and type identifiers suggests `nil`, while zero toward
`string` or `cstring` suggests an empty string, retaining the conversion's folded value.
Numeric zero toward a struct or distinct struct suggests an empty composite literal.
Untyped enum and distinct-enum fallback failures use the untyped conversion head;
numeric zero suggests `nil` and string values include enum-member notes.
When a union conversion's close variant is an integer, an untyped false fallback
uses the same empty-literal hint as a direct integer goal.
Union fallback diagnostics name the nominal union where one exists and render
its variant types in the conversion notes. Numeric zero that cannot resolve a
variant suggests `nil`, or an empty composite for a no-nil union.
For an untyped boolean fallback against an integer-element array, including
nested and distinct arrays, or a close union variant of that shape, the failed
conversion names the scalar element.
Nonconstant boolean-result fallbacks instead name the complete array type.
Runtime boolean-result fallbacks to unions select a unique boolean variant,
preferring scalar booleans over boolean arrays; equal candidates are ambiguous.
Without a matching variant, an `any` variant receives the conversion finding,
otherwise the union's alternatives are listed.
Untyped boolean constants prefer the best matching boolean variant, including
the default boolean over a sized boolean when both are otherwise eligible.
It borrows the artifact, value, target, scratch allocator, and diagnostic buffers;
note storage lives in scratch until consumed. Invalid operands or exhausted
buffers return errors, not success.

Declarations match names against expanded values with optional
declared types, per-value default inference, zero initialization, and
constant requirements. Values carry the driver-rendered source and
folded spellings, the bare-identifier name when the value is one,
a poisoned flag suppressing follow-ons for already-reported values,
an only-undeclared flag marking poisoned values whose evaluation
reported only undeclared names starting at the value's own position
(or a bare use that still does not resolve), and a nil flag marking
the `nil` literal, which carries no operand; poisoned values skip
classification and conversion outright, and poisoned constants skip
the invalid-declaration follow-on only when only-undeclared holds.
`reported_only_undeclared` answers the window predicate over
drained findings. Values
sharing one source span expand from one multi-result expression, so
a conversion failure or an already-reported value suppresses only
the later siblings of that same expansion; empty spans never group.
Call arguments carry the same poisoned flag with the same sibling
rule while still counting for arity, plus an explicit nil flag:
`nil` arguments carry no operand, so classification would fail
them as invalid values; the flag routes them to the untyped-nil
side instead. Untyped
`nil` reports `SEM025` at the name point, constant `nil` reports the
not-constant shape, and typed `nil` converts toward its goal, fitting
pointers, procedures, maps, slices, unions, and enums (where `nil`
is the zero value) while other goals take the legacy shape. Conversion failures tailor the tail by position
(variable, constant, assignment): typed mismatches take the `Cannot
assign` shape with the position tail, quoting generic integer
sources with their declared `int`/`uint` spelling rather than the
target-resolved width and array sources with their count and element
spellings, untyped failures take the `got`
shape, integer overflow takes the numeric head with the violated
bound as a note (a negative value toward an unsigned goal takes
the negative note with the wrapped suggestion when it sits below
the maximum instead), and enum goals plus untyped bools toward
integer goals take the legacy shape quoting the source spelling. Values carrying an
untyped numeric zero toward a boolean goal (including sized, aliased, and
distinct booleans) append the `false` suggestion to the declaration or assignment
conversion diagnostic. Other values and goals keep their existing diagnostics.
Values carrying an
invalid-type rendering report the assign-a-type shape naming the
rendered type instead of converting; inferred declarations append
the inference note naming the variable while annotated
declarations never do, and constant declarations stay silent for
invalid types whose site already reported. Union goals score each
variant with the shared rules, where the unique best fit wins, tied
fits and multiple close matches report ambiguous, a lone close match
reports with the variant spelling, and anything else lists every
variant in declaration order. Distinct goals stay nominal for typed
values while untyped values convert toward the unwrapped base,
including nilability, union scoring, and integer bounds; typed
constant declarations additionally note the declared name for
identifier values, and typed constants with non-constant identifier
values report that name-site shape before the not-constant shape.
Procedure values render their signature as the mismatch source:
`proc` with the normalized convention (`odin` omitted, `c`
renamed to `cdecl`), parenthesized parameter types, and no suffix
for void, one bare type for a single result, or a parenthesized
list for several; unrenderable signatures keep the operand
fallback. Pointer and multi-pointer sources render their element
through member rendering against the target description, keeping
the operand fallback when unrenderable. Typed constants bound to
procedure values report only
the name-site shape with no not-constant follow-up.
Assignments match mutable targets against values with
plain conversion or compound operators; blank targets discard any
value without conversion (untyped values fit, untyped `nil`
reports at the value, compound operators report the blank-use
shape at the target); compound operators need
exactly one target and one value, and conversion runs before
validity, which uses compound spellings, while shifts and string
concatenation reuse the operator slice's rules. Matrix and
fixed-array goals take element-wise compound shapes instead:
same-shape values and convertible untyped scalars conclude
while typed outsiders mismatch with the operator-appropriate
spelling at the operator point. Same-shaped boolean arrays accept
bitwise and/or assignments but reject arithmetic and remainder;
the same rules apply to untyped and matching typed boolean scalars,
including flexible boolean results. Same-shaped floating-point arrays
reject remainder; integer and float arrays also broadcast matching typed
leaf scalars in compound assignments under their respective operator domains.
Untyped numeric scalar operands to float-array remainder assignments report
conversion failures first, then the integer-only operator error.
Same-shaped nested integer, enum, and bit-set arrays accept compound
bitwise and/or under the same leaf-domain rules as binary bitwise pairs.
Same-shaped string arrays reject compound concatenation and other arithmetic,
pointer and struct arrays reject arithmetic, and enum and bit-set arrays reject
remainder; bit-set multiplication/division retain their specific diagnostic.
Matching typed enum and bit-set leaf scalars use the same compound rules.
Matching typed string, pointer, and struct scalars use their array's compound
operator-domain findings; untyped strings use the string-array rules after
conversion.
Declaration and
assignment violations report `SEM016`, with plain-assignment
count mismatches located at the first target name.
Values also carry a driver-verified `addressable` flag, default false.
A typed non-constant value missing a pointer goal whose element equals
its type receives the `&<spelling>` suggestion when that flag holds,
before any cast note. A pointer value assigned to its element type
suggests removing a leading `&` or appending `^` to its spelling.
This flag changes diagnostics only: conversion
still fails. The checker borrows the flag and spelling for the call,
allocates escaping notes on scratch, and reports text/note exhaustion
through the existing error path. Declaration checking borrows
operands and caller diagnostic buffers for the call, answers one
type per name, and retains nothing.

Signatures check parameter and result bindings with defaults: a bare
identifier naming another parameter reports the conversion mismatch first
if its type does not fit, otherwise it reports the parameter-reference error.
For a mismatched bare name with a pointer type, including through distinct
wrappers, whose exact pointee is the goal, the finding includes a dereference
suggestion. A caller-proven addressable non-parameter bare name whose type
is the exact pointee of the goal receives an address suggestion first. The
caller supplies `default_addressable` for this borrowed binding only; it is
false unless addressability was established. Otherwise compatible distinct types or matching struct shapes
suggest an explicit cast. Compound defaults must be constant, nil converts
toward the binding, and every default converts toward its binding type with the shared
conversion rules, inferring the type when the binding leaves it
out. A nonconstant compound reports a conversion mismatch before its
constant requirement when conversion fails; otherwise it reports the constant
requirement. Untyped numeric zero toward a boolean binding adds the `false`
suggestion to its conversion diagnostic. An untyped constant false or a
constant-false boolean result toward an integer binding adds the empty-literal
suggestion. Failed constant boolean
conversion to an integer array reports the leaf integer type without that
suggestion, including nested and distinct arrays; enum and other array bindings
retain their own conversion wording. Untyped numeric zero toward a pointer,
multi-pointer, slice, map, or procedure binding adds the `nil` suggestion,
including through distinct wrappers. Untyped numeric zero toward raw pointers
suggests `nil`; toward strings and cstrings it suggests the empty string.
Untyped failures toward aggregate goals
and multi-pointers take the reference head with no `got` tail. Recorded parameter defaults carry
the written spelling as pool text alongside the constant for
candidate signatures. The legacy call binder recognizes any recorded default;
retained callers use the originating checker's proof to distinguish runtime
defaults from unproved zero-valued tombstones. Calling conventions are
syntax-owned. Signature violations report `SEM017`. Signature
checking borrows operands and caller diagnostic buffers for the call,
answers one type per binding with parameters first, and retains
nothing. Procedure introspection answers parameter types in symbol
order (`proc_param_types`), the normalized calling head
(`proc_calling_head`: bare `proc`, `proc "cdecl"`, or
`proc "stdcall"`, trailing space only with a convention), and the
`contextless` test (`proc_is_contextless`); non-procedure types and
unreadable conventions fail closed with no diagnostics.

Returns compare counts against the procedure's result types, with
bare returns filling named results only, then convert matched values
pairwise with the shared rules. `nil` values convert through the
shared nilable rules with the single-value arity tail naming
`untyped nil`, and union results take the union tails with the
driver-rendered result spelling. Untyped numeric zero toward a boolean
result adds the `false` suggestion to its conversion diagnostic.
Already-reported values skip
conversion while still counting, and values sharing one source span
follow the expansion sibling rule. Count-only bare returns report
against the result count without types. Values carrying an
invalid-type rendering report the return-statement tail naming
the rendered type instead of converting. Return violations report
`SEM018`.
Return checking borrows operands and caller diagnostic buffers for
the call and retains nothing.

Conditions check boolean domains, with `when` additionally requiring
constant values; evaluated conditions fold to the taken branch,
unknown unless a constant boolean. Condition violations report
`SEM019`. Loops iterate
arrays, slices, strings, and maps behind one pointer dereference,
defaulting untyped iterables first and answering value/index or
key/value types for one or two variables, with arity reporting
before iterability. Multi-result calls iterate by splat: one name
takes the first result behind a boolean final, several names take
leading results behind matching counts, and count mismatches still
bind what fits while final-type failures bind nothing. Non-iterable
operands report the driver's iterable spelling with the nominal type
name where one exists, and empty `nil` operands report as untyped
nil instead of staying silent. Distinct bindings unwrap to their
base representation, so distinct arrays, slices, strings, maps,
and pointers iterate like the underlying type. `#reverse` walks
its loop with checking intact but refuses range headers at the
`for` keyword over a clean header only, and refuses map iterables
there once classified. `#unroll` amounts must be constant integers
of at least one, quoting the written spelling for non-constant or
non-integer amounts and the folded value below one; second and
named arguments report at their own spans. `for` post statements
must be simple: declarations report `SEM020` at the declaration.
A lone binding that names a visible variable whose type matches
the membership-test operand (map keys, bit-set elements) reports
`SEM020` at the binding with the scratch-owned membership-test
note; mismatched types, constants, and all other iterables shadow
silently, and inline loops never report it. Unlabeled `break` and
`continue` directly inside `#unroll` report the inline restriction
without diverging. Loop
violations report `SEM020`. `#unroll` inputs restrict to arrays,
strings, and enums (behind distinct bindings, without pointer
dereference), reporting at the input with the written spelling
and the rendered type; types never iterate as values (only enum
types iterate through the normal entry), reporting the
type-shape at the input instead. Switches convert untyped cases toward valued operands and
boolean for tagless switches while typed cases must match, naming
both declared domains on mismatch, with
constant duplicates labeled; branches check placement from nesting
flags, and second defaults report against the first. Type
switches check union tags with per-item types: non-union tags
report at the tag, non-type items and unknown variants report at
the item, repeated types and `nil` report against the first, and
uncovered variants report at a point at the switch start
unless partial, with the exhaustiveness finding before item
findings; exactly one binding name precedes `in` (blanks count,
reported zero-width at the operator), and `#partial` over a value switch requires an enum tag
instead (other tags report at the tag, tagless switches at the
body open) and otherwise checks like a plain switch; second type-switch
defaults report capitalized against the first, and type-switch
`fallthrough` reports zero-width at the branch start. Labeled
branches resolve against the driver-supplied target, with scope
names that are not labels and non-loop continue targets
reported, while missing names stay for the ordinary use entry;
repeated labels report at the second declaration, and blank
labels report at declaration and use. No labeled
branch runs inside a defer, and returns never run inside one
either. Switch and branch violations report `SEM021`. Optional-result
exits validate their operands and construct context: `or_else`,
`or_return`, `or_break`, and `or_continue` need a two-result call
whose last result is boolean (or nilable, except the control
exits which need boolean), quoting the last type on rejection;
Single boolean and pointer `or_else` value findings render their type without
quotation marks. `or_return` needs enclosing results (named when several) with the
end value converting to the single result, and never runs inside
a defer; unlabeled `or_break`/`or_continue` need an enclosing
non-inline loop (or switch for `or_break`) with `or_continue`
refusing switch labels, and neither runs inside a defer;
labeled deferred optional branches report at the label with labeled wording,
while unlabeled deferred branches report at the expression;
statement-position `or_else` with a diverging void fallback stays
clean while other valued forms report unused. Optional-exit
violations report `SEM034`. Defers accept
anything but bare value expressions, quoting the driver-rendered
spelling; deferred declarations report separately at the `defer`
span. Defer violations report `SEM022`. Statement checking
borrows operands and caller diagnostic buffers for the call and
retains nothing. Procedure bodies fold driver-classified control
flow into return completion: only the final statement decides,
since earlier completions fall into the code that follows them;
`if` needs an else with both sides
completing, `when` folds on the driver's constant, only
unconditional loops inherit completion, and switches need a default
with every case completing; only procedures with no results
are exempt. Body-completion violations report `SEM023`. Body
checking borrows the driver's statement tree for the call and
retains nothing. Statements after a `return`, `break`, or
`continue` report separately with the diverging keyword, as do
statements after a diverging builtin call (`panic` or
`unreachable` completing `Diverge`); unreachable violations report
`SEM026`.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.

`retained_check_program(input: Retained_Program_Input) ->
(Retained_Program_Result, Error)` borrows the complete dependency-ordered selected
graph of files and their immutable snapshots and trees for the duration of the call.
The caller authenticates that selection against the graph; an incomplete selection
does not authorize the result. Package
indices are zero-based and less than `package_count`; each file supplies
nonnegative declaration capacity in records and statement capacity in node
IDs, literal readers, and the same authentic whole-file tree and source
required by retained collection. Empty foreign blocks and their conditional
inventory do not consume declaration capacity; the checker sizes foreign
block, member, conditional and import queues from their syntax occurrences,
including inactive branches, independently of the caller's declaration
capacity. The caller supplies
the initial and runtime package indices, target, options, and a scratch
allocator. `universe_metadata` is forwarded unchanged to
`retained_initialize_universe` and has its same selected-invocation evidence,
borrowing, and failure requirements; omitted values remain unknown.
`dynamic_map_calls` is forwarded unchanged to each nested check with the same
selected-invocation requirement as `Retained_Check_Input`.
`intrinsics_metadata` is forwarded unchanged to `retained_initialize_intrinsics`
when an intrinsics package is imported, with its same evidence, borrowing and
failure requirements. In that case an explicitly known intrinsics target must
equal the program target.
`file_reader` is forwarded unchanged to each nested check and has the provider,
provenance, borrowing, cache, failure and cancellation requirements of
`Retained_Check_Input` above.
`published_findings` optionally supplies an initially empty caller-owned
diagnostic sink with zero error limit and promotion disabled. The checker
copies sorted, merged findings to it only on a completed result. Its buffers
and allocator, including any grown storage, belong to the caller and must
remain live through consumption. Capacity or allocation failures propagate
without publishing a partial result. Without this publication capability the
call remains uncovered after checking, even if it has no findings.
`error_limit` is a nonnegative error count; zero selects the
reference default of 36. Warning promotion follows `options.warnings_as_errors`.
`source_location_policy` and `source_location_files` are borrowed unchanged
by every subcheck and have the explicit reference-mode, file/path provenance,
and lifetime requirements of `Retained_Check_Input` above. Unknown policy or
missing mappings fail closed where a source-location value needs them.
`package_inventory` is borrowed unchanged by every subcheck and has the
selected-reference completeness, contents, and lifetime requirements of
`Retained_Check_Input` above.
During whole-program checking, represented procedure literals encountered in
package-variable initializers are prepared as values in Resolution and their
anonymous bodies are queued for Bodies, independently of whether the variable
is used. The queue retains only artifact-scoped handles and source node IDs
for the borrowed graph; it is checker-owned, copied by generic trials, rolled
back with trial state, and released with the checker. A literal body uses its
declaring file scope and does not inherit the variable's name as a procedure
name. Direct expression and entity checks outside whole-program checking do
not gain this body-queue capability.
`target_features_proven` is forwarded unchanged to every subcheck and has the
same reference-profile and selected-feature proof requirements as the
corresponding `Retained_Check_Input` field.
With `disable_init_fini`, procedure signature preparation checks an authenticated
top-level single-name declaration with exactly one unvalued `init` or `fini`
attribute, then records the disabled-attribute error at the procedure name
after signature checking. Missing diagnostic storage, polymorphic instances,
other attributes and other attribute combinations remain uncovered. This
finding alone does not establish whole-program diagnostic completeness.
`imports` supplies each direct file import, including attributed imports,
exactly once: its file index and declaration node, resolved target
package index, actual import name and name span. The caller authenticates these
against the selected graph and source; intrinsics and builtin imports are
identified explicitly and use separate initialized virtual package scopes.
The builtin package has only the known type aliases described above and does
not constitute a complete package. A direct
import without a resolved target is uncovered. Invalid indices, duplicate import
records, mismatched source spans and invalid trees are errors. The call owns and destroys its
semantic artifact, checker, scopes, and temporary declaration buffers; it
retains no input and performs no I/O. Its diagnostic buffers grow on demand
through the supplied scratch allocator; all generations remain live through
the call and are released before return. Name-collision validation grows
temporary buffers on demand up to the original graph-derived record and byte
capacities, preserving exhaustion when those capacities are insufficient.
Cancellation is between calls. It
propagates allocation and invalid-input failures rather than authorizing a
source rejection.

The program checker owns a private obligation ledger for the lifetime of the
call. Each recorded item retains a static kind name, the original source span,
syntax kind, and the Thor recording procedure's static origin. Repeated records
at the same kind and span are idempotent. Temporary generic checkpoints restore
the recorded prefix on rollback, and speculative checker forks do not share
the ledger. Ordinary nonstatic, non-thread-local body variables and named
results record a stack-size obligation when their target-explicit extent is
greater than 262144 bytes or the extent cannot be established. A `for`
condition's checked, unparenthesized root comparison records an unsigned-loop
obligation when its
unsigned side is compared as greater-or-equal to an exact integer zero, or
zero is compared as less-or-equal to an unsigned side. The condition is not
re-evaluated. The graph check temporarily borrows the current tree and node only
while evaluating that condition and restores the previous state afterward.
Parameter defaults whose resolved parameter type is `typeid` record a
`Typeid_Default` obligation at the unparenthesized type span; result defaults
remain separate. A dependency cycle records `Import_Cycle` at a cycle edge.
A nonassignment loop post records `Loop_Post`; a single bit-set or map
iteration binding matching an outer binding of its element/key type records
`Loop_Membership_Shadow`. A direct body constant that shadows a named result
records `Named_Result_Shadow`. A checked `none`-convention procedure body
records `Procedure_None`; a distinct SIMD or SOA-pointer declaration records
`Distinct_SIMD` or `Distinct_SOA_Pointer` respectively; a distinct type used
inside a helper or another distinct type records `Nested_Distinct_Use`; and a logical
operation involving distinct Boolean operands records
`Logical_Distinct`. A discarded invalid-arity trap or unreachable call records
`Diverging_Arity_Result`. Unmodeled local attributes, deferred forward-name
lookup, generic value-error recovery, postfix optional-exit composition, and
discarded type-valued optional exits record `Local_Attribute`,
`Deferred_Forward_Name`, `Generic_Value_Recovery`,
`Postfix_Exit_Parentheses`, and `Optional_Type_Statement` respectively.
False generic procedure or record `where` conditions record
`Generic_Where_False` while reference repetition of their diagnostic remains
unproven; the probe does not transport a worker-count proof.
An expression statement whose checked operand is invalid records
`Invalid_Expression_Statement` at the expression span while its possible
unused-expression diagnostic and recovery are unproven.
The distinct-type, logical and convention obligations are
conservative; they do not themselves publish a diagnostic.
Other scope-usage obligations remain separate. Ledger allocation uses the
supplied scratch allocator and failure propagates; no source or syntax storage
is retained. At the final stage the
first item, if any, is returned as `Uncovered_Construct` with its kind, span,
syntax kind, and static origin. Kind and origin strings are immutable program
storage and remain valid after return. With no item, no uncovered construct,
and a publication sink, the result is completed; `has_errors` distinguishes a
checked rejection from an error-free completion. Warnings remain findings.
This development result does not authorize lowering or production compilation.

Collection defers conditional and file-level expression checking and retains
an authenticated inventory of supported foreign blocks, members, conditionals
and recognized foreign imports. Other uncovered collection events remain
independent. Eligible constant and procedure declarations with an unvalued
`builtin` attribute in the designated runtime package are also bound in the
universe to the same declaration entity. Runtime file conditionals are selected
before other packages' file conditionals, and declarations from selected
runtime branches receive the same binding; inactive branches do not. Selected
declarations already promoted to type names retain their selected status when
their registered identity is revisited. Package,
file and lexical names still shadow these bindings. A repeated or valued
`builtin` attribute remains uncovered. These bindings do not prove that the
universe or the virtual builtin package is complete.
Resolved direct imports are bound after collection; unprovided or
unresolved imports remain uncovered. Import attributes are checked before
binding: empty attributes are accepted and a sole no-argument `require` is
retained as a use fact; other, duplicate, or valued attributes remain uncovered
rather than being ignored.
Every single-path foreign import, including
one in a conditional branch, requires a matching authoritative resolved-path
fact before later diagnostics can be published; empty lists also remain
uncovered. Nonempty brace lists defer their path checks. Pending records alone
are not path validation. Missing evidence stops the call at `Imports`.
Otherwise the call checks collected names, selects file-level and
recorded foreign conditional declarations and pending active statements,
registers their resulting names, rechecks names, and checks every retained
foreign block before resolving other declarations.
Before selecting namespace conditionals, the call scans all selected files
for their conditional sources, enclosing-source relationships, and potential
declaration names. The source graph follows runtime and package order. A guarded
unqualified lookup forces matching visible sources and their enclosing sources
before looking up the name. A selected branch contributes its immediate
declarations and statements; nested sources are resolved independently and
inactive sources contribute nothing. File-private value names are forced only
from their own file. Cyclic source resolution and unproven names remain
uncovered; this does not implement the reference's cyclic global-when trial
search or authorize diagnostics for an absent conditional name. The graph
borrows source text only during the call, allocates from scratch, performs no
I/O, and is destroyed before return. It retains no tree, snapshot, or text
pointer after the call.
The constructor establishes conditional-source completeness after collection
and import binding; standalone conditional collection requires the caller to
supply the complete selected graph and collected bindings. The call retains
pending IDs in owned per-file buffers, merges them with direct file statements
in source/preorder order, and checks them while the input trees remain live.
Inactive statements are not checked. Insufficient capacity propagates
`Exhausted` and never authorizes a result. An emitted finding without the whole-program ordering proof, an
uncovered conditional, or insufficient binding evidence remains uncovered at
its corresponding stage.
Known bindings resolve after collection. The installed reference name
inventories do not by themselves establish lexical completeness or the members
of the virtual builtin package; name misses remain uncovered.
The optional `foreign_import_paths` supplies the exact provenance-checked
foreign-path facts required by retained collection, conditional checking and
early single-path checking, including explicitly named imports; the call
borrows them read-only and does not resolve paths. Its producer must attest
that each matching single literal's selected-reference early path setup
completed without diagnostics, including for unselected `when` branches.
The call then resolves registered non-foreign constants and variables and procedure signatures on demand,
checks each resolved procedure's entry signature with the selected runtime and
bedrock policies, queues its authenticated procedure-expression node,
checks deferred file-level statements, checks every prepared body including
library bodies, and checks for a missing initial entry. After bodies it checks
the attributes and values of each active inventoried foreign import. A
single-literal import with an authoritative resolved-path fact proceeds past
this obligation when the path does not end in a case-insensitive C, C++ or
header extension. Required imports record a required retention root. Findings,
prohibited extensions and path lists without per-entry resolution evidence
remain uncovered; the call does not treat them as valid imports. Path checking
does not test library existence. After imports, the call compares explicitly
named and exported procedures against one another and against registered
foreign procedures and variables. Unique names pass this obligation, except
that a foreign or non-runtime procedure link name `main` remains uncovered.
An Odin procedure in the designated runtime package may use that name.
Foreign-only repeated names pass when the checker proves their types similar:
identical types, pointer/multipointer/procedure pairs, and equal-size integer
or integer/boolean pairs using the supplied target layout. For procedure
signatures it also checks parameter and result counts, variadic policy and
index, and each component's similarity; calling convention does not affect
this test. Other repeated foreign names and every mixed or repeated Odin
procedure name remain uncovered, without predicting a diagnostic or treating
unproven similarity as inequality. Inactive conditional declarations do not
contribute names. These checks alone do not authorize successful compilation.
The call propagates the first uncovered syntax or builtin event. It retains
findings from completed procedure bodies, then sorts and publishes them only
if all remaining graph checks and recorded obligations permit completion.
Findings from stages whose recovery is not established remain uncovered.
The optional development-only `body_census` borrows an exclusive
`Retained_Body_Census` with `count = 0` and caller-owned fixed-capacity record
storage. Once the bodies stage is reached, it checks each queued body in order,
records that body's first uncovered event or completed diagnostic outcome, and
restores the complete by-value diagnostic sink after every body. A record
contains the normal stage, kind, builtin identity and source span, the
enclosing procedure's name span, whether the body stopped with diagnostics
rather than an uncovered event, the number of buffered diagnostics, and the
first uncovered reporting origin. Diagnostic-only records have no origin. An
uncovered body may also have buffered partial diagnostics, which are counted
but never published. Completed bodies without diagnostics have no record.
Insufficient record capacity returns `Exhausted` with the recorded prefix;
other subcheck failures propagate. The caller retains the record values and
must keep the source snapshots live to interpret spans. The checker retains
neither the census nor its storage, performs no I/O for it, and allocates no
record storage. Its regular scratch and diagnostic allocation rules still
apply. If any body is recorded, the overall result is the first record's
uncovered result and never a successful check; earlier-stage stops remain
unchanged. Census results are development observations, not proof of
whole-program checking or publishable diagnostics. Results are deterministic
for equal inputs and allocator behavior; cancellation is between calls.
An authenticated polymorphic procedure declaration whose parameters and
results are proven by the retained generic-header rules, whose represented
attributes and calling convention are valid, and whose body is present remains
unresolved as a template. Its `where` clause and body are checked on
instantiation instead of during declaration traversal. Unknown parameter
forms, declaration attributes, result obligations, or entry-point signatures
remain uncovered; deferral does not itself resolve a generic call or prove
whole-program completeness.
Generic result types that the reference recognizes as dependent on a bound
polymorphic type are deferred without checking their expressions until
instantiation. Its dependency scan follows call arguments and callee, explicit
compound-literal types, selectors and index bases, unary and pointer operands,
array/map components and parentheses. It does not inspect binary operands,
index operands or compound-literal elements. Ordinary value parameters and
unspecialized typeid parameters are not polymorphic type bindings for this
scan. Other result types retain the ordinary header proof.
The specialization of a polymorphic type is checked before its own name is
bound. It may resolve earlier parameter bindings or an enclosing-scope type;
an unresolved self-reference does not authorize template deferral.
Specialized `typeid` parameters likewise check their specialization before
binding their names. Parenthesizing the whole `typeid/...` expression has a
different reference interpretation and remains uncovered.
Deferred generic headers accept represented dynamic-array patterns, proven
pointer-like `#no_alias` parameters, independently checked integer
`#any_int` parameters, and checked defaults that do not reference earlier
header bindings. Constant parameter types include proven enum and fixed-array,
enumerated-array, SIMD and matrix types whose elements admit constants; slices
and other nonconstant types remain uncovered. SIMD array patterns accept symbolic counts and element types;
concrete counts must be supported powers of two and concrete element types
must satisfy the vector element rules. SIMD overload-pattern equivalence remains
uncovered rather than being treated as an SOA pattern. Nested procedure types
may use previously bound generic types in checked parameter and result types;
this includes polymorphic typeid parameters without making ordinary typeid
values into type bindings. Their local names shadow outer bindings and must be
unique. Unsupported nested
defaults, variadics and tags remain uncovered. Polymorphic names declared by a
nested signature are also bound in the outer generic scope after the nested
signature is proven; collisions in either scope remain uncovered.
Default expressions use a signature scope and the written
calling convention's context availability. Represented bounds and type-assertion checking tags are
validated before deferral. Ordinary signatures retain `#no_alias` on proven
pointer-like parameters and their bodies use the checked signature. A resolved
non-pointer parameter group reports the reference error at its first name, or
the first byte of an unnamed type, and drops the policy for recovery. Without
a diagnostic sink it remains uncovered. Calls carrying the policy remain uncovered.
Record patterns in these headers resolve the record's authenticated parameter
list, check positional or named argument association and arity, and register
symbolic names in the procedure header. A symbolic record value argument can
stand in both type and count positions until specialization; deduction binds
it to the record instance's exact value. Type arguments retain their type
binding. Concrete arguments use the ordinary checked type or constant rules.
Unknown forms and unproven bindings remain uncovered. Record fields and
conditions still require instantiation, and this header proof alone neither
checks calls nor authorizes lowering.
When the optional generic-header diagnostic entry has a sink, proven
positional record arity and type/value argument mismatches record their
reference-shaped findings; missing sinks and other argument errors remain
uncovered. The whole-program entry still treats those findings as uncovered
until ordering and completeness are established.
`#no_broadcast` on represented generic procedure parameters other than type
parameters may be validated for template deferral; ordinary signatures and
calls retain no such proof.
Generic headers may defer a single non-C variadic parameter with a proven
element type and independently checked trailing defaults.
Fixed-array lengths and fixed-capacity dynamic-array capacities in deferred
headers may be independently checked integer constants, unconstrained
polymorphic type names, or authenticated polymorphic value parameters.
Specialized generic lengths, runtime variables, typeid value parameters,
and unproven count expressions remain uncovered.
Represented SOA array, slice, and dynamic-array patterns in deferred headers
accept polymorphic element types after their component obligations are proven;
dynamic SOA patterns also require a proven runtime allocator type. Concrete
element types are checked through ordinary SOA resolution. A header binding
shadows any enclosing declaration with the same name during these proofs.
Named result types are checked before their names enter the signature scope.
Blank or duplicate result names and unproven result types remain uncovered.
Completed enum types are proven through their checked backing types.
Deferred generic headers validate optional-result tags against two results:
`#optional_ok` accepts a proven Boolean or polymorphic second result, and
`#optional_allocator_error` requires the selected runtime allocator-error type.
Polymorphic map patterns in deferred headers require a proven generic or
pointer-like polymorphic key, valid key and value type obligations, and
resolved runtime map-support types. Their runtime type dependencies are
recorded on the declaration. Concrete-key hasher dependencies, bedrock maps,
and unproven key forms remain uncovered.
For a generic bit-set element, the reference does not check or bind the
written backing type during header checking. Concrete element and backing
obligations remain with ordinary bit-set resolution.
For a collection event on a file-level `Region` containing one parsed foreign
declaration, the first syntax kind and span identify that declaration instead
of its structural wrapper. This refinement reports the existing event; it
does not check, skip, or authorize the declaration.
Resolved constants may also supply authenticated builtin, generic-record,
procedure-value, or procedure-group operands. A declared procedure group
replays its registered declaration after its symbol is promoted to group kind.
An untyped file- or local-scope constant alias of a resolved procedure group becomes
its own group and retains an ordered copy of that group's members, including
for qualified imports and chained aliases. Member storage uses the artifact
allocator; failures preserve the previous member prefix.
Promoted type names replay their registered declaration as type operands, and
only variable operands qualify as resolved variables; a generic procedure
template is not a checked declaration. These subchecks do not prove
dependency-SCC scheduling, complete scope lookup, checked control flow,
initialization, liveness or lowering.
Semantic emission increments the error budget before append and stops on the
first excess error. Held collection release retains the first budgeted errors
and all unpromoted warnings, counts all held errors, then stops if over budget.
For observed findings the call orders by reference byte offset, line, column
and source path and merges equal positions, preserving the first sorted headline
and distinct notes. Equal positions retain insertion order in small ranges;
larger ranges use the reference's unstable partition ordering, so tie selection
depends on the full pre-merge finding sequence. These operations do not make an uncovered run a source
rejection or prove global reference emission order.
The first unsupported binding-affecting item in input file order is reported
with stage `Collection`, syntax kind, and source byte span. A complete
collection alone is not evidence that the program has been checked. Missing
package-scope or universe evidence causes scope-dependent operations to remain
uncovered; even if all earlier obligations are established, remaining
whole-program obligations stop at `Completeness`. Neither result authorizes
success or source diagnostics. Allocation and collection order are deterministic
for identical ordered inputs.

`Raw_Pointer` is a plain artifact-scoped type identity. Construction and
publication use the same ownership, allocation, invalid-ID, and lifetime
rules as other plain types. Its size and alignment use the injected
pointer extent. It accepts `nil` and implicit conversion from typed
pointers (including distinct pointer bindings), while assignment in the
opposite direction requires a cast. Pointer and multipointer casts,
`uintptr` casts, nil conversion, and comparisons use the explicit target
and caller diagnostic buffers. Raw-pointer dereference, indexing, slicing,
and bitwise operations retain their operand-specific diagnostics. Cast
notes borrow scratch for the caller-defined diagnostic lifetime; failures
propagate through existing error results. No type or conversion operation
performs I/O or establishes liveness roots.

`check_no_alias_parameter` borrows an artifact-owned resolved type and caller
message buffers for one call. It follows transparent aliases and distinct
wrappers and accepts pointers, multi-pointers, raw pointers, cstrings, and
procedure types. Other valid types, including unresolved type variables,
produce one SEM017 error at the caller-supplied parameter-token span. Invalid
handles fail without a source diagnostic; exhausted diagnostic buffers report
the ordinary capacity error. No storage is retained or allocated.

`artifact_mark_parameter_no_alias` records the no-alias policy on an existing
variable symbol belonging to a procedure's parameter scope. The caller checks
that the parameter type satisfies `check_no_alias_parameter` before recording
it. The flag is returned by `symbol_info`, remains artifact-owned and immutable
after publication, and does not alter procedure overload shape or ordinary
assignment compatibility. The call retains no borrowed input and allocates
nothing; invalid symbols, non-variable symbols, and sealed artifacts return the
usual artifact errors without changing storage.

`is_no_alias_parameter_type` answers the same eligibility rule without
emitting diagnostics. `check_no_alias_nonpointer` emits the same finding when
the caller has established from the outer type syntax that the type cannot be
pointer-like, even if inner names have not resolved. Both borrow inputs only
for the call, allocate nothing, and use ordinary artifact or diagnostic errors.
`infer_parameter_default_type` infers a non-nil operand's type using the usual
untyped defaults and can append the inferred builtin type to the writable
artifact. `check_parameter_nil_inference` reports an untyped nil default at its
caller-supplied declaration span and adds the no-capture note when requested.
It borrows its inputs for the call, uses caller scratch for note storage, and
returns allocation failure without publishing a partial finding.
`check_invalid_parameter_default` reports assignment of a supplied operand or
untyped nil to an already-invalid parameter type at the supplied span, using
its supplied spelling and target description. The artifact and spelling are
borrowed for the call; diagnostic buffers and scratch obey the signature
checking lifetime. Invalid handles and exhausted buffers return ordinary errors.
`check_parameter_default_reference` reports a bare default reference to another
parameter at the caller-supplied span. It borrows caller buffers for the call,
allocates nothing, and returns ordinary diagnostic capacity errors.

`Operand.known_nil` identifies a typed nil result without asserting it is a
compile-time constant. `artifact_param_default_nil` records an explicit typed
nil default for an existing nilable variable parameter, retaining its spelling
in the artifact. It rejects invalid symbols or non-nilable types and preserves
the recorded prefix on allocation failure. `parameter_default_value` borrows
the artifact for the call and returns a constant ID, a typed-nil flag, and a
presence flag; failed-default tombstones, checker-proven runtime defaults and
checker-proven compound defaults have zero ID and false nil flag, distinct from
a typed nil default. Only the originating retained checker can distinguish and
prove the latter defaults.
Both values remain artifact-scoped
and no internal storage is exposed. Reassignment cannot invalidate either a
recorded nil default or a no-alias parameter policy.

`check_by_ptr_parameter` borrows an artifact-owned parameter type and caller
message buffers. It rejects pointer-like types with SEM017 and accepts other
resolved types, including type variables pending specialization. The companion
`check_by_ptr_pointer` reports the same finding when outer pointer-like syntax
establishes it before its element resolves. Neither retains input or allocates;
invalid handles and exhausted buffers return ordinary semantic errors.
`artifact_mark_parameter_by_ptr` records the policy on a variable parameter
whose resolved type is not pointer-like. `symbol_info` returns the flag; it is
artifact-owned, survives publication, and may not be invalidated by changing
the symbol's type or kind. Calls use ordinary artifact lifetime and failure
rules. Generic consumers must check the substituted type again at each
specialization before using the policy.

`check_no_capture_parameter` borrows a resolved parameter type and diagnostic
buffers. It defers when the type contains a polymorphic variable; otherwise it
reports the reference's pointer-like or non-pointer diagnostic at the supplied
span. `check_no_capture_shape` reports the same resolved outer-type result when
the caller has established it from syntax. `artifact_mark_parameter_no_capture`
records the deferred policy only on a variable parameter whose type contains a
polymorphic variable. `symbol_info` returns the artifact-owned flag, which is
immutable after publication; type and kind changes cannot invalidate it. The non-pointer diagnostic allocates its one-note slice from the caller's
scratch allocator; it lives through diagnostic consumption and the caller owns
its release. The calls retain no input and use ordinary artifact, allocation,
and buffer errors.
Generic specialization must check the substituted type before using the policy.

`is_any_int_parameter_type` borrows an artifact and answers whether a valid
resolved type is an integer or enum after unwrapping aliases and distinct
bindings. Invalid handles fail without a diagnostic. It allocates and retains
nothing. `artifact_mark_parameter_any_int` records that validated policy on a
variable symbol. The artifact owns the flag, `symbol_info` returns it, and
publication makes it immutable; changing its type or kind cannot invalidate
the recorded policy. Both procedures use the ordinary artifact error rules.

For a bound `#any_int` parameter with an integer goal, call matching accepts
other typed integer and enum arguments, ranking them behind exact matches.
Untyped values still undergo ordinary representability checks; enum goals
retain ordinary argument conversion. The policy follows the parameter symbol
in the called procedure type and applies equally during overload trials.

`check_any_int_parameter` checks one artifact-owned type at the supplied
source span. It emits SEM017 for a non-integer type, rendering the resolved type and an optional specialization. It borrows the
artifact, target, diagnostic
buffers and scratch allocator for the call; diagnostics live in the supplied
buffers. Invalid types and exhausted buffers return the ordinary errors.
`Poly_Param.any_int` carries the same argument policy through generic
inference; callers supply it for each declared parameter.

`render_member_type` renders polymorphic variables with their `$` prefix,
including when nested in a composite type.

`render_group_signature` includes the `#any_int` policy on each annotated
parameter when rendering overload candidates.

The `#any_int` diagnostic renders anonymous procedure and bit-set types
structurally when no nominal spelling exists.

`check_any_int_invalid` reports the `#any_int` finding for a type that the
caller has established is invalid. It borrows diagnostic buffers for the call,
retains and allocates nothing, and reports ordinary buffer exhaustion.

`check_parameter_value_type` reports a value used as a parameter type at
the caller-supplied span. It borrows the name and diagnostic buffers for the
call, retains and allocates nothing, and reports ordinary buffer exhaustion.

`check_any_int_invalid_shape` reports the `#any_int` finding using a
caller-rendered unresolved type spelling, copied into the diagnostic text
buffer. It borrows its inputs for the call, retains and allocates nothing,
and reports ordinary buffer exhaustion.

`ARRAY_COUNT_LIMIT` is the maximum accepted array count, in elements, for
the configured language policy. `check_recovery_array_count` borrows a
canonical integer text, span, scratch allocator, and diagnostic buffers for
one call and retains no input. It returns a count in 0 through the limit, or
zero with a SEM008 finding and `Negative_Count` or `Overflow`; malformed
text returns `Invalid_Value` without a finding. Scratch allocation failures
and exhausted buffers return their ordinary errors. It is deterministic and
performs no I/O.

`check_recovery_array_non_integer` reports a non-integer array count at
the supplied span, appending a caller-supplied expression spelling when
nonempty. It borrows the spelling and diagnostic buffers for the call,
retains and allocates nothing, and returns ordinary buffer errors.

`is_map_key_type` borrows an artifact and a type handle for one call. It
resolves aliases and checks distinct types, arrays, structs, and
unions recursively; pointers and procedures terminate the check. It returns
false for `any`, slices, maps, and structurally zero-sized keys, and an
error for invalid handles or types
and for nesting beyond the recursion limit. It allocates and retains nothing
and performs no I/O.

`check_invalid_map_key` appends SEM037 at the supplied whole-map span using
the supplied key spelling. It borrows its inputs and diagnostic buffers for
one call, copies the spelling into the text buffer, retains and allocates
nothing, and reports ordinary buffer exhaustion.

`check_failed_type_name` reports a type use whose declaration has already
failed at the caller-supplied span. It borrows the name and diagnostic buffers
for one call, copies the name into the text buffer, allocates and retains
nothing, and reports ordinary buffer exhaustion.

`render_member_type` also renders anonymous procedure signatures within
composite types and empty unions using the caller-owned scratch allocator.

`Array_Constant_Element` pairs a zero-based `u64` index with an existing
artifact-owned constant ID. `artifact_constant_array` requires an array
type, indices below its element count, unique indices, and already-recorded
values whose types equal the element type. It copies the supplied entries in
order, retains no caller storage, and returns an artifact-owned constant ID.
Entries may be sparse; absent indices remain distinct from initialized zero
values. Invalid handles, kinds, indices, duplicate indices, and mismatched
types fail without recording a constant. Allocation and size failures use the
ordinary artifact errors. Publication checks every reference and its ordering;
published artifacts reject construction.

`artifact_constant_array_fill` records an array with the same already-recorded,
type-matching element at every index, without allocating per-element entries.
It has the same ownership, publication, failure, and reference-order rules as
`artifact_constant_array`; zero-length arrays accept a valid fill but expose no
elements. This representation is distinct from a sparse array.

`array_constant_element` borrows an artifact and returns an existing element
ID or `found=false` for an absent index; invalid IDs, kinds, and indices return
errors. It allocates and retains nothing. `check_index` folds explicit array
constant elements including uniform fills, validates constant-array bounds even when runtime bounds
checking is disabled, and reports variable or absent constant indices with
notes owned by the supplied scratch allocator. These operations are deterministic
and perform no I/O.

For plain assignment, an immutable target reports at its own span and an
independently invalid value is still checked; poisoned values retain their
own findings. Compound assignment checks the operation first and reports an
immutable target only when that check succeeds. Integer compound division
and remainder reject a constant zero divisor at the value span. Type values
in compound assignment report the expression/type ambiguity. These checks
borrow their inputs and diagnostic buffers, retain no values, and use the
caller-supplied scratch allocator for temporary conversion work.
For `check_binary_wide`, constant division and remainder by zero report at the
supplied right-operand span, with remainder-specific wording; `check_binary`
uses its single supplied span for both operands and the operator.
`reported_zero_divisor` recognizes those semantic findings in a caller-supplied
diagnostic batch. It borrows the batch only for the call and allocates nothing.

Indexing a distinct fixed-array value follows distinct and alias bindings to
the array shape for element types and bounds, while retaining the operand's
nominal type for other checks. This traversal borrows the artifact and does
not allocate or retain storage.

Array constant construction, lookup, and publication follow distinct and
alias chains without a fixed nesting limit; type references are acyclic by
construction. The existing artifact ownership and error rules apply.

`Declare_Value.structural_failure` means an invalid value already reported its
structural error. When it is also poisoned, constant declaration checking
suppresses the redundant invalid-declaration finding. The field has no effect
on clean values, conversion checking, or ownership.

`Constant_Kind.Nil` is an artifact-owned typed nil element with no text.
`check_composite_nil` checks nil against an element type, reports conversion
failures at the supplied span, and returns a typed known-nil operand. It
records a constant for pointer, multi-pointer, procedure, map, slice, enum,
bit-set, and nilable union goals; `any`, `cstring`, `typeid`, and raw pointer
goals return a nonconstant operand. Distinct and alias chains are followed.
Union goals require an attached nil policy; absent policy returns Unresolved.
Recording requires a writable artifact and reports allocation and size errors.
The operation borrows diagnostic buffers and scratch only for the call;
publication validates nil constant types. It is deterministic and performs no I/O.

`convert_nil_array_element` accepts a typed nil constant and an element goal.
Equal types preserve the ID; a permitted conversion to raw pointer records a
new typed nil constant, while other goals return found=false. The call uses
caller scratch and the writable artifact, retains no borrowed storage,
returns allocation and type errors, and performs no I/O. Standalone constant
declarations of nil procedure values report at the declared name.

Union nil conversion, equality, casts, and composite elements consult the
attached policy: tagged unions accept nil and no-nil unions reject it. A
union without an attached policy retains the default tagged behavior for
ordinary conversion and comparison; composite nil checking requires a policy.
These checks borrow operands and diagnostic buffers for the call.

`Call_Argument.is_nil` marks a nil literal without an operand. Call matching
checks it against the parameter type using the normal nil conversion rules;
its spelling and span are borrowed for the call and retained only through the
caller diagnostic buffers.

`proc_named_param_type` looks up a nonblank parameter name only within the
procedure parameter scope and returns its type and whether it was found. It
borrows the name, allocates and retains nothing, and reports invalid handles,
non-procedure types, or dangling parameter types. Results are deterministic.

`check_missing_composite_type` reports SEM027 at the supplied literal span.
It borrows caller diagnostic buffers, retains nothing, and returns Exhausted
if they cannot hold the finding. It is deterministic and performs no I/O.

`fork_artifact` copies a valid artifact into an independently owned, writable
artifact using the supplied allocator, even if the source was published.
Every pre-fork handle maps to the same numeric handle in the copy; new handles
belong only to the artifact that creates them. The copy owns all tables and
text, retains no source storage, and remains valid after source destruction.
Checked constant-return and call-return records are copied with their
artifact-scoped procedure handles and source spans; call dependency edges are
preserved. Empty-procedure records are copied with their handles and spans as
well, and independently added records remain local to the fork. Copying
these records does not establish package completeness or root policy.
The caller destroys it. Invalid handles and allocators and allocation failures
return errors with no fork; partially allocated storage is released. It performs
no I/O and is deterministic for the same source and allocator behavior.

A group call may mark a bare compound argument with `is_composite` and its
written spelling. For every concrete member, `composite_fits` must then have
one entry per supplied argument; entries for other arguments are ignored.
The caller checks each literal against that member's bound goal in isolation
and supplies whether it succeeded. Binding and hard conversion failures rank
first, followed by contextual success, close conversion failures, and the
ordinary conversion score. The selected
member is returned to the caller, which must recheck its literals and publish
their findings and values. Group diagnostics render the written literal as
untyped. Missing outcome entries return Invalid_Value without a finding.
Borrowed slices and strings live only for the call, which uses caller scratch
and retains no input storage. The operation is deterministic and performs no I/O.

`proc_argument_goals` maps already-expanded arguments to procedure parameter
types in input order. Positional arguments consume successive slots; named
arguments use nonblank parameter names, including repeated names. Extra slots,
unknown names, and the blank name produce zero. Binding errors and defaults
remain the call checker's responsibility. The output must have at least one
slot per argument; extra output slots are untouched. Invalid handles, a
non-procedure type, untyped parameters, or insufficient output capacity return
an error without changing output. The function borrows the artifact, argument
names, and output for the call, retains nothing, allocates nothing, performs no
I/O, and is deterministic. IDs in the output belong to the supplied artifact.

Untyped false passed to an integer parameter carries the reference composite
zero-value suggestion; true and enum goals retain their ordinary diagnostics.
Distinct parameter goals render their nominal names in call diagnostics.

Computed boolean conversion diagnostics suggest a zero literal only when
the constant result is false and the destination is an integer type.

`composite_fields` follows alias and distinct chains to the underlying struct
without a depth limit. It returns fields in declaration order and the full count
even when the caller buffer is shorter. Non-structs return `is_struct=false`.
It borrows the artifact and output for the call, allocates and retains nothing,
and reports invalid type references. Returned names follow the artifact’s
existing borrowed-name lifetime. It is deterministic and performs no I/O.

Procedure-group argument notes render nil literals as `untyped nil`, including
named arguments, while preserving their source order.

`artifact_proc_signature_text` records one caller-rendered, nonempty signature for an existing procedure type in a writable artifact. The artifact copies the supplied bytes; the caller retains ownership of its input and may release it immediately. A procedure may be recorded once. Invalid handles, non-procedure types, empty text, duplicates, capacity limits, and allocation failures return an error without adding a record. Publication validates the procedure and text bounds; forks own independent copies. The text does not affect type identity. When present, `render_group_signature` returns a copy using its scratch allocator; otherwise it renders the semantic signature as before.

`Retained_Procedure_ID` is a nonzero artifact-scoped handle for one prepared
source procedure literal. `retained_prepare_procedure_handle(input, report)`
requires the real direct procedure expression and registered package/file
owner used by `retained_prepare_procedure_signature`. It validates the
registered declaration and the matching file, tree and snapshot, and
prepares its represented signature, including resolved parameter and result
types and explicit calling conventions. Every referenced signature type must
be proven complete; variadic, optional and C-vararg handles remain
uncovered.
It rejects an existing owner type that differs from that signature. Identical
retries return the same handle and signature; distinct owners have distinct
handles even when their signatures are identical. Other syntax and unresolved
associations remain uncovered. Preparation checks represented signature
attributes but no body, effects, declaration completeness or lowering, and publishes no
resolved declaration.

`retained_prepare_nested_procedure_handle(input, parent, owner, report)`
prepares an empty-parameter, no-result literal directly in an associated
procedure body. The caller first prepares the parent handle, registers its
body scope using the exact returned signature, registers the child's lexical
constant declaration with that signature, and supplies the same input used
by `retained_prepare_nested_procedure`. `parent` identifies the immediate
enclosing literal; `owner` identifies the actual child declaration, while
`input.retention_owner` remains the root package procedure. The operation
authenticates the live body association, declaration file, source name, value
node and parent signature, and records the child handle only after preparing
its real signature and nested capture-boundary scope. Name-dependent signatures,
other declaration shapes and unproved scopes remain uncovered. An error may
leave unused types, scopes or a checker-owned nested association but never
the attempted artifact record. Repeating an identical preparation returns
the same handle while that body association remains live. The caller must
separately check parameters, bodies, declaration timing, capture diagnostics
and completeness before treating a literal as checked.

`retained_procedure_info(artifact, procedure)` returns a copy of the owner,
declaring file scope, file ID, declaration/expression/body node IDs and
prepared signature for a root. For a nested literal, the declaring scope is
the lexical body scope, `parent` is its immediate enclosing procedure handle
and `procedure_scope` is its artifact-owned `.Nested` capture boundary; those
two fields are zero for roots. `retained_procedure_for_owner(artifact, owner)` returns
the recorded handle or `Unresolved`. Queries revalidate the owner, its scope
and any subsequently assigned type and signature shape; invalid
handles or changed invariants return an error. No mutable storage or tree
pointer is exposed. Source node IDs are meaningful only in the same file's
original immutable graph tree: for an artifact's lifetime the caller must not
reuse a file ID for different contents or substitute a different tree when
interpreting these IDs. The artifact owns the record and signature, which
survive checker destruction; a fork copies the records and preserves their
numeric handles in independently owned storage. A failed preparation can leave
unused types but never a partial record. Preparation allocates with the checker, artifact
and caller scratch allocators; queries allocate and retain nothing. Calls are
deterministic for identical input and artifact state, perform no I/O, and allow
cancellation between calls. Legacy publication still rejects retained
procedure types. None of these operations authorizes compilation.

## Retained statement checking

`retained_check_procedure_body(input, report)` checks a real direct package
procedure expression. `input.node` is that expression, `input.scope` is its
declaring file scope, `input.retention_owner` is its registered procedure
symbol, and `declaration_files` must contain the matching live tree and
snapshot. `enclosing_procedure` must be zero on entry. The checker prepares
and verifies the source-associated procedure handle before inspecting the body,
using the signature and body authenticated by that handle. If the owner
already has a type, it must equal that prepared signature.
The entry creates a procedure scope beneath the declaring file scope, binds
parameters as values and named results as variables, and dispatches the body
block through `check_retained_statement`. Callers supply the complete
package/file declarations and imports for the selected build before checking a
body; an unresolved name in the resulting lexical chain is diagnosed.
Vet/style options and file tags are not assumed absent. Selected files with
`#+build` or the supported `#+private`, `#+private package` and `#+private file`
tags do not alter body checking; file selection and collection must already
have established their effects. When invocation vet flags are empty, file vet
tags containing only recognized negated flags also leave vetting disabled.
File feature lists containing only `using-stmt` and `!using-stmt` apply
negation within each tag and combine tags by union. Other unrepresented file
policies remain uncovered. Context availability is
not inferred. Diverging bodies must
terminate; a return reports at the return keyword and fallthrough reports the reference missing-diverging-call finding at
the closing brace, including the procedure name when known.

The statement termination analysis follows the checked lexical scopes of
control statements and blocks to identify resolved compile-time constants,
including constants after a return; it does not re-evaluate them.
It recognizes final returns, nested blocks,
`if` with two terminating branches,
unconditional loops without unproven exits, and switches with a terminating
default and terminating cases are recognized. Conditional loops fall through.
Checked optional breaks record their resolved target; an exit targeting a
loop or switch makes that construct fall through, while exits targeting an
inner construct do not. A break rejected across a defer also affects the
nearest enclosing loop or switch for reference missing-return diagnostics;
this is not evidence that the branch has a valid control-flow target.
An expression statement records termination when its unchanged, successfully
checked `No_Value` operand carries divergence evidence, no diagnostic was
added during its checking, and both the call-scoped flow collector and
diagnostic sink are present. It reports the reference's unreachable-statement
diagnostic at that statement if executable statements follow; compile-time
constant declarations are not executable statements. A `defer` statement
does not inherit its child's termination. Calls without either checked flow
classification and exits whose termination is not proven fail closed. A proven
nondiverging ordinary call may be used as a statement even when it returns
values; calls with unproven result-consumption requirements remain uncovered.
Transformed call results do not inherit that statement permission. A proven
fallthrough reports the appropriate reference missing-return or missing-diverging-call
finding at the closing brace, requiring a diagnostic sink. This is
diagnostic evidence only and does not publish checked-body or lowering evidence.

The call borrows the tree, snapshot, declaration files, report and diagnostic
buffers for its duration. Signature types and procedure/body scopes belong to
the checker artifact and can remain allocated after an error or uncovered
result. The procedure handle can remain recorded even when the body fails or
is uncovered; it is signature and source association only. No owner type,
checked-body record, or lowering evidence is published.
Errors and uncovered results can leave partial diagnostics; retries may
allocate new types and scopes and repeat diagnostics, so callers must manage
diagnostic state. `None` means the covered body was semantically checked,
not that compilation or artifact publication is authorized.
Allocation, invalid-input and diagnostic-capacity failures propagate; an
uncovered construct updates the report. Calls are deterministic
and perform no I/O; cancellation is between calls.

`Retained_Check_Input.control_flow` is reserved for statement checking and must
be zero at external entry points. The body entry creates and destroys its own
call-scoped collector, which records only checked branch targets and statement
completion and never exposes storage or retains syntax. The body uses those
facts only after successful full dispatch; allocation failure or incomplete
checking cannot establish termination.

The body walker enters parameters and polymorphic bindings before the body,
and introduces ordinary local variables only after checking their initializers.
Direct local constants and constants in selected body `when` branches are
collected before sequential variables. An un-attributed, single-name local
constructed type declaration directly in a lexical block resolves and binds
its artifact-owned type in that scope; named types retain their nominal
identity. A canonical typeid name is not inferred for a local declaration,
so consumers requiring one must fail closed. Selected `when` statements introduce
ordinary locals when checked. Their conditions are checked again against the
live sequential scope; a nonconstant condition reports the reference finding,
and a changed branch selection remains uncovered. A nested procedure cannot capture outer ordinary local
variables, but can resolve static locals, visible constants and package declarations. The
body records scope-to-source associations for resolving lexical declarations;
these call-scoped associations use scratch proportional to the scopes entered.
The caller must not mutate source, scopes or bindings during the body call.

A supported labeled statement binds its label in a scope enclosing only its
attached target, so it shadows outer names there but not afterward. The live
body records each label's symbol and target; repeated names in the same
procedure receive the reference duplicate-label diagnostic at the later name.
Labeled branches resolve through the same checked lexical lookup and require an
enclosing associated target. A resolved non-label or a continue to a non-loop
label reports the reference diagnostic at the name; a missing name reports
`Undeclared name` at the label, while unsupported targets fail closed.
An `or_break`, including an invalid or deferred labeled form, records the
nearest lexical exit and enclosing labeled loops for missing-return recovery,
stopping at inline-loop and procedure boundaries. Unresolved ordinary labeled
branches do not. Blank label declarations report at the declaration and
introduce no binding; blank branch labels report the ordinary blank-value
diagnostic without lookup. A non-identifier label expression reports at the
expression, introduces no binding, and still checks the attached statement.
A label used as an expression reports at the
identifier and yields an invalid operand. The attached statement remains checked. When a resolved target is inside a
defer, the branch records the reference's labeled-defer diagnostic at the
label. Type-switch cases participate in the same branch resolution: a break
targets the switch, while a continue searches past it for an enclosing loop.
Type switches may carry labels, and continuing to one reports the non-loop
label diagnostic. A labeled branch followed by a statement reports unreachable code
before its target diagnostics, including inside deferred blocks. A labeled break records
the target and each exited loop or switch; a labeled continue records only
exited inner loops or switches. This flow evidence also applies to an invalid
deferred branch for reference missing-return recovery. Termination consults this checked flow
evidence. Label tables and scopes are independent across nested procedures.

Ordinary range-for bodies also accept checked slice, dynamic-array,
fixed-dynamic-array and string operands. Array-like iteration binds a value of
the element type and an `int` index; `string` and `string16` iteration binds a
`rune` and an `int` index. String constants are accepted as well as runtime
values. Checked interval operands bind a value of the unified endpoint type
and an `int` index; invalid or unproved intervals fail closed after any
reference finding. A proven enumerated array binds its element type and its
enum index type. A proven map operand instead binds its key type first and
its value type second, including when only the key is named. A proven enum
type operand binds the enum type and an `int` index. Iterator bindings
for a proven bit-set value bind one element of its element type; a second
binding reports the reference limit at its name and is not introduced. A
bit-set type operand fails closed. A value pointer to a supported iterable is
implicitly dereferenced once before classifying it; another pointer layer
remains uncovered. Iterator bindings are read-only except a map's second
binding or a slice or dynamic-array's first binding marked `&`, which is mutable.
The first binding of a fixed, enumerated, or fixed-capacity dynamic array is
mutable when marked `&` and the operand is addressable or a pointer.
Unrepresented addressable binders fail closed. Bindings apply to block and single-statement
`do` bodies. An initializer is checked in the loop scope before the iteration
expression.

Nested body checking composes the inner capture-boundary scope with its
parent scope after the enclosing body has been checked. The parent scope and
call-scoped associations remain live until each child returns. Resolving a lexical declaration from a nested
body restores its associated body context; a package declaration has no body
context. Missing or mismatched associations fail closed.

Procedure expressions reached inside a checked body prepare their own signature,
bind it in a nested capture-boundary scope, and queue their body with independent
flow and lexical evidence. The enclosing body maintains a call-scoped
association keyed by its declaration owner and literal node; it exposes no
storage and is destroyed when the enclosing check returns. A checked signature
may be used before its queued body, but the enclosing body cannot succeed until
all queued bodies succeed. Unproved signatures fail closed. Anonymous missing-return
findings omit the procedure name; directly named lexical procedure declarations
use their declared name. Prepared scopes and signature types remain artifact
owned even if checking fails.
For a named lexical procedure whose non-polymorphic signature is resolved but
whose body is absent, the checker records the reference diagnostic at the name
point and keeps its signature usable for subsequent checking. Its association
has no body or body scope and is never treated as checked-body or lowering
evidence. Without a diagnostic sink, or when the signature is unproved, it
remains uncovered.
Local procedure declarations are collected with other forward-visible
constants. Their registered signatures are procedure values while their
bodies are queued; they are compile-time declarations, not executable
statements. Unproved recursive or mutually dependent signatures remain uncovered.
Attributed local procedure declarations are collected through their wrapper
and checked before use. `cold` accepts an omitted value or a proven constant
boolean; a proven non-boolean constant records the reference diagnostic at the
attribute and leaves the policy disabled. Without a diagnostic sink, that
case remains uncovered. Its policy is owned by the checker, copied to trial
checkers and rolled back with trial state. Unsupported or unproved attributes remain
uncovered. Attribute expression checking accepts both retained file and local
attribute value representations.

Precollected local constants are checked even when not referenced. Once their
constant values are proven they do not count as executable statements for
unreachable-statement or missing-return analysis. A failed precollection or
resolution may leave artifact-owned symbols, declarations or values but does
not authorize a successful body; retrying the body creates fresh body scopes.

`Retained_Check_Input.enclosing_procedure` is zero outside a procedure or a
resolved retained procedure signature owned by the same checker artifact. The
caller passes the innermost procedure signature throughout its body and nested
statement and expression checks. An out-of-range, non-procedure, or non-retained
handle returns `Invalid_Type`. The handle is borrowed for the call; its owner
must remain live. This field identifies the enclosing signature only: it does
not report lexical `context` availability, which can change within a body.
`context_availability` separately states whether the implicit context is
available at the evaluation site. Its zero/default `Unknown` is not proof of
either availability or absence. The caller may supply `Available` or
`Unavailable` only after establishing the reference's scope flags and relevant
feature settings. Context-sensitive expression and call checks must report
uncovered for `Unknown` and also enforce any independent calling-convention
rules; a signature alone does not establish context availability for an
arbitrary external input. For an authenticated body with supported file
policy, checking initializes the procedure scope from its written calling
convention and copies availability into each child scope when it is opened.
A direct assignment to `context`, including transparent parentheses, defines
it in the current lexical scope before checking assignment operands; that
definition does not escape into parent or sibling scopes. The scope state is
call-local and does not authorize lowering.
`signature_scope` is zero at external entry points. Type checking temporarily
sets it to its owned parameter block while checking a procedure signature,
restores it for nested signatures, and clears it when entering a body or another
declaration. It permits context checking only within that block or a descendant;
it does not extend the block's lifetime or authorize use outside the call.

Statement dispatch checks each statement through its corresponding general
handler. Each checked block creates an artifact-owned block scope with the
supplied scope as parent, then checks its statements in order. Unsupported
statements and expressions report uncovered through their own handlers. Local
declarations require known vet/style options and file tags. A control body
consisting solely of a local declaration reports the reference's unused-name
diagnostic for each named binding.
Direct returns are checked in any block. Outside a defer, each return followed
by another nonempty statement reports the unreachable-statements error at the
return before checking its operands and subsequent statements. Returns inside a
defer report their own defer error instead and do not imply unreachable code.
Valid unlabeled `break` and `continue` followed by a nonempty statement report
the corresponding unreachable-statements error at the branch. An invalid
branch reports its own target error instead.
The body entry separately derives the termination evidence described above.

An if opens a scope, checks its initializer when present, then its condition, and checks
both its block or `do` body and any block, `do`, or nested-if alternative in order.
Initializer bindings remain within that scope, including both branches.
A covered non-boolean value condition records an error at the expression; an
invalid condition's existing finding is preserved while its branches are
checked. Conditions, branches and type categories that need further checking
report uncovered. Branch blocks allocate their own child scopes. The scope
rules above continue to apply inside both branches. A `do` statement is checked
in its own child scope and contributes its checked termination evidence.

Unlabeled `break` resolves to the nearest enclosing ordinary loop or value
switch case, and unlabeled `continue` to the nearest ordinary loop. A defer
boundary hides enclosing targets but retains targets nested inside the deferred
statement. An `#unroll` body also hides outer unlabeled targets and outer
termination targets while retaining nested ordinary loop or switch targets;
its header is outside that boundary. Labeled branches can still reach an
associated enclosing target. A missing target reports the reference finding at the keyword point
when a sink is supplied. Labeled branches, unresolved inline loops and type
switch targets remain uncovered. A `fallthrough` proven to
be outside a case or followed by a nonempty statement in its case/block chain,
or nested under an ordinary conditional, loop, or defer, reports the illegal
position finding at its keyword point. A proven case-tail `fallthrough` through
plain blocks is accepted with active body and flow evidence. For checked
result-bearing bodies, a terminal `fallthrough` contributes termination
evidence even when its placement was diagnosed; a later nonempty statement
or a nonterminating enclosing conditional still determines completion.
Within a type-switch case it instead reports the type-switch-specific
diagnostic, except across a nested defer where the ordinary illegal-position
finding takes precedence. Checked value and type switches require a default
and terminating case bodies to contribute termination. Unproven wrappers remain
uncovered. A checked break records its
reference termination target in the call-scoped flow collector when active;
this may differ from its valid branch target across a defer, and does not
publish lowering evidence.

Expression statements check simple identifier, literal, parenthesized and unary
spellings through the expression dispatcher. Boolean-status optional exits,
including transparently parenthesized ones, are checked through the same
dispatcher and carry statement-discard evidence on their resulting operands.
Successfully checked ordinary no-value calls with explicit fallthrough evidence
fall through; the statement requires a diagnostic sink and no new finding
during the call.
Successfully checked direct basic-directive calls may discard their value in
statement position, including parenthesized calls. Expressions that transform
the directive result are not treated as directive-call statements. Findings
produced by the directive are preserved.
Optional branches with a boolean or nilable
status also check their nearest lexical target: `or_break` accepts a non-unrolled loop
body or value-switch case body, while `or_continue` accepts a non-unrolled loop
body. Missing targets are diagnosed. Deferred branches also report a defer
error after a missing-target diagnostic, each consuming an error-budget slot.
A deferred block hides targets outside it while retaining nested
targets. Labeled branches use the lexical body's resolved label and flow
collector, including the reference's defer and target-kind diagnostics.
Type-switch cases remain uncovered. A checked `or_break`
records its resolved target in the call-scoped collector when one is active;
it does not publish control-flow or lowering evidence.
A boolean- or nilable-status `or_return` statement accepts a final procedure
result when the assignment predicate proves the conversion, including `any`.
Boolean statuses also allow conversion among boolean types. Multiple results must be named;
otherwise it reports the reference's named-results error at the expression.
For a status proven neither boolean nor nilable, optional exits first report the
optional-value diagnostic at the child. Branches then report their status
constraint at the exit; all exits continue with their result, target and defer
rules, consuming a separate budget slot for each finding.
Boxing into `any` remains uncovered when retention or no-RTTI policy applies.
When the final result is proven incompatible, it reports the reference
assignment diagnostic and result-type note. An unnamed multiple-result
signature reports the named-results diagnostic first, followed by any assignment
diagnostic and its note. Each finding consumes a separate error-budget slot.
The operand may be scalar or a checked tuple; statement position
discards its successful value. Statuses whose nilability is not proven and
other unproven result conversions remain uncovered.
In a defer, these status forms report the defer error at the expression after
the missing-result error for void procedures, the unnamed-results error and any
assignment diagnostic. Each finding consumes a separate error-budget slot.
A value produces the reference's
unused-expression error; a basic type produces its type-as-statement error using
the resolved type identity. A child finding is preserved without a duplicate
statement finding. Other spellings and operand modes report uncovered; a missing
sink also reports uncovered when a statement finding is required.

An `or_return`, `or_break`, or `or_continue` expression checks its child with the enclosing expected type.
If the child returns an invalid operand, its existing findings are preserved,
the operand retains the outer expression's provenance, and optional-exit
splitting is not attempted. Child errors and missing diagnostic evidence
propagate normally.

The package-private `retained_check_optional_exit(input: Retained_Check_Input,
report: ^Uncovered_Report, value: Retained_Operand) -> (Retained_Operand, Error)`
checks an `or_return`, `or_break`, or `or_continue` expression using the actual
operand previously returned by expression checking of its direct child in the
same tree and checker. The caller must pass that checked operand unchanged and
must preserve its diagnostics and contextual type hint; matching node provenance
is validated, but the operation cannot authenticate the checking transaction.
For an invalid child it preserves the child finding without checking the exit
context. A no-result call or a type used as an expression reports the reference
finding at the child and likewise stops before exit-context checking. A checked
`#panic` or `#assert` call preserves its existing findings without a no-value
finding. With a typeid hint, a checked type instead supplies the scalar status
and records its type-info dependency for a retention owner; no-RTTI policy
remains uncovered. Otherwise the checker splits the operand using
`retained_optional_split` and checks the status,
enclosing procedure results, lexical branch target, and defer restrictions
described above. A boolean failure is also accepted when assignment to the final
result type is independently proven, including an `any` result; other unproven
conversions fail closed. A scalar produces `No_Value`; a two-value tuple or represented
optional mode produces a `Value` of the split success type, with the outer
expression's provenance. Diagnostics may accompany either result, so callers
must honor the sink. Unsupported statuses, targets and conversions fail closed.
Invalid provenance and resource errors propagate, and
uncovered results update the report. The operation borrows all inputs for the
call, retains no syntax storage, and returns artifact-scoped types; it may
allocate in the artifact through the split. It does not retain evaluation,
conversion or effect evidence and does not authorize lowering.
When the body collector is active, a checked `or_break` records its resolved
target there. This transient fact is not published or sufficient for lowering.
Calls perform no I/O, are deterministic for the same checker state, and permit
cancellation between calls.

Direct local-declaration dispatch checks one mutable name in a procedure,
nested-procedure, or block scope. An explicit, proven type without an
initializer creates a mutable variable of that type, including an empty union.
With an initializer it resolves any explicit type, evaluates the initializer
in the existing scope, and uses the assignment checker before adding the
artifact-owned variable. A blank name records the no-new-declarations finding
and its suggestion, still checks the type and any initializer, and adds no binding.
Scalar initializers may broadcast into proven fixed-array or SIMD element types;
untyped values first convert to the innermost element. Broadcasting that boxes
a value in `any` remains uncovered. The source operand and its effects remain
required, and this checking evidence does not authorize lowering.
Redeclarations, using imports in the same scope, constants, multiple names or
values and unsupported conversions report uncovered.
A direct procedure-body declaration that shadows a named result reports the
reference finding with a label at the result declaration, checks its
initializer, and leaves the result binding unchanged.
An error can leave diagnostics, types, or exact values, but no new symbol is
added until initializer checking succeeds. Procedure-level declaration
precollection and usage checks remain the caller's obligations. After inserting
a successfully initialized variable, statement checking registers its mutable
lexical operand with the retained checker. A registration failure can leave
the symbol inserted but unregistered. No syntax or source pointer is retained
in the symbol.

For simple assignment to `_`, the statement checker evaluates the right-hand
side and applies the assignment checker without evaluating `_` as a value.
It preserves a right-hand-side diagnostic without adding a duplicate. A single
call returning a tuple can supply a matching list of two or more blank or
registered mutable-local targets when its elements are typed, non-tuple, and
exactly match nonblank destination types. Matching lists of multiple scalar
expressions are checked in
expression order before their corresponding assignments. Plain identifier targets can receive scalar expressions when they resolve to
registered mutable lexical operands; checked writable-indirect operands are
also valid targets, including non-bit-field selectors reached through pointers.
Vet/style options must be absent, file tags supported,
and targets outside a defer; each destination type is its right-hand
expression's hint.
Compound arithmetic and bitwise assignment accepts registered mutable or
writable-indirect integer targets with checked, assignable operands; addition,
subtraction, multiplication and division also accept floating targets with
matching or representable untyped operands. A floating zero divisor is not an
integer-division-by-zero finding. For wide integers, addition, subtraction and
bitwise operations, and multiplication on non-WebAssembly targets, accept
checked matching runtime expressions and constants without helper dependencies.
Wide division and remainder and WebAssembly wide multiplication remain
uncovered until their runtime helpers are retained. Compound
shifts also accept an untyped integer constant or a typed unsigned shift count;
constant counts must be between zero and 1024 inclusive and are diagnosed at
the count otherwise. Untyped counts convert to target `uint` after this check.
WebAssembly 128-bit shift-helper obligations and unrepresented operand or
conversion diagnostics remain uncovered. Division, remainder, and
modulo with a constant zero report the checked zero-divisor error when the
effective policy traps and a diagnostic sink is present. Other targets,
other multiple-operand forms, optional values, deferred variable assignments,
and unsupported calls remain uncovered. Blank assignments and initialized local
declarations use the general expression checker; operand mode, type, and
assignment checking determine whether the value is covered. A non-static,
explicitly typed local with a proven type may use an uninitialized value as its
initializer. Inferred, blank, static and thread-local declarations with that
value remain uncovered. Checking does not authorize zero-initializing the
variable in lowering. An inferred local
declaration with multiple names accepts one checked tuple-valued initializer
when its arity matches, all element types are proven and neither tuple nor
empty-union types, at least one name is nonblank, and duplicate, `using`,
named-result and local-usage collisions are excluded. The initializer is
checked once before names are installed, including validation of blank elements.
The same rules accept a scalar optional-ok type assertion for two names, using
the asserted type and Boolean status from the optional split. The assertion
checker retains its type-information and runtime-helper dependencies before
the bindings are introduced. Tuple-valued optional successes and other
unrepresented optional forms remain uncovered.
An ordinary single local initializer may consume the success value of a scalar
type assertion; its assertion dependencies and possible trap remain required.
Other optional values and tuple-valued successes remain uncovered.
An equal-length list of two or more scalar initializers is checked in source
order before assigning each value and installing any name, provided each value
defaults to a proven admissible type and all the same collision exclusions hold.
Other tuple declarations, multiple-value expansions and unproven collisions
remain uncovered except for the explicit-type cases below.
An explicitly typed multi-name local also binds a proven declared type when
uninitialized, and checks matching scalar lists or tuple elements against that
type. Static and thread-local multi-name locals retain the same per-binding
storage and constant-initializer rules; unproved arities and conversions remain
uncovered. An all-blank binding reports no new declarations before checking
its values, unless attribute findings leave that diagnostic order unproved.
Blank names after the first in an all-blank declaration, and blank names in a
mixed binding, report the first applicable static, rodata, or thread-local
finding. Blank names are never installed or subject to static initializer checks.
An inferred local
declaration accepts checked value, variable, context, or constant operands of proven
non-basic types, except tuple and empty-union types. The expression checker
still requires procedure literals to have a checked body association.
An explicitly typed non-basic local accepts a proven destination and a clean,
nondiverging value, variable, context, or constant initializer checked through
the general assignment rules. Ordinary declaration collision checks still
apply; unsupported conversions and error-recovery expressions remain uncovered.
Local variable attributes check `static`, `rodata`, `thread_local`, and `tag`
with duplicate detection and checked constant thread-local models. An invalid
model's diagnostic displays its bytes only through the first NUL. A checked
static or thread-local local has static storage; a valid `rodata` local is
read-only and requires the explicit `static` attribute. The checker diagnoses
proven nonconstant static initializers, including unchanged checked ordinary
procedure calls, ternary `if` expressions, and unary, cast, binary or selected
`when` expressions with a proven nonconstant operand,
and invalid attribute uses while leaving unproved constantness
uncovered. A directly deferred attributed declaration
reports the declaration-in-defer diagnostic without evaluating its attributes;
static and thread-local declarations inside a deferred block report their own
defer diagnostics. A single blank local retains the ordinary no-new-declarations
finding when attribute checking produced no finding; other blank cases with
unproved diagnostic order remain uncovered. Overlapping storage findings at a
single local name retain the reference's first finding. Static and read-only flags are established when the local is
bound. Assignments to a read-only local or an index whose immediate base is its
unparenthesized identifier report the reference diagnostic after checking the
right operand. The reference does not apply that index check when the base
identifier itself is parenthesized. Other unsupported targets fail closed.
Checked literal signatures may have an explicit supported calling convention;
calls still require that convention's independent call-context evidence.
Literal arguments use the same checked owner/body association and the ordinary
argument assignment checker; newly diagnosed argument bodies cannot serve as
clean statement-flow evidence.

Body `when` selects a constant branch using declaration-condition evaluation.
Its selected constants enter the enclosing scope during precollection, including
before their textual location. Conditions see ordinary block constants and
constants from previously selected conditionals, but not constants first
introduced by a later conditional. Nested conditionals follow the same rule.
Active mutable declarations are checked in source order in the enclosing scope,
and inactive branches introduce no bindings. The selected branch is recorded in
the call-scoped flow collector so termination uses the checked selection rather
than reevaluating after later declarations. Unproven selection and binding
effects fail closed. Checking directives around a body `when` carry their
checking policy into conditional selection as well as the selected statements.
Preselection also fails closed when a deferred statement might introduce
bindings into the enclosing scope; a deferred block has its own scope.

With no file feature or vet/style options, body `using` on literal-only
expression lists records the reference's disabled-feature diagnostic and note
without evaluating those literals. With a supported file feature policy that
enables `using-stmt` and no vet/style options, a `using` statement may introduce the direct fields
of a proven struct or pointer-to-struct lexical variable or parameter in
statement order. Field bindings preserve the carrier's mutability, including
pointer indirection, and retention dependencies point to the represented fields
and carrier. Lexical evidence validates the source fields and carrier on lookup;
bindings are artifact-owned but usable only with the enclosing call-scoped body
evidence. With the same feature policy, procedure literals may use a single named
struct or pointer-to-struct parameter per `using` prefix. Its direct fields are
installed before body checking using the real source parameter and checked type;
their procedure-scope evidence respects capture boundaries. Parameter fields do
not change structural procedure type identity. Root-body variable declarations
and statement `using` collisions with these fields fail closed; nested scopes can
shadow them, and direct body constants retain their own lookup behavior.
For a single direct identifier assignment to an immutable represented field,
the checker reports the parameter-list or statement-`using` diagnostic after
the right side is checked and assignment compatibility is proven; mismatched
right sides and compound or multi-assignments fail closed. Conditional preselection requiring name lookup fails closed in a body with these
parameter fields. Collisions, promoted struct fields, invalid parameter types,
other operand kinds, standalone procedure-type prefixes and unrepresented file
policies fail closed. A single direct field collision per `using` parameter records the
reference parameter-collision diagnostic and note, then leaves the existing
parameter or previously promoted field visible for recovery. Multiple colliding
fields per parameter fail closed.
Local variables initialized by constant struct literals remain mutable unless
their storage policy marks them read-only; resolving them does not hide the
promoted parameter fields or bypass the file's feature policy.

For statements check the initializer, optional condition, post statement and
block or `do` body in a new loop scope and in reference diagnostic order, using the general
statement and expression dispatchers. A non-boolean condition records the
reference diagnostic when a sink is present. Named initializer declarations
remain uncovered until scope-exit usage is proven.
Range-for checks an expression yielding a fixed array and binds up to two
non-addressable identifier or blank elements in the new loop scope, after
checking the iterable and before checking the body. The element has the
array element type and the index has the target `int` type. Vet/style
options, file tags, initializers, addressed bindings, other iterable forms,
and range-specific diagnostics remain uncovered.

Value switches check an optional initializer in a new switch scope and check a
present selector through the expression dispatcher; an omitted selector has
boolean type. Supported selectors have boolean, integer, floating-point,
ordinary string or `typeid` type. A `typeid` switch also accepts proven type
cases, records their type-info retention dependencies, and detects duplicate
types after defaulting and alias resolution. Disabled RTTI, unproven case
types, and unrepresented typeid comparisons remain uncovered.
`#partial` value switches also accept a complete proven
enum selector. A non-partial enum switch is covered when every named enum
member is selected directly by a constant case, no blank values are omitted
from the retained member list, and duplicate cases are absent. Without a default
case the switch is not considered terminating, even if the enum is exhausted. Case values,
including implicit selectors, are checked and assigned to that type before
case bodies are checked in their own lexical scopes. Exact constant values are
compared after conversion. Duplicates with renderable simple spellings diagnose at
the unparenthesized repeated expression and label the first equal case;
unrenderable duplicates, incompatible case assignments and unsupported comparisons
fail closed instead of silently accepting them.
Subsequent defaults with a body diagnose over the complete case clause;
empty defaults use the `case` token. Both label the first default's token.
Vet/style options and file tags must be known. A `#partial` value switch over
a complete retained enum checks cases using that enum as their expected type.
A non-partial enum switch checks constant-case coverage, with equal-valued
enum names sharing coverage. Missing names are reported in declaration order;
a default or dynamic case does not cover an enum member. A single missing name
reports at the switch start with `SEM_SINGLE_ENUM_SWITCH`, whose reference text
renders without an excerpt; multiple names are notes on the switch span.
Union type switches with a single identifier binding check partial cases or
an exhaustive list of distinct exact variant types. Each case gets an
immutable local binding of its single variant type, or the original union
type for a default or a multi-type case. Non-partial switches report missing
basic and distinct-basic variants, completed generic record instances, and
ordinary pointer chains to them in union declaration order; default clauses do not
cover variants. Incomplete or unrenderable missing variant types remain uncovered. Repeated variant types with simple
renderable spellings report the repeated type expression and label the
current `case` token, matching the reference location. A bare generic-instance
call uses its callee for this diagnostic when that spelling is renderable.
Exhaustiveness
diagnostics precede duplicate-case and unmatched-case diagnostics, which
follow case order. An unmatched basic, distinct-basic, completed generic
instance, or pointer-to-those type reports its canonical spelling and the case
retains the original union binding. A bare instance call reports at its callee;
parenthesized or pointer case expressions retain their full source span.
Unrenderable unmatched types,
unrenderable duplicate cases and unsupported control flow remain
uncovered.
An `any` type switch accepts represented case types without an exhaustiveness
requirement, checks duplicates by type identity, and binds single-type cases to
that type and multi-type or default cases to `any`. `#partial` on `any` reports
the reference error over the switch and then continues checking its clauses.
`nil` cases are accepted for `any` and nilable represented unions; they bind
the original type and do not cover union variants. Repeated `nil` cases report
the reference finding with a label at the first `nil` expression, after any
exhaustiveness finding. `nil` for a no-nil union remains uncovered.
An ordinary single pointer to an `any` or represented union tag is implicitly
dereferenced for case matching and binding types; deeper pointers remain uncovered.
An `&` binding is a variable of each clause's type for `any` tags and pointer
union tags. For non-pointer union tags it reports the reference point error at
the binding name and retains variable-mode recovery.
Checking does not retain lowering or whole-switch effects.

Direct return dispatch requires `enclosing_procedure` and a procedure-expression
ancestor in the retained tree. A return inside a defer before that procedure
boundary records the reference error without checking its operands. Otherwise,
an empty return is accepted for a void signature or one with named results;
an unnamed result list reports its expected count. One scalar return expression
is checked against a single result through the assignment checker, or reports
that no values are expected for a void signature. An equal-length list of two
or more scalar expressions is checked against the ordered result tuple: all
expressions are checked before assignments are checked in order. For a
nonempty mismatched list of independently checked scalar or tuple values,
the count diagnostic covers the return statement; void signatures instead
diagnose at the first expression. Unproven operands and mismatched lists with
expression diagnostics remain uncovered. A single call can supply a result
tuple when its arity matches and each element is assignable to its destination.
A single basic scalar in a multiple-result signature reports
the expected count, actual count and exact basic type at the return statement.
A proven package- or file-defined nominal scalar likewise uses its defining
name; completed, renderable generic instances use their checked argument
spellings. Local or unproved nominal names remain uncovered.
Arrays, slices, dynamic arrays, ordinary and multi-pointers and maps with
represented basic leaves use the structural type spelling; nested nominal
leaves remain uncovered rather than guessing their spelling.
Proven range bit sets use inclusive bounds and render a represented basic
backing when explicit.
When a single returned call supplies a represented tuple with an incorrect
arity, including for a single-result procedure, the count is the tuple's
element count and the diagnostic covers the return statement.
Lists expand represented tuple-valued expressions in order alongside scalar
expressions before checking total arity and assigning each result.
Unrenderable scalar types, other call results, optional values and other
nonempty arity mismatches report uncovered. Block traversal checks returns in nested blocks
and reports statements after a direct return as described above; procedure
completion is checked by the body entry.

Defer dispatch checks its statement through the same general dispatcher. A
direct local declaration records the reference error without checking its
initializer. Deferred blocks follow the block restrictions above; named-result
assignments remain uncovered.

Malformed tree roles return `Invalid_Value`. Scope and expression allocations
use the artifact, checker and supplied scratch allocators; an error can leave
valid scope, type, value or diagnostic prefixes. The checker and all syntax,
source, report, reader and sink inputs are borrowed as described above; no
external storage is retained. Calls perform no I/O, are deterministic for the
same inputs and checker state, and allow cancellation between calls.

## Retained generic instance identity

For an authenticated `Procedure_Group` operand, retained call dispatch trials
registered procedure members against the arguments with a scratch uncovered
report and no diagnostic sink. Simple trials use nested append checkpoints,
resolve only already-resolved type names and do not mutate pre-existing entries.
Other represented template trials use an isolated artifact and checker fork.
Argument trials evaluate literals or cached identifier operands; no trial-owned
handle escapes.
Only fixed, non-variadic signatures and cached identifier or literal arguments
of boolean, integer, float, string or proven pointer type, and identity matches
of proven non-basic types, are decided. Pointer
identity, cross-pointer and pointer-to-raw matches use distances zero, four
and five respectively. A bounded generic signature can be excluded when the
provided arguments are all proven single-valued and exceed its parameter
count; variadic or unproven arity and argument expansion stay uncovered.
An unequal slice type or a non-nil, initialized basic type cannot match a slice
parameter; other non-identical composite relations remain uncovered.
Typed scalar exact matches use
reference distance zero; representable untyped constants of the same family
use distance one for their default type and two for another type; representable
cross-family numeric constants use distance three. A unique winner is rechecked through ordinary
call checking and recorded as a retention dependency. A proven typed integer
conversion permitted by `#any_int` uses distance ten, below an exact match.
Procedure-group publication and trials accept the checked `#any_int` policy;
source procedure declarations retain it for independently proven integer and
enum parameter types. Unproven or polymorphic parameter types remain uncovered.
A non-variadic `#c_vararg` template cannot publish group membership.
A proven overflow in untyped constant conversion eliminates only that candidate.
A mismatch among these
typed scalar types eliminates a candidate. When at least two proven members
all reject a supported positional or named scalar argument list, dispatch emits the reference
no-match finding with unhinted argument types and qualified, aligned candidates,
provided the declaration files, exact reference paths and candidate signature
spelling are authenticated. Unrenderable candidate metadata and other no-match
results remain uncovered. A group with at most three members reports the
unhinted argument types and the equally best-ranked unqualified candidate lines
after checking argument references once on the real checker. Larger tied groups,
unsupported arguments and features remain uncovered. Trials borrow immutable source
and lexical state, perform no external I/O, and discard all trial-owned IDs.
The producer of the group operand must have authenticated its complete member
set and all declaration obligations; dispatch does not establish that proof.
Published group membership and member signatures must remain unchanged.
Scalar overload trials score representable untyped constants before final
argument conversion, including the reference's cross-family boolean-to-integer
score. Only the selected candidate publishes conversion diagnostics.
Polymorphic group templates accept one identifier result under pointer,
multipointer, slice and parenthesized type prefixes. They deduce the leaf from
the bound type parameter when applicable, and preserve the type prefixes,
source type names and parentheses in unmatched-template signatures.
The declaration resolver can publish groups of registered procedure entities
or successfully resolved procedure declarations when all memberships, fixed
signatures, independent type obligations, checked defaults, and pairwise parameter
distinctions are proven. Selection and diagnostic rendering use the same
resolved-member evidence; failed or attribute-diagnosed declarations do not
provide it. Declaration validation accepts proven optional-result signatures and completed
named type cycles through indirect edges; this does not authorize optional-result
or recursive-type group calls. Unsupported or duplicate members and incomplete signature
obligations remain uncovered; failed construction does not publish a partial group.
Independent type-obligation and generic-cycle checks traverse proven bit-set
elements and backing types and proven matrix elements, and require their
target-specific extents before accepting them. These checks do not suppress a
cycle through a component type.
Group declarations may also contain proven polymorphic templates with
specialized type parameters, including grouped parameter names. Pairwise
overload validation compares represented specialization and composite
structure recursively, ignoring polymorphic names and following proven type
aliases. Equal or unrepresented signatures remain uncovered rather than
publishing an unverified group; the declaration proof alone does not
authorize calls or candidate rendering.
This proof also compares represented array, fixed-capacity, dynamic and
polymorphic SOA shapes, using the reference's declaration-time count identity.
Validated parameter prefixes and defaults do not change overload parameter
identity. Unproven SOA field layouts still fail closed.
Represented map patterns compare key and value identity independently.
Type and value parameter declarations participate in the same pattern proof;
specialized `typeid` parameters compare their checked specialization.
Variadic template parameters compare as slices; indistinguishable signatures
and mixed variadic-template/concrete comparisons remain uncovered.
Publishing a group with represented non-scalar parameter types does not
authorize overload trials or calls outside their proven domains.

Ordinary expression-call checking can prepare a registered, file-scope
polymorphic procedure from positional and named arguments, recheck the concrete
signature through ordinary call checking, evaluate its `where` conditions and
check each proven instance body once. Represented inlining wrappers on the
template are transparent to preparation and retain their checked policy.
Argument type trials use private
scoped checkpoints for literals and cached identifiers, with artifact and
checker forks for other supported expressions, and cannot read external files;
no trial-owned handles escape. General expression trials require no borrowed
lexical body or control-flow state; otherwise only the cached-operand trial is used.
The instance key is
the template symbol and the ordered, exact type and count bindings. Count
keys use the selected target's default integer while body bindings remain
untyped. Repeated keys reuse a completed instance only if the substituted
signatures agree. Incomplete recursive instances and duplicate body findings
at a shared span remain uncovered; the latter discard the newly attempted
instance's findings and restore the sink's previous counters. A caller must still authenticate the
complete package scope, overall diagnostic ordering, and all independent
declaration obligations before treating a whole-program result as covered.
When inference can establish a concrete signature despite positional arguments
after named arguments, ordinary call checking reports the ordering error; other
unsupported argument combinations, parameter forms, and polymorphic group
shapes remain uncovered. A compile-time value parameter with a proven integer
or Boolean type can bind a corresponding constant argument after ordinary type
deduction. Its
typed exact value is copied from the isolated trial and participates in the
instance key. A proven nonnegative bound value can match the count in a later
array pattern such as `[N]$T`; a different concrete count is an inference miss.
A polymorphic `typeid` parameter can bind a proven type operand whose handle
already belongs to the caller's artifact. Its trial uses an isolated artifact
and checker without diagnostics, external reads, lexical-body mutation or
control-flow mutation; handles created only in the trial remain uncovered.
The ordinary positional call rechecks the argument and records its type-info
dependency when RTTI is enabled and a retention owner is supplied. The binding
is a type in the specialized signature, `where` clause and body; non-type
arguments, unproved identities and other call forms remain uncovered.
For a checked identifier, optionally parenthesized, used as an integer or Boolean value
parameter, a nonconstant argument diagnoses the reference message at the full
argument before checking type compatibility; its displayed spelling omits
whitespace inside parentheses. The same finding applies to a nonconstant
identifier whose type is identical to a floating, string, complex, quaternion,
or raw-pointer value parameter. Other nonconstant arguments for those types
remain uncovered because their additional assignment findings require ordering
proof. Without a diagnostic sink this diagnostic remains uncovered. A
single-parameter call reports the same finding for a proven complete type
identifier supplied as an integer, Boolean, floating, or string value, including
parenthesized spellings. A
single-parameter positional or named call with an untyped Boolean constant
passed to an integer parameter, or an untyped integer or floating-point constant
passed to a Boolean parameter, reports the ordinary reference conversion error at
the argument. Untyped strings passed to integer or Boolean parameters report
the same class of conversion error with their exact string value. Untyped
strings and booleans passed to floating-point parameters, and untyped booleans,
integers or floating-point values passed to string parameters, report the same
conversion error with their exact value. Numeric zero converted to Boolean
includes the reference's `false` suggestion; numeric zero converted to a string
type instead suggests an empty string.
Other nonconstant or mismatched values remain uncovered. `where` evaluation binds
integer and Boolean value arguments as constants and renders their type and exact value in
false-condition definitions. Repeated failures at the same procedure condition
append each condition, definition list, and caller location to the existing
finding in call order, while consuming an error budget slot for each failure.
If the limit is reached, the existing finding is unchanged and the sink records
the stopped budget. If the
diagnostic sink lacks space for the combined notes, the existing finding is
unchanged and the call returns `.Exhausted`. A proven nonconstant value or
nonboolean constant in a procedure `where` clause produces separate budgeted
findings at the condition and the full caller expression, in that order.
Unproven operands remain uncovered; without a diagnostic sink the finding is
uncovered. Positional or named calls may omit a
single-name default parameter whose type introduces no new polymorphic name;
signature preparation checks that default after earlier arguments establish
the necessary bindings. Other omitted generic defaults remain uncovered.
An independently resolved integer parameter marked `#any_int` can accompany
a generic parameter; the ordinary call checker applies its conversion rule.
A type name bound by the same polymorphic signature is not independently
resolved. Instance body checking still fails closed when declaration-scope
lookup cannot be authenticated.
After earlier arguments deduce its element type, a final variadic parameter
whose syntax introduces no new polymorphic name accepts zero or more positional
arguments; ordinary variadic call checking validates each actual argument.
For a positional two-parameter generic call, when the first parameter supplies
a value-bound array length and the second is a mismatched `[N]$T` array, the
checker reports the reference's polymorphic-deduction error at the argument.
Other mismatch shapes remain uncovered.
Procedure groups can trial represented specialized polymorphic patterns,
including repeated slice bindings, against proven argument types. A proven
deduction mismatch eliminates only that candidate; an unrepresented deduction
remains uncovered. Fixed candidates with omitted parameters, value-polymorphic
parameters, and unproven arity or argument expansion remain uncovered. For
represented positional, nonvariadic groups without defaults, candidate arity
and common parameter types are established before checking arguments. A
possible multiple-result call prevents arity filtering; a checked tuple
argument remains uncovered. A common concrete type supplies the argument hint;
different parameter types supply no hint. Unresolved contextual arguments
without a common concrete hint remain uncovered. Each argument is checked once
in the caller, in source order, and its operand is borrowed by candidate
deduction, scoring, diagnostics, and winner checking. Operand handles belong to
the caller's checker or artifact; candidate forks copy those records and never
publish trial-owned handles. Where common hints cannot be established, the
existing isolated identifier and literal trials retain their prior coverage;
other arguments fail closed. Candidate deduction and scoring use an isolated
fork or a rolled-back checking transaction; an
unconstrained template receives the reference's score adjustment of -2 and a
top-level specialized template receives -1. Only the winner is prepared in the
caller and checked through ordinary call and instance-body handling, reusing
the checked arguments when available. When all
members provably fail, the no-match listing renders each original template
signature in declaration order when that spelling is represented. Equal best
ranks list instantiated signatures and calling conventions in the reference's
candidate order; trial-owned type handles do not escape. Concrete basic
constraints compare proven underlying types; unrepresented non-basic
constraints stay uncovered. These operations borrow argument operands only for
the group call, use its scratch allocator, do no I/O beyond the original
argument checks through the injected reader, and return allocation or checking
failures without treating them as source rejection. Their results are
deterministic for identical inputs and injected capabilities. Cancellation is
between checks.
A final, non-C variadic
parameter also accepts one positional spread or named argument containing a
proven, non-distinct slice whose type already belongs to the caller's artifact.
Deduction matches its element type and ordinary variadic call checking verifies
the resulting slice; other polymorphic variadic call forms remain uncovered.
Type-valued equality and inequality fold to untyped boolean constants when
both types have proven identity; unsupported or unproven operands remain
uncovered.

`retained_deduce_polymorphic_argument(artifact: Artifact, pattern, argument:
Type_ID, variables: []Type_ID, inferred: []Type_ID, scratch: mem.Allocator) ->
(bool, Error)` deduces one argument against an artifact-owned polymorphic type
variable, including within nested pointer, multipointer, slice, dynamic-array, map, and
concrete-count fixed-array patterns. Fixed-array count mismatches are recognized;
symbolic count bindings are not represented. Proven concrete basic leaves match
only identical types, with any earlier trial bindings rolled back on mismatch.
Variables are unique `Poly` handles and `inferred` has one slot per variable,
initially zero or a proven type; the two slices must not overlap. Untyped values
use their default type; a binding from an earlier argument remains fixed, and
repeated new occurrences within one argument must infer identical types.
Recognized incompatible composite shapes return false without modifying the
slots. The caller must separately prove operand and
type obligations, check conversion against the substituted signature, and
handle unsupported deduction and diagnostics. Nil, uninitialized and
unrepresented types return `Uncovered_Construct` without changing the slots.
The operation may append a default type to the writable artifact. Speculative
trials must therefore use an isolated artifact fork and discard its IDs;
rerun the winner on the owning artifact. Inputs and scratch are borrowed,
returned IDs belong to the supplied artifact, and no I/O or cancellation
occurs within a call.

`retained_check_generic_header(input: Retained_Check_Input, owner: Symbol_ID,
report: ^Uncovered_Report) -> (bool, Error)` optionally reports one proven
polymorphic parameter redeclaration or an `#any_int` parameter whose type is a
polymorphic type parameter on the registered procedure in its declaring file.
For a single `$` result name, including parentheses, pointer, multipointer,
and slice prefixes, with a proven empty infinite-loop body and otherwise
proven header, it also reports the reference's undeclared-polymorphic-return
diagnostic at the result name. If that name appeared among the parameters,
the finding includes its previous source location; absent or invalid source
provenance fails without a finding.
A true result means the finding was recorded in the supplied
diagnostic sink. False does not establish that the header is valid; unsupported
types, unnamed or shared parameter forms, results, defaults, attributes, and multiple findings remain for the
ordinary checker. The supplied declaration contexts must remain live and
authenticated. The operation borrows inputs, uses caller scratch, may allocate
types while proving independent parameter types, and performs no I/O. It
preserves the previous declaration location and emits no partial finding on
failure. A recorded finding does not prove that the declaration or program
has no other findings. It does not validate the body or authorize an instance.

The package-private `retained_generic_instance_reserve(checker, owner,
arguments, scratch)` associates an ordered generic-record argument list with a
nominal artifact-owned `Type_ID`. The caller must establish the actual defining
record declaration, bind every argument in parameter order, validate its type
and constraint, and convert every constant to its parameter type before the
call. The owner is its collected constant or type-name symbol in this artifact.
Each argument is either a type operand with a nonzero artifact type and no
exact value, or a constant operand with a nonzero converted artifact type and
checker-owned exact value. Inputs must be fully determined non-polymorphic
values. A matching owner and semantically equal types and exact values reuse
the instance even if the argument handles differ. Other owners, types or values
remain distinct. Non-reflexive or unsupported exact kinds return
`Uncovered_Construct`; malformed arguments, handles, and allocation failures
return their own errors. This operation does not check the declaration,
constraints, source diagnostics, body, or runtime representation.

A newly reserved instance starts `Resolving`; a repeated lookup reports
`created=false` and preserves its existing state. `retained_generic_instance_state`
reads that state. Recursive resolution may use the reserved handle to form
indirections but may not inspect or publish its unfinished base.
`retained_generic_instance_suspend` changes `Resolving` to `Incomplete` after
an unsuccessful attempt, and `retained_generic_instance_resume` restarts an
incomplete instance. `retained_generic_instance_complete` accepts a validated
direct struct or union base and completes a resolving instance exactly once.
The caller must validate recursion, fields, attributes and where clauses and
must not use a partial instance as evidence of a complete declaration. Invalid
transitions fail without changing state. Publication rejects incomplete instances.

The artifact owns all instance keys, copies exact-value text, and retains no
checker, source, argument slice or scratch storage. A fork copies its table,
including incomplete states, and owns independent storage; pre-fork handles map
to the same numeric handles in each artifact. Instances remain artifact-scoped.
Operations borrow inputs only for each call and require exclusive access to a
writable artifact where mutation occurs. Temporary comparisons use scratch;
the artifact allocator owns recorded keys and types. Allocation failure leaves
the previously recorded prefix valid. No I/O occurs, cancellation is between
calls, and results are deterministic for the same ordered inputs and artifact
state.

The package-private `retained_generic_procedure_reserve(checker, owner,
arguments, scratch)` uses the same copied argument-key rules for a collected
procedure owner but returns an artifact-scoped
`Retained_Generic_Procedure_Instance_ID`, not a nominal type. The key must
include every resolved type and converted constant that can affect the
specialization. Type comparison also includes procedure parameter and result
tuple names recursively; when this cannot be proven it returns
`Uncovered_Construct` instead of reusing an instance. Before reserving any
procedure key, each argument type must pass the retained complete-type proof.
Blank tuple names are equivalent to unnamed elements. The caller must
additionally establish that the substituted signature and the reference's
tuple-name and procedure-property identity agree before reusing a checked body
or generated procedure. `retained_generic_unique_type_equal(artifact, left,
right)` supplies that name-aware proof for supported retained types, returning
`Uncovered_Construct` when it cannot. Procedure
value conversion and emitted addresses are not determined by this key.
`retained_generic_procedure_state` returns the state and, only after completion,
the retained procedure signature. `retained_generic_procedure_suspend` and
`retained_generic_procedure_resume` implement the same retry transitions as
record instances. `retained_generic_procedure_complete` stores a retained
procedure signature once; its caller must already have checked the instance's
constraints, body, and diagnostics. Reserving or storing a signature is not
itself evidence that those obligations were checked. Procedure keys and their
states are copied by artifact forks and outlive checker storage; operations use
the allocation, borrowing, error, exclusivity, and cancellation rules above.
Publication continues to reject retained-only signatures through the existing
type-validation gate.

The package-private `retained_generic_record_call(input, report, callee,
callee_id, args_id)` consumes a semantically resolved `Generic_Record` callee.
The operand is produced by declaration resolution only after checking a
collected top-level struct or union template header with one or more consistently
named ordinary or `$` parameters; it does not establish that the full
declaration has been checked. Supported parameters are `typeid`, integer-typed,
boolean-typed, floating-point, or `string` constants;
the argument must check as a constant assignable to its declared type and is
converted before instance identity is chosen. Other constant parameter domains
remain uncovered. A floating argument whose implicit conversion changes its
exact value remains uncovered rather than conflating distinct instances.
When a proven complete type is supplied for a value parameter and the other
arguments are proven, the checker records both the type-assignment and
nonconstant-value errors at that argument, in that order. Each consumes an error
budget slot, including when both occupy the same reference position. A stopped
budget returns `Diagnostic_Limit`; without a sink this mismatch is uncovered.
Types whose diagnostic spelling or independent type obligations cannot be
proven remain uncovered.
For a type parameter, a non-type value whose operand and source spelling can
be proven by the isolated literal or cached-identifier trial produces the
reference expected-type finding at the full argument. Trial-owned artifacts
are rolled back, and the actual operand is checked again on the owning checker.
Other operands remain uncovered unless the ordinary type resolver proves them.
If positional arity differs, `SEM062` reports the reference
count diagnostic only when every supplied argument checks without a finding;
other argument errors and unsupported named forms remain uncovered. For matching
arity, all supplied expressions are checked before parameter compatibility.
Values passed for type parameters produce `SEM_RECORD_ARGUMENT` at each
argument when its reference spelling is supported; checking continues through
the other parameters and the call returns an invalid operand. An assignable
runtime scalar passed to a constant parameter produces the reference
constant-required finding at that argument. Other unproven
argument mismatches remain uncovered. The call checks each concrete instance. Callee
parentheses and wrapped type arguments are handled by the ordinary expression
and type resolvers, and the declaration type-shape resolver handles transparent
definition wrappers. Recognized declarations must have no parameter
specializations or defaults. An unvalued, unrepeated `builtin` attribute is
accepted on a generic record in the explicitly selected runtime package when
all its attributes are represented by that same check; other attributes remain
uncovered. Represented struct tags are checked in
the declaration scope with parameter names shadowing outer bindings, and again
in the bound instance scope before the `where` clause and fields. An alignment
depending on an unbound parameter remains uncovered rather than reading a
shadowed outer binding. The instance uses the checked tags and alignment with
the injected target layout. Other unrepresented tags remain uncovered.
An optional `where` expression list is checked in source order after instance
parameters are bound and before fields are checked. A checked constant boolean false produces the reference
`SEM060` finding when its expression and bound definitions can be rendered;
the finding carries the declaration-site caller location and no instance is
completed. Distinct rejected instances at the same condition merge in emission
order, each consuming the error budget; repeated keys reuse the rejected
instance without another finding. The caller must preserve the same logical
diagnostic collection throughout resolution on one checker. Nonconstant,
or nonboolean values with proven operands produce separate budgeted findings at
the condition and record keyword. Other conditions remain uncovered. Field
types are checked in an instance-local
scope that binds the parameters to their supplied types. The declaration's own
file and scope supply its header and fields; the call's scope supplies the
positional type arguments. A type argument is covered only when its retained
type and all referenced types are proven complete and its represented type
obligations can be validated, including bounds of nested arrays. This includes
represented slices, SIMD vectors with valid element types and lane counts,
and procedure types. Integer parameters require typed,
converted constants. Unproven type arguments and argument mismatches remain uncovered. The operation
checks and constructs the fields for each new
instance, returns the artifact-owned nominal type on success, and reuses an
equal completed key only when its referenced retained types are proven complete.
During reentrant field resolution an in-progress key supplies its reserved
nominal handle for enclosing type construction; it does not prove a completed
call or valid layout. Indirect recursive layouts can complete. A proven direct
value-layout self-cycle emits `SEM061` at the record keyword when its instance
name and all other type obligations can be established; other cycles remain
uncovered. Additional cycle findings in the same sink remain uncovered pending
reference ordering and combined-path proof. A dependent completed during an
unsuccessful outer attempt cannot be reused until its referenced types are proven.
It borrows the syntax trees and snapshots for the call, stores no source
references in the artifact, and otherwise follows the allocation and failure
rules of the instance identity seam. It does not prove a procedure body,
check uninstantiated record fields, or enable legacy artifact publication.
The artifact owns synthetic parameter symbols; the checker owns their operand
bindings and any referenced exact values until checker destruction. They are
not source declaration dependencies. Real
field-type references retain their source dependencies under the generic
declaration owner. An instance whose field layout cannot be established remains
incomplete and uncovered.

The package-private `retained_generic_group(input, report)` checks procedure
group membership for an authenticated constant declaration initializer, not an
ordinary expression. It records `SEM063` findings in source order for proven
invalid entries and publishes proven valid procedure siblings in source order;
an unresolved member, unsupported entry, independently diagnosed expression,
or unproven overload set leaves the group uncovered. Name entries
use the ordinary checked operand and lookup contracts without a diagnostic sink,
so speculative member checks cannot publish partial findings. Declaration
attributes must be proven valid before membership errors can be published;
otherwise their independent findings leave the declaration uncovered.
Reference-compatible group syntax rejects parenthesized entries themselves,
without evaluating their contents, even though parentheses around the whole
group are transparent. A proven procedure-group member is rejected rather than
flattened: an identifier reports an invalid entity name and a resolved selector
reports a non-procedure entity. Resolved selectors can supply procedure members
under the same signature and publication checks as identifiers.
For proven generic headers, record-type argument bindings are carried into
parameter-pattern comparison even when record-instance identity remains
unproven. A proven difference in any parameter establishes distinct
signatures independently of an unproven parameter. If no parameter differs
and any comparison remains unproven, the group stays uncovered.
Invalid binary, call, index, and slice entries are
classified without evaluating their operands. A proven constant Boolean `where` condition is evaluated
before its member: false omits the entry, and true checks the underlying member.
An all-omitted group and unproven conditions remain uncovered. A recovered
group excludes the invalid entries and is available to later call checking.
This operation does not select a candidate or prove a procedure body. It borrows inputs for the call,
allocates temporary findings from `input.scratch`, and requires a diagnostic
sink for covered errors.
If the sink cannot hold all findings, the operation returns `.Exhausted`
without appending any of them.
If the diagnostic budget stops recording, any newly published group is rolled
back; diagnostics already recorded retain their normal budget semantics.
Declaration registration, entity resolution, and generic lookups use a
checker-owned, lazily extended symbol index.
The index borrows no source storage, is discarded with the checker, and is
independently rebuilt in forked trials. Rolling back a scoped trial invalidates
entries for rolled-back declarations before symbol IDs can be reused. Index
allocation failures propagate without changing the registered declarations.
