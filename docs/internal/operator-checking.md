# Operator checking

Reference: `odin` dev-2026-10-nightly:84bc3fc. Probes live outside the
repo under `/tmp/refbang`, `/tmp/reffloat`, `/tmp/refinf`, `/tmp/refdiv`,
`/tmp/refmix`–`/tmp/refmix3`, `/tmp/refbools`, `/tmp/refmisc`–`/tmp/refmisc4`,
`/tmp/refrun`, `/tmp/op1`–`/tmp/opN`, and `/tmp/refpoly2` (shift-count
wordings, whole floats, float left-hand sides, cast-whole acceptance).

`src/semantic/operator.odin` checks binary and unary expressions over
classified `Operand` sides. `check_binary` dispatches on the operator
spelling to arithmetic, remainder, shift, bitwise, logical, and
comparison checkers; `check_unary` dispatches `+ - ! ~`. Both folds
record canonical constants from `constant.odin` when both sides are
constant. Violations report `SEM009` (binary) and `SEM010` (unary).
Typed operands never convert implicitly; untyped operands convert on
use, never into enums.

Same-typed arrays compare only when their element types are simply comparable,
recursing through arrays, struct fields, and union variants. Zero-length arrays
do not bypass this check, and pointers do not recurse into their pointees.
Same-typed structs and unions also require recursive comparability for equality
and ordering, with mismatched types retaining their existing precedence.
Distinct handles for structurally identical anonymous structs are also checked
as a pair. Anonymous, unadorned unions match by ordered identical variant
types for direct comparison; named unions remain nominal.
Typed union-to-variant equality is accepted when both operands are comparable;
ordering and incomparability report the reference's operand-specific shapes.
Untyped operands with a unique best variant follow that same comparison path.
Ambiguous and unmatched operands report the conversion with ordered variant
notes. A boolean with one close integer variant names that variant and suggests
an empty literal for false; other close-match diagnostics remain separate.
Constant boolean results use untyped variant ranking; runtime boolean results
consider boolean widths equally. Right-hand parenthesized boolean results use
the inner span and spelling for conversion errors, while left-hand parentheses
are retained. Binary expression whitespace is not yet normalized in this path.
Union comparison mismatches retain declared names rather than expanding their
variants; arithmetic mismatches also preserve declared union names.
Reference-backed package-mode regressions cover slices, maps, `any`, nested
arrays, and a struct containing a slice, plus a comparable pointer case.
An incomparable array and matching leaf scalar report the left operand's type.
With an `any` array leaf or an `any` scalar against an array, comparability is
checked in operand order even when their types differ.
Array comparisons with `nil` report incomparability for direct slice, map, and
`any` elements; direct pointer, procedure, enum, bit-set, `cstring`, and `typeid` elements allow
equality and reject ordering. Nested arrays reject `nil` conversion. Direct
nilable union elements report mismatched array and untyped-nil types;
non-nilable union elements report a conversion naming the union on the right
or the array on the left. Package entry still guards bit sets and `#no_nil`.
Nine existing `#no_nil` cases match in explicit single-file comparisons, but
the package-entry proof still rejects them; that evidence alone does not justify
opening the guard for arbitrary files and directives.
Empty array constants require separate exact-value modeling. With `A :: [2]int{}`,
the reference accepts `B :: A[0]`, but both `#assert(A[0] == 0)` and
`#assert(A[0] != 0)` fail. Replacing the element by an ordinary zero therefore
misfolds later expressions. The seven standalone empty-array indexing fixtures
added with the uniform-array work were removed when this was discovered; the
compact zero representation is restricted to direct parameter defaults until
the indexed exact value is modeled. Full reference and candidate runs remain
necessary after restoring those cases.
The reference also distinguishes direct and named uses: `C :: A[0] + 1` and
`C :: 1 / A[0]` are accepted, but with `B :: A[0]`, both `C :: B + 1` and
`C :: 1 / B` report invalid declaration values. `#assert(B == 0)` reports a
nonconstant boolean, unlike `#assert(A[0] == 0)`, which reports a failed
assertion. Constant indexing, binding, operators, and diagnostics therefore
need a shared model rather than a scalar-zero substitution.
Another exact-value case uses `A :: [2]^int{nil, nil}; B :: A[1]`.
The reference rejects `C :: B == nil`, `C :: nil == B`, and `C :: B + 1`
as invalid declaration values; direct binary declarations now match. Direct
`C :: A[1] == nil` instead receives the nonconstant-value diagnostic. Ordinary
variable and call uses of `B` are accepted. Nested binary uses and outer
parentheses preserve the reference's declaration span and error precedence.
Untyped string comparisons with `any` arrays similarly reject as incomparable;
numeric and boolean operands instead report conversion to `any`.
The reference normalizes binary-expression spacing in these diagnostics (for
example, `1+2` prints `1 + 2`); the current path retains source spelling.
Mismatching slice-element array types retain their complete structural
spellings instead of the generic operand fallback; named union elements retain
their names.
Comparable struct arrays accept equality with matching leaf scalars in either
order; ordered comparisons reject with both operand types. Comparable union and
procedure leaf scalars also permit equality and reject ordering with both types.
For `#assert`, binary conditions now use ordinary constant evaluation in
single-file checking. The package-entry proof admits single-digit decimal
equality and inequality with canonical spacing; broader binary assertions
remain guarded. Binary formatting and nonliteral message diagnostics also need
further reference-backed handling.

