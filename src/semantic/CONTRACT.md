# semantic contract

`Type_ID`, `Symbol_ID`, and `Expression` identify checked semantic values.

Zero IDs are invalid. IDs are scoped to the semantic artifact and must not be compared across sessions. Type identity is semantic, not a pointer/address or host layout. The artifact owns symbol/type storage. Its published values are immutable. Static errors emit diagnostics and prevent lowering of erroneous expressions. Constant evaluation must reproduce reference behavior and target widths.

Reachability and dead-code elimination are default, first-class compiler capabilities. Semantic artifacts must expose stable symbol dependencies, root reasons, conditional dependencies, and address escapes while preserving the reference's checking and compile-time evaluation rules.

One checked package owns one `Artifact`: an opaque handle over
allocator-owned scope, symbol, type, constant, and checked-expression
tables with artifact-scoped IDs where zero is invalid. Names copy into an
artifact text pool and are referenced by offset; no parser scratch or
mutable syntax storage is retained. References must already exist when
recorded, so cycles are impossible by construction. Allocation failure
fails one append closed and leaves the recorded prefix valid. Publishing
seals the artifact after re-checking ID ranges, kind validity, reference
ordering, and pool bounds; only published artifacts enter lowering.

Checking obligations record what must be checked, in append order, with
the context that decides when: ordinary, generic, instantiation, selected,
inactive, and foreign. Table order is the diagnostic order and never
depends on roots or reference flags; unreferenced obligations still require
their checks. Provenance travels inline with each obligation, naming source
text, instantiation sites, selection branches, import edges, or
configuration. Sealed artifacts reject further obligations.

Name lookup walks the scope chain inside out with order-independent
tables: direct members, then `using` edges in order, then the parent
scope. Blank names never resolve or collide. Members arriving through an
edge that names an import symbol are foreign and skip private members.
Using targets must be declared earlier, so cycles are impossible by
construction. Past a nested procedure body scope, variables bound
outside stay undeclared while constants, procedures, and package
names keep resolving. `validate_names` reports SEM001 direct redeclarations,
SEM002 direct-against-using collisions, and SEM003 using-against-using
collisions with previous locations as bare labels; import aliases stay with
assembly. Lookup resolves only valid programs and never silences a
collision. `check_use` resolves one value use or reports SEM025:
blank `_` is never a value and anything unresolvable is an undeclared
name, so callers never fabricate operands for unknown names.

Types build structural identity over fresh IDs with no interning.
`type_identity` resolves transparent aliases to canonical IDs while
`types_equal` compares canonical structure, so identical composites match
and distinct bindings never do. Operands must already exist, so type-ID
cycles are impossible by construction. Pointer-sized integers resolve
against an explicit target description, never the host. Aggregates build
over member scopes whose field symbols reuse lookup and duplicate
checking; procedure types carry parameter and result scopes with opaque
conventions. Separately declared aggregates and signatures compare
nominally while aliases stay transparent. Polymorphic type variables
mint fresh Poly kinds pooling their declared `$` name, so identity is
the Type_ID and identically named variables never compare equal;
unsubstituted variables fail closed everywhere except inference,
substitution, and their own spellings. Read-only `symbol_type` and
`symbol_kind` answer a symbol's recorded type and kind, so consumers of
declaration checkers can implement declared-type lookups on Handles.
Invalid symbols fail with Invalid_Symbol and contribute no findings.
`artifact_assign_symbol_type` fills a recorded-but-uninferred type once
its value checks, so drivers can record names before values and keep
forward references working; both IDs must already exist.
`artifact_assign_symbol_kind` promotes a recorded symbol to a valid
kind, so a driver can name a type once its constant value resolves
as one.

Constants evaluate exactly over canonical text: arbitrary-precision
integers and normalized rationals with truncated division, floored
modulo, arithmetic shifts, and exact cross-kind comparisons. `big` values
live in explicit scratch allocators for one call and never escape;
every scratch-taking entry point pins `context.allocator` to scratch
first, because `big` frees through the ambient allocator and any other
allocator would corrupt or leak across mismatched alloc/free pairs;
truncation, overflow, and rounding policy comes from reference probes,
never the host. Conversions constrain integers to target widths with
overflow errors, report rationals as truncation, and round floats to
nearest even with subnormals. Creation composes literal digit values
without re-lexing.

