# Math builtins (`min`, `max`, `clamp`, `abs`)

Reference: `dev-2026-10-nightly:84bc3fc`, measured on Windows/amd64.
Thor CLI is file-mode only.

## Measured shapes

- `min`/`max` take two or more arguments; `clamp` takes exactly
  three; `abs` takes exactly one. Zero-argument `min`/`max`
  report `Too few arguments for 'min', expected 1, got 0` at the
  closing parenthesis byte; one-argument `min`/`max` report `Too
  few arguments for 'min', two or more are required` at the whole
  call. `clamp`/`abs` count mismatches point at the closing
  parenthesis byte (`expected 3` / `expected 1`).
- A lone named argument reports `'field = value' calling is not
  allowed on built-in procedures` at the whole call without
  evaluating, for any argument count. Mixing named and positional
  arguments reports at each mixing argument without evaluating;
  mixed shapes preempt arity.
- Evaluation stops at the first failed argument; the ordered
  check still runs over evaluated operands. Failed operands report
  `invalid type` when no domain stands (always the first
  operand) and stay silent once a domain stands; any failure
  poisons and suppresses folding and conversion.
- Orderedness (`min`/`max`: ordered numeric; `clamp`: ordered
  numeric or string) reports `Expected an ordered numeric [or
  string ]type to '<name>', got '<domain>'` at the whole call,
  except `max`, which reports later operands at their own span.
  Distinct types unwrap to their base; enums order by value.
- All-constant calls fold to the winning operand with the call
  spelling: ties take the second operand, incomparable kinds keep
  the `min` second and the `max` first, and `clamp(v, lo, hi)`
  folds as `min(max(v, lo), hi)`. No conversion runs on this path
  (out-of-domain constants still fold).
- Otherwise the first typed domain wins: typed outsiders report
  `Mismatched types to '<name>', '<domain>' vs '<offender>'` at
  the previous argument span, and untyped rest converts toward the
  domain through binary unification (conversion failures keep the
  binary wording at the argument span; untyped strings toward
  string domains conclude). Untyped zero toward an enum goal
  carries the ` - Did you want 'nil'?` suggestion, shared with
  binary position.
- `abs` folds constants to their magnitude with the call spelling
  (typed integers enforce representability with the bound note)
  and answers the operand type otherwise; non-numeric operands
  report `Expected a numeric type to 'abs', got '<domain>'` at the
  whole call.

## Gaps

- Complex operands need the complex-type box (types do not exist
  in the table yet); they report the numeric shape today.
- The `type_of`-style declaration-value cascade and the
  procedure-argument `Cannot assign` conversion wording are owned
  by the declaration and conversion boxes.