For `or_else` with a single boolean or pointer operand, the reference checks
the fallback before emitting the no-value finding. Untyped literal booleans and
typed boolean/pointer values follow this order in value positions and preserve
invalid constant declarations. Statement positions distinguish clean diverging
fallbacks from no-value and failed-fallback findings. Chained uses of a failed
boolean fallback still need the reference's types and
invalid-type diagnostics. Some pair fallbacks still need their own type and
diagnostic-order handling.

Enum-valued optional fallbacks resolve direct implicit selectors and report
missing members with close-name suggestions. The current edit-distance ranking
does not match the reference for transpositions, ties, or the exact ten-item
limit: with members `Alpha, Alpho, Alphe, Alphab, Alphaa, Alph, Alpa, Alphi,
Alphaab, Alphoab` and selector `.Alphad`, the reference uses a different order
and emits `... and 0 more ...`. These remain diagnostic mismatches.
Union-valued optional fallbacks resolve direct implicit selectors against a
unique enum variant; no match or multiple matching variants reject.
Runtime boolean results now resolve union variants independently of their
stored boolean type. Constant boolean expressions still need contextual
checking: `DB :: distinct bool; U :: union {bool, DB}` rejects `true == false` as ambiguous,
while `!true` and logical operators can produce findings at their operands
instead of the whole fallback. An integer-array union variant also reports its
scalar element type for an incompatible boolean constant.

