# Cast and transmute checking

Reference: `odin` dev-2026-10-nightly:84bc3fc. Probes live outside the
repo under `/tmp/refcast`–`/tmp/refcast18`.

`src/semantic/cast.odin` checks `cast` (`check_cast`) and `transmute`
(`check_transmute`) over a resolved target type and a classified value
operand. Casts report `SEM013`, transmutes report `SEM014`.

## Casts

Identical types pass through with the value untouched. Otherwise the
target domain decides:

- Integers (and enum bases, with no variant check: `cast(Color)5`
  holds) convert constants with overflow rejected and fold the
  canonical text; fractional rationals and float bits fail, except
  integral float bits which fold. Booleans fold to 1 and 0, and
  non-constant numerics pass for runtime conversion, which wraps.
- Floats convert integers exactly and round rationals once with
  overflow rejected (`cast(f32)1e300` fails, unlike arithmetic folding
  which rounds to infinity). Float bits re-round across widths with
  NaN and infinities preserved; non-constant numerics pass through.
- Booleans pass through from booleans, pass non-constant integers for
  runtime truth, and reject integer constants outright, even 0 and 1.
  Floats and strings fail either way.
- Strings pass through from strings and convert from u8 slices as
  runtime views; the reverse direction fails both ways.
- Pointers pass through from pointers and convert from unsigned
  pointer-sized integers. Every other integer fails, including signed
  and explicitly sized ones (`cast(u64)p` fails), with the reference's
  uintptr-first guidance behind our diagnostic.

Constant casts fold (`cast(i32)300` is usable as an array count, and
typed constants fold too, both probed through `when` and count
positions). Value diagnostics quote canonical text for constants and
the bare word value otherwise: `Cannot cast '300' as 'u8' from
'untyped integer'` versus `Cannot cast value as 'int' from 'the
operand type'`.

## Conversion calls

`T(v)` calls where `T` is a builtin type name or a non-procedure
nominal check through the same cast (`check_conversion_call` in
`src/driver/generic.odin`, arity heads in `check_conversion_arity`).
Heads never carry a trailing period and quote the written source
value (`u8(200 + 200)` fails naming `'200 + 200'`, `u8(F)` naming
`'F'`), while notes quote canonical texts. Goal types render
nominally (`MyInt`, `Color`, `P`), aliases resolved (`A` renders
`int`).

Arity verdicts precede evaluation: extra arguments (`Too many
arguments in conversion to 'u8'`) and missing ones (`Missing
argument in conversion to 'u8'`) report at the whole call, mixed
positional and named arguments (`Mixture ...`) at the first
divergent argument, and a lone `field = value` at the whole call
before its value still evaluates (so `u8(v = nosuch)` reports both).
Single values gate void calls through the compound value-use shape
(`'noret()' used as a value`) and multi-result calls through the
N-valued shape at the value span, then convert and answer the goal
type with any folded constant.

The note matrix, probed case by case: overflow carries the cannot
note plus the violated bound worded as the maximum even for the
minimum (`i8(-300)` notes `'-128'`); unsigned goals with negative
constants carry the negative note instead of any bound, plus the
wrapped suggestion when the magnitude sits below the maximum
(`~u8(0)` for `-1`, `~u8(4)` for `-5`, silent for `-255` and
beyond); fractional rationals carry the truncation note with no
bound (`7.0/2`), while whole pairs (`1500/1` from `1.5e3`) carry it
with the reduced integer plus the integer notes (`1500` plus the
maximum); non-integer goals carry the cannot note quoting the
rendered fraction (`'5.0/2'`, `'3'` for whole); enums never carry
bound, negative, or suggestion notes; non-constant sides stay
head-only. Shadowing locals win over builtins (`u8 := 5` then
`u8(3)` reports the non-procedure callee shape, byte-exact).

## Transmutes

Both sides need sizes from explicit extents, with language-ABI
fat-pointer headers derived from the target pointer width for strings,
slices, and `any` (two pointers) and maps, cstrings, and typeids (one
pointer); procedures have no agreed size and fail. Mismatches fail in
the reference spelling naming the written operand, the goal, and both
byte counts (`Cannot transmute 'v' to 'i64', 16 vs 8 bytes`, no
trailing period), untyped values fail with `Cannot transmute untyped
expression: 'v'`, and results never fold even for constants, which
the reference confirms by rejecting transmutes in `when` conditions.

