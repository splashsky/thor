# Declaration and assignment checking

Reference: `odin` dev-2026-10-nightly:84bc3fc. Probes live outside the
repo under `/tmp/refdecl/t1`–`/tmp/refdecl/t31`.

`src/semantic/declare.odin` checks declarations (`check_declare`) and
assignments (`check_assign`) over resolved values. Declaration and
plain-assignment violations report `SEM016`; shared operator rules
keep their own codes (`SEM009` for constant-only string
concatenation and shift counts). Successful declarations answer one
type per name; assignments answer nothing. Pairs check independently
in order; evaluation order across pairs is a lowering concern.

## Arity

Names and values compare by count: `Assignment count mismatch '2' =
'1'.` When a single multi-valued call expands and names run past its
results, each extra name reports `Missing expression for 'z'.`
Plain value lists never produce the follow-up. One untyped
`x := 1, 2` form is a reference syntax error, so the semantic rule
only sees expanded values.

## Declarations

A declared type converts every value with the call slice's shared
rules: untyped constants convert with representability enforced
(`x: u8 = 300` fails, `z: i32 = 1.5` truncates), and typed values
must equal the type (`Cannot assign value '5' of type 'i32' to 'f64'
in assignment.`). Without a declared type, each value takes its default
(`int`, `f64`, `bool`, `string`, or its own type), still checked for
representability against that default. Empty value lists
zero-initialize the declared type across any number of names.
Constant declarations additionally require constant values
(`Cannot assign non-constant value to constant 'X'.`).

## Assignments

Immutable targets fail (`Cannot assign to 'x'.`), then plain
assignment converts like a typed declaration. Compound assignment
checks operator validity first with compound spellings: arithmetic
takes numeric targets, `%` takes integers, `&=`/`|=` take integers,
booleans, or bit sets, and `+=` alone extends to strings. There is no
`^=` (`^` parses as dereference) and no `&^=` (not valid syntax).
Shifts convert the amount before checking the target, mirroring
binary shifts exactly: integer targets only, untyped counts in
`[0, 1024]`, unsigned typed counts unchecked, fractional binary
counts truncated toward `uint`, every other float against the range.
String `+=` always reaches the constant-concatenation rule, since its
target is never constant.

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
every probed case. Values render canonically rather than quoting
source: `'five'` arrives as `'5'`, rationals render in decimal form
(`'3.0/2'`), and non-constant values render as the bare word value.
Type spellings fall back to `the operand type` outside builtins, and
conversion tails are dropped. Whole-valued float literals depend on
driver normalization: rationals are always reduced fractional forms
in this model, so a whole float that the driver reduces to an integer
checks as one.

## Tests

Twelve declaration tests pin count matching with expanded follow-ups,
default inference, typed conversion, zero initialization, constant
requirements, immutability, plain conversion, arithmetic/bitwise
compounds, shift compounds with shared operator diagnostics, string
compounds, and malformed forms.