Same-shaped boolean arrays (including nested arrays) follow the boolean
operator domain: bitwise and/or/xor and complement are valid; arithmetic,
remainder, bitwise and-not, and unary signs are rejected. The reference
also accepts boolean scalar broadcasting, including typed matching leaf
values and flexible boolean results, through nested fixed arrays. Typed
scalars with a different boolean identity still mismatch.
Same-shaped boolean array compound bitwise assignments are accepted and
arithmetic compound assignments rejected, including boolean scalar
broadcasts with the same leaf-identity rules. Float-array
remainder rejects same-shaped arrays and untyped numeric scalar broadcasts;
differently typed operands mismatch first, and an overflowing untyped scalar
fails conversion before the operator-domain check. Float-array compound
remainder is rejected for same-shaped and convertible scalar operands;
other nonnumeric array element domains need their own audit.
Typed numeric scalar operands broadcast through fixed arrays when their
type is identical to the leaf element. Nested arrays follow the same rule;
different typed scalars mismatch rather than converting. Compound assignments
broadcast the same matching typed scalar and preserve the integer and float
operator-domain restrictions.
Enum and bit-set scalar operands with matching leaf identity also broadcast
for equality, bitwise operators, and arithmetic allowed by their domains.
Matching enum and bit-set scalars also broadcast in compound assignments.
String and pointer arrays broadcast matching typed scalars for equality and
retain the element-domain errors for arithmetic and bitwise operators.
Untyped string scalars also broadcast; concatenation follows the reference's
asymmetric constant rules, including rejection of an untyped leading scalar.
Untyped numeric values broadcast through nested arrays as well; ordered
comparisons reject after conversion, and float overflow takes conversion
diagnostics before any operator-domain finding.
Unary signs reject string- and pointer-element fixed arrays, including nested
arrays. Bit-set array signs also reject; complement accepts bit-set and nested
integer arrays. Package-mode bit-set input remains independently guarded by
the command; the bit-set regressions also run in explicit single-file mode.
Other nonnumeric element domains retain their own audit obligations.
Same-shaped nested integer, enum, and bit-set arrays take binary bitwise
operators; float-array and-not reports the integer/bit-set domain message.
The matching array pairs also accept compound bitwise and/or.
Array-pair arithmetic checks string, pointer, struct, enum, and bit-set leaf
domains. String-array addition rejects a nonconstant left operand; a constant
left operand is accepted, with constant-result folding still separate.
Compound assignment also enforces those leaf domains; string-array `+=` is
nonconstant concatenation because its target is mutable.
Matching typed string/pointer/struct scalars and untyped string scalars take
the corresponding compound-domain findings after conversion.
Six original corpus cases match byte-for-byte in both single-file and
package comparison; the expanded reference corpus passes 3006/3006.
The measured reference binary is `dev-2026-10-nightly:84bc3fc`, SHA-256
`19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`.

## Binary numeric overflow

An untyped number that does not fit the typed side fails with the
numeric-value head (`Cannot convert numeric value '300' from '300'
to 'u8' from 'untyped integer'`) at the converting side's span, with
the bound note for integer goals (worded as the maximum even for the
minimum: `'i8' is '-128'` for `-200`), the negative note with the
wrapped `~T(N)` suggestion for negatives toward unsigned goals, and
head-only for float goals (huge values name the expanded canonical
digits with the written spelling in the `from` slot). Fractional
values toward integer goals take the truncation shape with the
written spelling (`'1.5' truncated to 'i8', got 3.0/2`). Whole floats
convert clean. The rule covers arithmetic, comparison, remainder,
and bitwise through the shared unification; shifts keep their own
count diagnostics.

## Typed float overflow

A finite exact result that overflows the target width rounds to a
signed infinity instead of failing: `big : f32 : 3.402823466e38` plus
itself checks clean and reads back `0x7F800000`, and the negated sum
reads `0xFF800000`. Untyped overflow is still a conversion failure at
the typed use (`Cannot convert numeric value ... to 'f32' from
'untyped float'`), because untyped constants keep exact rationals until
conversion. Division by zero stays an error in every domain, including
`0.0 / 0.0` (`Division by zero not allowed`).

`inf - inf` folds to the reference's negative quiet NaN bit pattern
(`0xFFC00000` for 32 bits, sign bit plus quiet bit set, probed with
`transmute(u32)`). `-0.0 + -0.0` stays `-0.0`; `1.0 + -1.0` is `+0.0`.
NaN never equals, not even itself.

## Conversion direction

Failed conversions always convert toward the typed side, or toward
the right side when both sides are untyped. The converting side keeps
its written spelling in the diagnostic head and its own span; typed
goals take the `got` tail with the canonical fold, except an untyped
boolean toward a typed integer, which keeps the plain untyped-value
shape. Typed goals name the declared spelling (`int`, `i64`, `f32`,
`bool`, `string`), so `x: int = 7; _ = x + "s"` reports
`Cannot convert '"s"' to 'int' from 'untyped string', got "s"` while
`x: i64` reports `'i64'`. Bitwise operators convert exactly one string
side like arithmetic and reject string-against-string with the
integers-booleans-bit-sets shape.

## Boolean routing

Booleans participate in unification; they are not rejected up front.
The routing follows the typedness of each side:

- Both sides boolean: arithmetic reports `Operator '<op>' is only
  allowed with numeric expressions`, remainder reports
  `Operator '%' is only allowed with integers`, and `==`/`!=` fold
  (`true == b` holds). Ordered comparisons of booleans fail with
  `Cannot compare expression. Operator '<op>' not defined between
  the types 'bool' and 'bool'.` (untyped pairs keep `untyped bool`
  names; any typed side lends its name to both).
- Typed boolean with an untyped value: the untyped side converts toward
  `bool` and the failure takes the `got` tail (`Cannot convert '1'
  to 'bool' from 'untyped integer', got 1`). The reverse direction
  converts the untyped boolean toward the typed domain, with the
  `got` tail except toward typed integers (`Cannot convert '1' to
  'f32' from 'untyped bool', got 1`, but `Cannot convert untyped
  value 'true' to 'i32' from 'untyped bool'.`).
- Both sides untyped with a boolean: the left side converts toward
  the right side's domain (`1 + true` converts `'1'` toward
  `'untyped bool'`; `true + 1.5` converts `'true'` toward
  `'untyped float'`).
- Typed boolean with a typed non-boolean: `Mismatched types in binary
  expression.` (`b + i`, `b % i`).

Shifts convert untyped boolean sides the same way (`true << 1` and
`1 << true` both report the untyped-integer conversion); typed boolean
sides keep the shifted-operand and unsigned-count diagnostics.
Untyped float left-hand sides shift and fold exactly by scaling the
rational numerator (`1.5 << 1` folds to `6/2`); typed float
left-hand sides fail as `Shifted operand 'f' must be an integer`.
Shift counts take driver spellings on both sides: untyped integers in
[0, 1024] with negatives named, whole untyped floats in [0, 1024]
(`2.0` folds a count of 2, `-2.0` and out-of-range wholes fail the
range), and fractional floats fail the range in binary shifts
(`Shift amount '1.5' must be <= 1024`) while truncating toward `uint`
in compound assignment (`'1.5' truncated to 'uint', got 3.0/2`).

## Strings

String constants record raw bytes under a new `Constant` kind with no
text validation beyond the pool bound; the empty string is valid.
Untyped strings classify to a dedicated `Untyped_String` side mirroring
`Untyped_Bool`, and typed strings attach their bytes like other text
constants. `+` over two strings concatenates constant strings only,
with the typed side (if any) winning the result type; runtime sides
fail with `String concatenation is only allowed with constant
strings.`
Every comparison folds byte-wise: first differing byte decides, then
the shorter prefix sorts first (`"abc" < "abd"` holds,
`"abc" < "ab"` does not).

Outside concatenation and comparison, strings convert toward the
typed side, or toward the right side when both sides are untyped:
`1 + "s"` converts `'1'` toward `untyped string`, `"s" + 1` converts
`'"s"'` toward `untyped integer`, and `s + 7` takes the `got` tail
(`Cannot convert '7' to 'string' from 'untyped integer', got 7`).
Typed clashes mismatch (`s == i` reports the comparison mismatch,
`s % i` the binary one). Both-string spellings take the operator's
domain error: numeric expressions for `-`, integers-only for `%`,
integers/booleans/bit-sets for `&` and `|`; exactly one string side
under `&`/`|` converts like arithmetic instead. Shifts convert
untyped string sides toward `untyped integer`. Converted string
values render double-quoted (`Cannot convert untyped value '"a"' to
'untyped integer' from 'untyped string'.`), including inside `~"a"`
and `b == "a"`.

`&&` and `||` reject non-booleans with `Operator '&&' is only allowed
with boolean expressions.` (note *with*, where prefix `!` uses *on*),
and exactly-one-boolean sides convert like the other operators
(`b && 1` converts `1` toward `bool`). A word-form `and` between
strings fails to parse in the reference at all; only `&&` was probed.

## Deliberate diagnostic deltas

Severity, location, ordering, and failure partitions match the reference
in every probed case. Wording differs where the reference quotes
expression source text or a full type spelling, which needs a source
view and a type printer the checker does not have yet:

- `b + i` reference: `Mismatched types in binary expression 'b + i' :
  'bool' vs 'i32'`. Ours drops the expression and type spellings.
- `b == i` reference: `Cannot compare expression. Mismatched types
  'bool' and 'i32'.` Ours reports the shared mismatch diagnostic.
- Shift amount errors quote the driver count spelling
  (`Shift amount '2000' must be <= 1024`, `Shift amount 'k' must be
  an unsigned integer`, `Shifted operand 's' must be an integer`),
  falling back to the rendered value when the driver omits it.
  Fractional binary counts fail the range rather than truncating,
  which only compound assignment does.
- Unary `-`/`+` on booleans name the value (`Operator '-' is not
  allowed with 'true'`). Ours uses the shared numeric-expressions
  wording under `SEM010`.
- Operator-guard messages carry no trailing period, matching the
  reference (`Operator '-' is only allowed with numeric
  expressions`, `Division by zero not allowed`, `Operator '&' is
  only allowed with integers, booleans, or bit sets`).
- `!` over an integer operand appends the reference suggestion
  notes (`Did you mean ... '<spelling> == 0'`, the `~` hint);
  other operand kinds keep the head alone. Unary diagnostics
  locate the whole operand span where the reference points at the
  operator.

## Intentional strictness

Constant `1.5 << 1` passes the reference checker (and folds); the
historical LLVM-backend crash for it belongs to lowering, not
checking, and stays out of scope here. Constant `1 << 1.5` fails
checking with the range diagnostic. Files with several constant
float shifts flip between range errors and silent folds across
identical reference runs, so our checker deterministically
range-checks fractional binary counts and notes the instability;
single-construct probes are stable and byte-exact.

## Comparison mismatches

Typed clashes under any comparison operator report the comparison
wording with both operand domains across the whole binary
(`Cannot compare expression. Mismatched types 'string' and
'int'.`). Arithmetic, remainder, bitwise, and logical name the
written expression with both domains at the operator span
(`Mismatched types in binary expression 's % x' : 'string' vs
'int'` at a point at the operator), keeping the plain wording
only when a spelling is missing. Aggregate and nominal operands
convert an untyped side
toward the named goal (`Cannot convert untyped value '1' to 'S'
from 'untyped integer'`, goals `S`, `E`, `map[string]int`,
`^int`, `[]int` rendered through the member renderer) at the
converting span, and every other valid typed pairing with an
aggregate or enum side mismatches in the caller's style
(`Mismatched types in binary expression 'm + i' :
'map[string]int' vs 'int'`, `Cannot compare expression.
Mismatched types 'S' and 'bool'.`). Known deltas: transparent
array arithmetic (`a + 1` builds clean in the reference) and
distinct transparency (`d + 1` builds clean) are type-system
gaps, not diagnostics; enum string goals
omit the member suggestions; shift-operand failures keep our
whole-operand span.

## Nil comparisons

Probed against `odin` dev-2026-10-nightly:84bc3fc (96 `nil`
files under `/tmp/nilprobe`). The driver keeps `nil` as an
untyped marker with no operand, so comparisons with a `nil`
side route through `check_nil_comparison`, which builds the
`Untyped_Nil` side directly and classifies only the live side;
every other operator with a `nil` side keeps the silent
poison. `nil` against `nil` never compares, for equality and
ordered operators alike, at the whole comparison (`Cannot
compare expression. Type 'untyped nil' is not simply
comparable, so operator '==' is not defined for it.`).
Equality against a nilable goal (pointers, multi-pointers,
procedures, maps, slices, enums, bit sets, unions, distinct
bindings unwrapped to those) checks clean with no folding;
against any other goal it converts the nil spelling toward
the goal at the nil span (`Cannot convert untyped value 'nil'
to 'int' from 'untyped nil'`), naming distinct goals by their
declared name (`'I'`) and untyped goals by their domain
(`'untyped integer'`). Ordered operators never order against
`nil`: a nilable goal names `nil` at the whole comparison,
except slices and maps on the right of the operator, which
name the goal itself (`Type '[]int' ...`,
`Type 'map[string]int' ...`); `nil` on the left always names
`nil`. Non-nilable goals convert at the nil span exactly like
equality. Clean equality answers the boolean type and flows
into outer expressions. The comparison predicate stays
separate from the call `goal_is_nilable` because calls convert
`nil` toward union goals through their own path.

