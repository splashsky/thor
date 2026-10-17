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
'untyped integer'.` versus `Cannot cast value as 'int' from 'the
operand type'.`

## Transmutes

Both sides need sizes from explicit extents, with language-ABI
fat-pointer headers derived from the target pointer width for strings
and slices (two pointers) and maps (one pointer); procedures have no
agreed size and fail. Mismatches fail naming both byte counts
(`Transmuted types must have equal size, got 4 vs 8 bytes.`), untyped
values fail outright, and results never fold even for constants, which
the reference confirms by rejecting transmutes in `when` conditions.

## Deliberate diagnostic deltas

Severity, location, and failure partitions match the reference in every
probed case. Wording differs where the reference quotes expression
source text, which the checker does not carry: values render
canonically (`'7.9'` for a `7.9` literal arrives as `'79/10'`, and a
negated literal loses its parentheses), non-constant values render as
the bare word value, and type spellings fall back to `the operand
type` outside builtins. Conversion tails are dropped throughout. NaN
and infinities render as `NaN`, `Inf`, and `-Inf` in value slots.

The structural type system cannot tell `uint` from `uintptr`, so
unsigned pointer-sized integers convert both ways where the reference
wants nominal `uintptr` alone. Accepting `uint` is the documented
deviation; rejecting valid `uintptr` casts would break far more real
code, and the spelled builtins (`int` versus `i64`) still route
exactly.

## Tests

Five cast tests pin integer representability, float rounding and
overflow, boolean/string/enum rules, pointer/uintptr routing, and
transmute sizes without folding.