Driver `transmute` and explicit-`cast` expressions check through
`check_cast_expr` (`src/driver/select.odin`): the goal resolves as a
type expression (undeclared names report `Undeclared name: T` through
the use checker and poison), the operand evaluates, and the semantic
checker runs at the operand span with the operand source text. Nil
casts route to `check_cast_nil` (nilable goals conclude cleanly,
others fail head-only); nil transmutes take the untyped shape.
Transmute extents build from the injected target description (fixed
language widths, pointer size from the target pointer width, which
the request gate requires). Findings poison the result. Transmutes
*to* `any`/`cstring`/`typeid` goals are sized but unprobed against
the reference. Type-call conversions (`T(v)`) do check through
`check_conversion_call`: a `cstring` value converts toward `string`
answering the goal, while a `string` toward `cstring` fails in the
cannot shape. Untyped string constants toward `cstring` goals
convert cleanly (`cast(cstring)"hi"`); bound notes need a numeric
source, so strings toward integer goals take the cannot note alone.
`any` sources convert only toward `any` goals (identity through the
same-type rule); every other goal fails head-only naming the source
`any` (`Cannot cast 'a' as 'string' from 'any'`), through both the
`cast` expression and conversion-call forms. The `typeid_of` builtin
takes exactly one type argument and answers the `typeid` type (driver
`check_typeid_of_call`): value arguments report `Expected a type for
'typeid_of'` at the argument span, other arities report at the closing
parenthesis byte, and undeclared names take the ordinary undeclared
shape. Same-type goals conclude cleanly (including aliases, which
canonicalize away); distinct types convert explicitly with their base
in both directions, while distinct-to-distinct across different names
stays rejected.

## Deliberate diagnostic deltas

Severity, location, and failure partitions match the reference in every
probed case. Explicit-cast values still render canonically (a `7.9`
literal arrives as `'79/10'`, and a negated literal loses its
parentheses), non-constant values render as the bare word value, and
nominal sources render by name while pointers, arrays, structs, and
procedure signatures render structurally (`^int`, `[4]f32`,
`struct {x: int}`, `proc(^int) -> int`); only unrenderable goals keep
the `the operand type` fallback. Conversion calls quote the written
source value instead. Conversion tails are dropped throughout. NaN
and infinities render as `NaN`, `Inf`, and `-Inf` in value slots.

The structural type system cannot tell `uint` from `uintptr`, so
unsigned pointer-sized integers convert both ways where the reference
wants nominal `uintptr` alone. Accepting `uint` is the documented
deviation; rejecting valid `uintptr` casts would break far more real
code, and the spelled builtins (`int` versus `i64`) still route
exactly.

Typed float-bits constants that truncate toward an integer goal carry
our exact decimal expansion in the note; the reference prints
unrelated text there (probed on `H : f32 : 1e30`), so this shape stays
a delta. Typed procedure values as conversion arguments render their
signature; composite conversions (`[4]int(...)`), type values in
argument position, and spread arguments keep their existing
(unchecked or parser-level) shapes.

## Tests

Ten cast tests pin integer representability, float rounding and
overflow, boolean/string/enum rules, pointer/uintptr routing,
transmute sizes without folding, the reference transmute spelling
shape, new-kind transmute sizes (`any` at sixteen bytes, `cstring`
and `typeid` at eight), conversion arity heads, the integer note
matrix with the suggestion boundary, and truncation forms. The
`casts_cstring_string_pair` extension pins untyped-string toward
`cstring` conversion; `casts_nil_goals` pins nil-goal acceptance and
the head-only failure. Twelve driver tests pin the expression forms
end to end (string/cstring/numeric/same-type/nil-pointer cleans;
string/fraction/bool/overflow/cstring/nil rejects with notes;
undeclared goals; same-size transmute cleans with size and untyped
rejects), with seventeen corpus regressions.