Non-comparison operators with a `nil` side check in
`check_nil_binary`, which builds the nil side the same way
and classifies only the live side. Both-`nil` keeps the
numeric-only shape at a point at the operator. A typed live
side converts `nil` toward its goal at the nil span (`to
'int'`, `'bool'`, `'string'`, `'S'`, `'D'`, `'[3]int'`);
a goal that accepts `nil` (pointers, procedures, maps,
slices, enums, bit sets, unions, via the shared nilable
predicate) mismatches in the binary style at a point at the
operator (`'p + nil' : '^int' vs 'untyped nil'`). An
untyped live side converts toward the right side at the
left span, in either order (`'1'` to `'untyped nil'`,
`'nil'` to `'untyped integer'`). Shifts aim a nil count
at the untyped-integer count goal instead of the base type;
a nil shift base checks only the count, since the reference
reports count problems before base problems (a valid count
reports nothing). Tests: one operator pin (typed and
untyped converts both orders, nilable mismatch, both-`nil`,
shift count and base) and five driver pins (int convert,
pointer mismatch, both-`nil`, shift count and base).

Unary operators over `nil` check in `check_nil_unary`,
which reports directly from the operator and the spelling
at a point at the operator: `-nil` and `+nil` name the
spelling in the not-allowed shape, `!nil` keeps the
boolean-only shape, and `~nil` keeps the
integers-booleans-bitsets shape. Address (`&nil`) already
diagnosed through its own checker; dereference (`^nil`,
`'nil' used as a type when not a type`) stays with the
deref box. Tests: one operator pin (signs,
boolean-only, complement) and four driver pins (negation,
logical not, complement, address).

Out of scope (recorded, not implemented): `any`, `cstring`,
`typeid`, and `[dynamic]` have no thor type yet, so their
nil comparisons cannot reach the comparator (reference: `any`
and union equality clean, `cstring < nil` clean,
`typeid < nil` takes the pairwise shape after silent
conversion). Procedure and bit-set
variables flow since their signatures resolve (see below);
the nil matrix pins their shapes with constructed sides in
`operators_compare_nil_matrix`, and declared variables are
covered end to end.

## Same-type aggregate comparisons

Same-canonical-type pairs check in `check_same_aggregate`
before unification; mixed types keep the established
mismatch paths. Slices and maps are never simply comparable:
equality and order both report the incomparable shape at the
whole comparison (`Type '[]int' is not simply comparable, so
operator '==' is not defined for it.`), naming distinct
slices and maps by their declared name (`'D'`). Pointers
(including multi-pointers and distinct bindings to them)
order cleanly with no folding. Structs, unions, procedures,
and fixed arrays take the pairwise ordered shape at the whole
comparison with nominal names (`Operator '<' not defined
between the types 'S' and 'S'.`, `'Value'`, `'P'`;
anonymous arrays fall back to the structural rendering
`'[2]int'`). Bit sets conclude cleanly for equality and
order alike, answering the boolean type with no folding.
Integer-base distinct values order like their base,
folding constant sides and answering the boolean type
otherwise. Equality between same-type pointers, structs,
unions, procedures, arrays, and distinct values keeps the
established clean fold. Out of scope: non-integer-base
distinct pairs and aliased goals keep the legacy paths.

## Procedure types

