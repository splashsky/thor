# Exact constants and conversions

`src/semantic/constant.odin` evaluates compile-time constants exactly over
canonical text: arbitrary-precision integers and normalized rationals.
Every rule below comes from reference probes against
`dev-2026-10-nightly:84bc3fc`; the reference message is quoted for each
failure.

## Reference rule table

| Case | Reference result |
|---|---|
| `1 << 200` as an untyped constant | Accepted with all 201 digits exact; only conversion can fail |
| `x :: 300` then `y: u8 = x` | `Cannot convert numeric value '300' from 'x' to 'u8' from 'untyped integer'` |
| `x :: 1 / 0` | `Invalid declaration value '1 / 0'` |
| `x: int = 3.9` | `'3.9' truncated to 'int', got 39.0/10` (exact rational rendering) |
| `0.1 + 0.2 == 0.3` in `#assert` | Holds (decimal, not binary, exactness) |
| `7 / 2` in const context | The integer 3 (truncated, stays integer) |
| `7.5 / 2` | The rational 15/4 (mixed arithmetic promotes) |
| `7.5 % 2` | `Invalid declaration value '7.5 % 2'` (remainder needs integers) |
| `-17 / 5`, `-17 % 5`, `-17 %% 5` | `-3`, `-2`, `3` (truncated quo/rem, floored mod) |
| `-8 >> 1` | `-4` (arithmetic shift) |
| `1 << -1` | `Invalid declaration value '1 << -1'` |
| `16777217` to `f32` | `16777216` (round-to-nearest-even) |
| `1e400` to `f64` | Conversion error naming the expanded integer (never infinity) |
| `1e-400` to `f64` | Accepted as zero; `1e-320` survives (subnormals preserved) |
| Identical named structs `S1`, `S2` | `Cannot assign value 'v1' of type 'S1' to 'S2'` (nominal; recorded for identity) |

Rational rendering follows the observed `{num}.0/{den}` shape, and the
conversion message keeps the origin spelling (`from '1e400'`) alongside
the untyped kind.

## Model

The artifact stores canonical text only: integers as `-?[0-9]+` without
leading zeros, rationals as `num/den` with a positive denominator above
one, floats as bit patterns with widths. `big` values live in explicit
scratch allocators for one call and never escape; `big` is a carrier,
never policy. Creation composes literal digit values (never re-lexing)
through the driver: integer parts from base and digits, rationals from
`C × 10^(E−F)` with gcd normalization. Positive decimal exponents stay
integers.

Arithmetic keeps the reference's split: add/sub/mul/div promote and
normalize, quo truncates toward zero, rem takes the dividend's sign, mod
floors, and shifts are arithmetic with fitting non-negative counts.
Division, remainder, and modulo by zero fail; negative shifts fail;
oversize shifts and unrepresentable magnitudes fail closed instead of
hanging. Comparisons cross-multiply exactly across kinds. Conversions
constrain integers to signed/unsigned widths against the explicit target
(overflow errors, never wraps), report rationals as truncation with the
reference-shaped rendering, and round floats to nearest even with
subnormals. Each output buffer holds one live result. Typed-float
arithmetic beyond conversion folds at checking time.

## Open gaps

Imaginary constants, string/character constants, and constant addresses
are not modeled. Conversion diagnostics (naming origin, value, and target
together) assemble at checking time from the rendering and conversion
primitives here.