Enums build over a member scope with an integer base and record each
value as an `Enum_Value` row pairing the `Constant`-kind member symbol
with its integer constant; implicit values continue from the last
recorded one and conversion failures report `SEM004`. Unions record
each variant as a blank member symbol with duplicate detection
reporting `SEM005` and non-pointer variants under `#shared_nil`
reporting `SEM006`. Bit sets record their width in bits with range
bounds in `Bit_Set_Range` rows; bad elements and backing fail
construction. Layout policy attaches once per aggregate with `SEM007`
for tag conflicts, and array counts check with `SEM008`, keeping the
reference's negative-versus-shape split. Extents compute on demand from
explicit primitive extents and the target description, never the host;
slices, maps, and procedures have lowering-owned representations and
fail layout here. Construction errors carry no span; drivers attach
expression sites when rendering diagnostics. Struct composite
literals answer ordered fields for entry checking: unknown and
repeated names, keyed/positional mixture, positional arity, and
per-value conversion with the shared rules report `SEM027`.

Operators check over classified operand sides borrowed for the call:
`check_binary` and `check_unary` take artifact-owned constants and types
plus caller-owned diagnostic buffers, retain nothing, and return folded
constants only when both sides are constant. Typed operands never
convert implicitly; untyped operands convert on use, never into enums.
Finite typed-float results that overflow the width round to a signed
infinity, while untyped overflow fails at the typed conversion. Boolean
sides unify by typedness: pairs fold equality and reject ordering,
typed-against-untyped converts the untyped side toward the other domain,
and typed clashes mismatch. String constants hold raw bytes; `+` over
two strings concatenates, every comparison folds byte-wise, and all
other string spellings unify like booleans with double-quoted value
rendering. String constant pool text is the unquoted value; drivers
render folded string spellings with their quotes. Rational pool texts
are integer pairs with a denominator above one; drivers normalize
decimal literals to lowest-terms pairs (`1.5` arrives as `3/2`, whole
values with a denominator above one such as `20/10`), and the checker
divides exactly, accepting whole values wherever integers convert.
Binary violations report `SEM009` and unary violations `SEM010`;
diagnostic wording that quotes reference source or type spellings is
a documented delta in `operator-checking.md`. Multi-result calls as
unary operands report through the call-operand shape spelling the
call text.

Selection resolves struct fields through one pointer dereference and
`using` promotion in edge order, returning the field symbol's type,
and swizzles arrays by `x`/`y`/`z`/`w` and `r`/`g`/`b`/`a` letters
bounded by length, answering the element type or a fresh array;
unions, deeper pointers, and other bases report the missing field
under `SEM011`. Selection through a named type answers enum members
with the member's enum type and its recorded integer constant, and
reports `Type 'T' has no field 'f'` for any other type or an unknown
member, never answering struct or union members. External selection
hides private fields. Void calls as selection bases report the
0-value shape, and multi-result calls the missing-field shape with
the driver-joined result types. Indexing covers
arrays with constant negativity and length checks, slices and strings
without static bounds, pointers onto arrays, and maps with
convert-or-equal keys, returning the element or value type; `u8` for
string bytes. Index violations report `SEM012`: bounds carry the
`got` fold, string folds render quoted, and structural types render
from driver spellings. Slice expressions take optional bounds with
driver-rendered bound spellings, index conversion, and inclusive
limits; they report each failing bound, check constant order, and
fold constant strings in range. Selection and indexing borrow
operands for the call and retain nothing.

Casts convert values into a resolved target type with constant
representability enforced: integers check range, floats round once
with overflow rejected, booleans pass only bools and runtime integers,
strings pass strings and u8 slices, enums convert through their base,
and pointers convert through unsigned pointer-sized integers.
Representable constants fold; transmutes reinterpret bits between
equal-sized types from explicit extents and never fold. Cast
violations report `SEM013` and transmute violations `SEM014`.

Calls match positional and named arguments against parameter symbols
in order: extra positionals fail once with exact counts and suppress
bound-argument conversion, unknown and
duplicate names fail each against the whole named argument while
value failures span the value, only the first missing parameter without
a recorded default fails, and defaults fill the rest. Typed
arguments must equal the parameter type; untyped constants convert
with representability enforced and score exact defaults first, then
same-domain, then cross-domain conversion, while untyped bools toward
integer goals (aliases resolved, distinct bindings unwrapped) report
the legacy shape and rank closer than hard failures. Drivers read
result counts to decide value positions and fill ordered result
types for expansion; void calls and calls with three or more results
used where one value is required report through the result-use
shapes, while pairs expand through driver-owned arity wordings.
Void calls as unary operands or as compound-assignment values and
indices report through their own shapes. Procedure groups
take driver-supplied members in declaration order with rendered
signatures, qualified names, declaration sites, and parameter
spellings; the driver flattens nested groups. A single member checks
directly; multiple members trial silently with rollback, eliminate
binding-blocked candidates, and rank survivors by hard failures, then
close failures, then score. Zero survivors and hard-tied survivors
fail with the no-match diagnostic, clean-tied survivors with the
ambiguous diagnostic, and a unique survivor rechecks with errors
surfacing unless fully clean, in which case it answers the first
result type, or the zero operand for void. Group diagnostics span the
callee name and carry continuation lines (argument types, candidate
overloads) in diagnostic notes for verbatim structured rendering.
Call violations report `SEM015`. Call checking borrows operands and
caller diagnostic buffers for the call and retains nothing except
scratch-owned note storage living as long as the diagnostics.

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
with `[<count>]<element>` argument spellings. Variables no argument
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