Procedure signatures resolve in `resolve_proc_type`
(`src/driver/resolve.odin`): the convention records opaquely,
every parameter and result type resolves recursively with
results in the parameter scope, minted scopes hold a variable
symbol per name, and defaults never evaluate. Generic
signatures, where clauses, and tags stay outside; any
unresolvable part fails so the caller defers or reports. A
bodyless `P :: proc(x: int)` therefore declares a `Type_Name`
exactly like a struct or union alias, and annotations,
aliases, parameters, and results all flow through the same
path — procedure literals with bodies keep the existing
value path untouched. Separately declared identical
signatures are mutually assignable and comparable
(`_ = g == h` checks clean); procedure types compare
structurally over parameter/result shapes plus the
normalized calling convention (`proc` and `proc "odin"`
match, `"c"` stays distinct), while distinct bindings stay
opaque. Pairwise and mismatch shapes name each side
separately (`'P' and 'Q'`), and conversion goals render
nominally (`to 'P'`) with structural fallback for anonymous
types. Declared procedure variables flow everywhere values
do: equality, ordering, calls with argument checking
(`p(1.5)` truncates at the argument), and `nil`
comparisons. Out of scope: the convention-mismatch notes
(`Expected "cdecl", got "odin"`) that follow the reference
assign line and generic signature annotations.
Tests: four resolver pins (simple/results/undeclared-param/
poly signatures), one structural-identity pin (renames,
widths, conventions, distinct opacity), and five driver
pins (alias clean, `'P'` conversion, call truncation,
same-signature clean, convention mismatch).

## Bit sets

Bit-set element domains resolve in `resolve_bit_set_type`
(`src/driver/resolve.odin`): the parameter holder carries
the domain alone or the domain plus an explicit backing
behind its separator, while range domains keep the
unchecked path. The domain must name a declared enum type
and the backing a sized integer type; either failure
defers or reports through the caller. Widths measure
against the caller's explicit target description — never
the compiler host — with transient bigint temporaries on
the caller's scratch; both travel in the resolver state
(`resolve_type` and `resolve_pattern` take them, threaded
from the check state or body walker at every call site). A
bodyless `S :: bit_set[E]` therefore declares a `Type_Name`
exactly like any other alias, and annotations, aliases,
parameters, and results all flow through the same path.
Conversion goals and mismatch pairs render structurally
(`to 'bit_set[E]'`, `'bit_set[E]' and 'bit_set[F]'`, with
`; backing` spelled out when present) even through
aliases, unlike every other nominal goal; identity compares
element, underlying, and width. Untyped values convert
toward that goal at the converting span (`'1'` from
`untyped integer`, `'1.5'` from `untyped float`); typed
outsiders mismatch in the caller's style. Same-typed sets
compare cleanly for equality and order; `nil` equality
answers bool since bit sets accept `nil`, and ordered
`nil` keeps the established uncomparable shape.
Arithmetic over two bit sets keeps the legacy undefined
shape: set operations belong to a later box. Out of scope:
range domains, bit-set constant folding, oversized
backings (pinned only at the construction seam, not the
resolver), and `nil` initialization of bit-set variables.
Tests: five resolver pins (domain, undeclared domain,
backing, undeclared backing, non-enum domain), one
operator pin (int/float converts, two mismatch shapes,
equality and order clean, backed rendering and mixed
mismatch), and five driver pins (convert, mismatch,
same-type clean, `nil` clean, backed convert).

## Tests

Fifty-nine operator tests pin untyped folding, typed conversion,
division by zero, checked shift counts, bitwise and complement shapes,
exact float folding (including overflow to infinity and NaN payloads),
cross-domain comparison, enum domains, unary shapes, boolean logic,
bad shapes, the four boolean-routing partitions, string concatenation
and comparison, string remainder/bitwise/logical routing, string
unary/shift shapes, the conversion-direction rule (untyped-left,
typed-goal `got` tails, integer-goal boolean plain shape, and
exactly-one-string bitwise conversion with operand spans), numeric
overflow (bound/negative/suggestion notes, truncation, float
head-only), comparison mismatches (domain names, ordered-bool
operator shape, whole-binary spans), binary mismatches
(written-expression shape at an operator point), and
aggregate-goal conversions (nominal goal names, converting
spans, typed-pair mismatches in caller style), and the nil
comparison matrix (both-`nil`, nilable equality in both
orders, conversions toward typed and untyped goals, ordered
nil-naming, slice/map goal-naming with the nil-left
asymmetry, and fail-closed invalid operators), and same-type
aggregate comparisons (pointer ordering, slice/map
incomparability with distinct naming, nominal pairwise
shapes, distinct folding, mixed-type fallthrough, and the
numeric-path guard), and bit-set comparisons (structural
goal rendering, int/float converts, structural mismatch
names, typed-outsider mismatches, and clean equality and
order), nil arithmetic (typed and untyped converts in
both orders, nilable binary mismatches, both-`nil`
numeric-only, and shift-count goals), and nil unary
(signs, boolean-only, and complement shapes at operator
points), and fixed-array and matrix element-wise operations
(same-shape arithmetic with scalar broadcast, inner-dimension
matrix multiplication, integer-only bitwise domains,
division/remainder and ordered matrix rejections, structural
matrix equality through distinct bindings with nominal
mismatch spellings, and unary shapes).

