# Declaration and assignment checking

Reference: `odin` dev-2026-10-nightly:84bc3fc. Probes live outside the
repo under `/tmp/refdecl/t1`–`/tmp/refdecl/t31`.

`src/semantic/declare.odin` checks declarations (`check_declare`) and
assignments (`check_assign`) over resolved values. Declaration and
plain-assignment violations report `SEM016`; shared operator rules
keep their own codes (`SEM009` for constant-only string
concatenation and shift counts). Successful declarations answer one
type per name; assignments answer nothing. Pairs check independently
in order; evaluation order across pairs is a lowering concern. Every
message below is byte-exact against `odin -json-errors`, including
the absent trailing periods.

Values arrive with the driver-rendered source spelling (quoted into
diagnostics), the folded-constant spelling placed after `got`
(reusing the source spelling when empty), the bare-identifier name
when the value is one, a poisoned flag marking values whose own
checking already reported, and an only-undeclared flag marking
poisoned values whose evaluation reported only undeclared names
starting at the value's own position (or a bare use that still does
not resolve). Poisoned values suppress follow-ons: silence in
variable and assignment positions, and silence in constant position
when only-undeclared holds; anything else keeps `Invalid
declaration value 's + 1'`. A leading undeclared name means the
value never got off the ground, while a trailing one leaves a valid
prefix behind so the composition itself stays invalid. The declared
type still answers through `types_out` for poisoned values with a
declared type.

## Arity

Names and values compare by count: `Assignment count mismatch '2' =
'1'.` When a single multi-valued call expands and names run past its
results, each extra name reports `Missing expression for 'z'.`
Plain value lists never produce the follow-up. One untyped
`x := 1, 2` form is a reference syntax error, so the semantic rule
only sees expanded values.

## Declarations

A declared type converts every value with the call slice's shared
rules. Untyped constants convert with representability enforced;
typed values must equal the type. Conversion failures render the
`Cannot assign` tail by position: `in a variable declaration` for
`y: int = x`, `in assignment` for `y = x`, `in a constant
declaration` for typed constants. Untyped failures take the `got`
shape with the source spelling quoted first and the folded spelling
after `got` (`Cannot convert '01' to 'string' from 'untyped
integer', got 1`); fractional truncation quotes the source spelling
and shows the canonical form (`'1.50' truncated to 'int', got
3.0/2`); whole rationals convert silently (`z: int = 4/2` and
`w: int = 2.0` both check clean). Untyped integer overflow toward an
integer goal takes the
numeric shape with the violated bound (`Cannot convert numeric
value '300' from 'big' to 'u8' from 'untyped integer'`, detailed
with `The maximum value that can be represented by 'u8' is '255'`;
the detail always says maximum, even for the minimum bound). Without
a declared type, each value takes its default (`int`, `f64`, `bool`,
`string`, or its own type), still checked for representability
against that default. Empty value lists zero-initialize the declared
type across any number of names. Constant declarations require
constant values spelled as written (`'len(s)' is not a
compile-time known constant`), and identifier values in typed
constant declarations additionally note the declared name first
(`Cannot assign 'xs' of type 'string' to 'int'`).

## Assignments

Immutable targets fail (`Cannot assign to 'x'`), then plain
assignment converts like a typed declaration with the `in
assignment` tail. Compound assignment converts the value first with
compound spellings, then checks operator validity: `b += 1` reports
the conversion, while `b += true` reports `Operator '+=' is only
allowed with numeric expressions`. Arithmetic takes numeric targets,
`%` takes integers, `&=`/`|=` take integers, booleans, or bit sets,
and `+=` alone extends to strings. Matrix and fixed-array targets
take element-wise compound shapes instead (same shapes and
convertible untyped scalars conclude; typed outsiders mismatch
with matrix or statement spellings). There is no `^=` (`^` parses as
dereference) and no `&^=` (not valid syntax). Shifts convert the
amount before checking the target, mirroring binary shifts exactly:
integer targets only, untyped counts in `[0, 1024]`, unsigned typed
counts unchecked, fractional binary counts truncated toward `uint`,
every other float against the range. String `+=` always reaches the
constant-concatenation rule, since its target is never constant.

Assignment heads name the written value with the rendered goal:
nominal goals keep the written spelling while anonymous structs
normalize to the structural form (`struct {x: int}` over written
`struct{x: int}`). Identical anonymous structs convert
structurally — same field names in order with recursively equal
types, named sides never mixing — in declarations, assignments,
call arguments, and returns, and compare cleanly for equality.
Same-shape struct mismatches suggest a direct cast (`The expression
may be directly casted to type S`); different shapes stay
head-only.

## Shared corrections

Two shipped behaviors changed under new probe evidence. String `+`
used to accept runtime sides; the reference rejects them, so both
sides must now be constant. Shift diagnostics used operand-neutral
wordings; amounts now render canonically against the range
(`Shift amount '2000' must be <= 1024.`), unsigned-only
(`Shift amount 'k' must be an unsigned integer.`), and negativity
rules, with the singular shifted-operand shape.

## Deliberate diagnostic deltas

Severity, location, and failure partitions match the reference in
every probed case. Values render with the driver source spelling
rather than canonically: `'01'` stays `'01'`, `'1.50'` stays
`'1.50'`, calls render as written (`'getstr()'`), and identifiers
render by name (`'x'`). Canonical forms appear only after `got` and
in truncation display (`got 1`, `got 3.0/2`). Rationals are always
reduced fractional forms in this model, so a whole float that the
driver reduces to an integer checks as one. Type spellings fall back
to `the operand type` outside builtins. The numeric-overflow detail
travels as a note after the head, like the cast and operator
shapes. Sibling value-position
slices are byte-exact under shared `-json-errors` probes
(`/tmp/refconv3`–`/tmp/refconv11`, `/tmp/refgrp/w1`–`/tmp/refgrp/w3`):
untyped failures take the `got` shape with no site tail, integer
overflow takes the numeric shape with the folded value first and the
source spelling second (a negative value toward an unsigned goal
takes the negative note with the wrapped `~T(N)` suggestion when
it sits below the maximum instead), enum goals and untyped bools
toward integer goals take the legacy shape quoting the source
spelling, and typed mismatches take the `Cannot assign` shape
with the position tail.

## Tests

Twenty declaration tests pin count matching with expanded
follow-ups, default inference, typed conversion, zero
initialization, constant requirements, immutability, plain
conversion, arithmetic/bitwise compounds, shift compounds with
shared operator diagnostics, string compounds, malformed forms,
position tails with the constant name-site note, constant spellings
with numeric bounds, poisoned-value suppression,
conversion-before-domain compounds, enum mismatches quoting source
spellings, bool values toward integer goals with the legacy
shape, and negative values toward unsigned goals with the
negative and suggestion wording.

## Blank targets

Blank assignment targets discard without conversion: untyped
values fit, untyped `nil` reports at the value
(`Use of untyped nil in assignment to '_' identifier.`), and
compound operators report the blank-use shape at the target
(`'_' cannot be used as a value.`). Invalid-type values stay
silent (they already reported through evaluation). Three
assignment tests pin clean discard, nil, and compound shapes.

## Address-taking suggestions

Typed pointer conversion failures use driver-verified hint eligibility,
including file declarations and plain assignments. See
[declaration address hints](declaration-address-hints.md) for measured
eligibility/suppression rules and the 16 corpus regressions.
