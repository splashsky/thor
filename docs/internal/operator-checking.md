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

## Boolean routing

Booleans participate in unification; they are not rejected up front.
The routing follows the typedness of each side:

- Both sides boolean: arithmetic reports `Operator '<op>' is only
  allowed with numeric expressions.`, remainder reports
  `Operator '%' is only allowed with integers.`, and `==`/`!=` fold
  (`true == b` holds). Ordered comparisons of booleans fail with
  `Operator '<op>' is not defined between booleans.`
- Typed boolean with an untyped value: the untyped side converts toward
  `bool` and the failure names it (`Cannot convert untyped value '1'
  to 'bool' from 'untyped integer'.`). The reverse direction converts
  the untyped boolean toward the typed domain (`Cannot convert untyped
  value 'true' to 'i32' from 'untyped bool'.`).
- Untyped boolean with an untyped number: the boolean converts toward
  the other kind (`... to 'untyped integer' ...`, `... to 'untyped
  float' ...` for `true % 1.5`).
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

Outside concatenation and comparison, strings unify exactly like
booleans with the `string`/`untyped string` domain names: mixed sides
convert the untyped side toward the other domain (`"a" + 1` converts
toward `untyped integer`, `s == 1` converts toward `string`), and typed
clashes mismatch (`s == i` reports the comparison mismatch, `s % i`
the binary one). Both-string spellings take the operator's domain
error: numeric expressions for `-`, integers-only for `%`,
integers/booleans/bit-sets for `&` and `|`. Shifts convert untyped
string sides toward `untyped integer`. Converted string values render
double-quoted (`Cannot convert untyped value '"a"' to 'untyped integer'
from 'untyped string'.`), including inside `~"a"` and `b == "a"`.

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
- `b + 1` reference appends `, got 1` to the conversion: `Cannot
  convert '1' to 'bool' from 'untyped integer', got 1`. Ours uses the
  shared conversion wording without the restated value.
- Shift amount errors quote the driver count spelling
  (`Shift amount '2000' must be <= 1024`, `Shift amount 'k' must be
  an unsigned integer`, `Shifted operand 's' must be an integer`),
  falling back to the rendered value when the driver omits it.
  Fractional binary counts fail the range rather than truncating,
  which only compound assignment does.
- Unary `-`/`+` on booleans name the value (`Operator '-' is not
  allowed with 'true'`). Ours uses the shared numeric-expressions
  wording under `SEM010`.
- `!5` matches exactly: `Operator '!' is only allowed on boolean
  expressions.`

## Intentional strictness

Constant `1.5 << 1` passes the reference checker (and folds); the
historical LLVM-backend crash for it belongs to lowering, not
checking, and stays out of scope here. Constant `1 << 1.5` fails
checking with the range diagnostic. Files with several constant
float shifts flip between range errors and silent folds across
identical reference runs, so our checker deterministically
range-checks fractional binary counts and notes the instability;
single-construct probes are stable and byte-exact.

## Tests

Twenty-two operator tests pin untyped folding, typed conversion,
division by zero, checked shift counts, bitwise and complement shapes,
exact float folding (including overflow to infinity and NaN payloads),
cross-domain comparison, enum domains, unary shapes, boolean logic,
bad shapes, the four boolean-routing partitions, string concatenation
and comparison, string remainder/bitwise/logical routing, and string
unary/shift shapes.