Float shift counts are split by stability. A typed float count answers the
unsigned-integer shape at the count's span (pinned). Untyped float-literal
counts are nondeterministic in the reference itself: repeated `odin check`
runs of identical files flip between the bound shape, the truncation shape,
and (for whole values) clean. Nothing pins that ground: no corpus case and
no driver test may cover untyped float shift counts. Thor stays
deterministic (bound shape for non-whole literals, clean for whole ones)
without pinning it.

Unary signs over bit sets name the written operand spelling in the
not-allowed shape (`SEM010`, point at the operator, no correction);
complement over sets stays clean. Mixed-domain sets mismatch in the
caller's style under every operator (binary point, compare whole
range); unprovable pairings keep the legacy undefined shape.

Same-typed scalar float pairs reject with the reference domain
diagnostic at the operator point for `&`, `|`, `~`, and `&~`
(the last names only integers and bit sets). Four corpus regressions
pin these shapes. Typed scalar operands require matching types before domain checking;
structs, pointers, slices, maps, enum and bit-set mismatches report
the measured point and domain names. Untyped numeric operands unify
before domain checking, including exact whole-value conversion and
constant folding. Enum/bit-set string conversions, enum suggestions,
boolean `&~`, and nil pairs retain their measured forms. Original
corpus regressions cover both typed and untyped domains; a 13-by-13
operand matrix across four operators found no differences on the
configured reference. See [binary bitwise audit](binary-bitwise-audit.md)
for evidence, distinct-type handling, and remaining type-resolution
dependencies; element-wise pairs follow below.

## Fixed-array arithmetic

Reference: `odin` dev-2026-10-nightly:84bc3fc, measured on
Windows/amd64. Probes live outside the repo under
`/tmp/thorbox2` (`arr_*` files).

Fixed arrays take element-wise arithmetic like matrices:
`+`, `-`, `*`, `/`, `%` take same-shape arrays and untyped
numeric scalars that convert toward the element type;
`&`, `|`, `&~` take integer arrays alike; unary `+`/`-` take
every array while `~` takes integer arrays only; `==`/`!=`
take the same pairs (and convertible untyped scalars) while
ordered operators keep the generic unordered/mismatch shapes.
Typed outsiders mismatch in the generic binary style naming
the written expression (`'x + i' : '[3]int' vs 'i32'`);
compound assignments take the same shapes with statement
spellings under `SEM016` (`'x += y' : ...`). Slices and
dynamic arrays keep the numeric-only shape; mixed-shape
ordered array comparisons keep the compare mismatch.
Distinct arrays keep nominal identity (unlike distinct
matrices, which check structurally).
# Invalid nil assertion spelling

For `B :: A[1]` where `A :: [2]^int{nil, nil}`, the reference reports
`B.(int)` for the invalid declaration value even when the source spells the
assertion as `B.( int )` or includes a comment before `)`. Its diagnostic span
ends at the type, excluding trailing trivia. Expression diagnostic spellings
currently retain this trivia; assertion-specific canonical spelling needs to be
modeled before these forms can match.

For invalid callees the reference also prints `B(..Missing)` as `B(Missing)`
in an invalid-declaration message. The operand and diagnostics are checked,
but declaration spellings still retain the written spread marker.