Declarations match names against expanded values with optional
declared types, per-value default inference, zero initialization, and
constant requirements. Values carry the driver-rendered source and
folded spellings, the bare-identifier name when the value is one,
a poisoned flag suppressing follow-ons for already-reported values,
and a nil flag marking the `nil` literal, which carries no operand;
poisoned values skip classification and conversion outright. Values
sharing one source span expand from one multi-result expression, so
a conversion failure or an already-reported value suppresses only
the later siblings of that same expansion; empty spans never group.
Call arguments carry the same poisoned flag with the same sibling
rule while still counting for arity. Untyped
`nil` reports `SEM025` at the name point, constant `nil` reports the
not-constant shape, and typed `nil` converts toward its goal, fitting
pointers, procedures, maps, slices, unions, and enums (where `nil`
is the zero value) while other goals take the legacy shape. Conversion failures tailor the tail by position
(variable, constant, assignment): typed mismatches take the `Cannot
assign` shape with the position tail, quoting generic integer
sources with their declared `int`/`uint` spelling rather than the
target-resolved width, untyped failures take the `got`
shape, integer overflow takes the numeric shape with the violated
bound, and enum goals plus untyped bools toward integer goals take the
legacy shape quoting the source spelling. Union goals score each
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
fallback. Typed constants bound to procedure values report only
the name-site shape with no not-constant follow-up.
Assignments match mutable targets against values with
plain conversion or compound operators; compound operators need
exactly one target and one value, and conversion runs before
validity, which uses compound spellings, while shifts and string
concatenation reuse the operator slice's rules. Declaration and
assignment violations report `SEM016`. Declaration checking borrows
operands and caller diagnostic buffers for the call, answers one
type per name, and retains nothing.

Signatures check parameter and result bindings with defaults: bare
identifiers may name anything but another parameter, compound
defaults must be constant, and every default converts toward its
binding type with the shared conversion rules, inferring the type
when the binding leaves it out. Calling conventions are
syntax-owned. Signature violations report `SEM017`. Signature
checking borrows operands and caller diagnostic buffers for the call,
answers one type per binding with parameters first, and retains
nothing.

Returns compare counts against the procedure's result types, with
bare returns filling named results only, then convert matched values
pairwise with the shared rules. `nil` values convert through the
shared nilable rules with the single-value arity tail naming
`untyped nil`, and union results take the union tails with the
driver-rendered result spelling. Already-reported values skip
conversion while still counting, and values sharing one source span
follow the expansion sibling rule. Count-only bare returns report
against the result count without types. Return violations report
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
bind what fits while final-type failures bind nothing. Loop
violations report `SEM020`. Switches convert untyped cases toward valued operands and
boolean for tagless switches while typed cases must match, with
constant duplicates labeled; branches check placement from nesting
flags, and second defaults report against the first. Type
switches check union tags with per-item types: non-union tags
report at the tag, non-type items and unknown variants report at
the item, repeated types and `nil` report against the first, and
uncovered variants report at the switch unless partial, with the
exhaustiveness finding before item findings; second type-switch
defaults report capitalized against the first, and type-switch
`fallthrough` reports zero-width at the branch start. Labeled
branches resolve against the driver-supplied target, with scope
names that are not labels and non-loop continue targets
reported, while missing names stay for the ordinary use entry;
repeated labels report at the second declaration, and blank
labels report at declaration and use. No labeled
branch runs inside a defer, and returns never run inside one
either. Switch and branch violations report `SEM021`. Defers accept
anything but bare value expressions, quoting the driver-rendered
spelling; deferred declarations report separately at the `defer`
span. Defer violations report `SEM022`. Statement checking
borrows operands and caller diagnostic buffers for the call and
retains nothing. Procedure bodies fold driver-classified control
flow into return completion: sequential bodies complete on any
returning or diverging statement, `if` needs an else with both sides
completing, `when` folds on the driver's constant, only
unconditional loops inherit completion, and switches need a default
with every case completing; procedures with no results or all-named
results are exempt. Body-completion violations report `SEM023`. Body
checking borrows the driver's statement tree for the call and
retains nothing. Statements after a `return`, `break`, or
`continue` report separately with the diverging keyword;
unreachable violations report `SEM026`.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
