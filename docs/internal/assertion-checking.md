# Assertion builtins (`assert`, `panic`, `unreachable`)

Reference: `dev-2026-10-nightly:84bc3fc`, measured on Windows/amd64.
Thor CLI is file-mode only; imports do not resolve, so no file-mode
expression can carry `runtime.Source_Code_Location`.

## Measured signatures

- `assert(condition: bool, message: string = <default>, loc: Source_Code_Location = #caller_location)` — never diverges.
- `panic(message: string, loc: Source_Code_Location = #caller_location)` — diverges.
- `unreachable()` — diverges; any arguments report result-use plus arity.

Parameter names are `condition`, `message`, `loc` (not `location`).
Shadowing file-level declarations win; calls through them check as
ordinary calls. Bare `panic`/`assert` procedure values and bare
`unreachable` stay with the procedure-values box.

## Shapes (all reference-measured)

- Missing required parameter at the whole call; e.g.
  `Parameter 'condition' of type 'bool' is missing in procedure call`.
- Too many: `assert` renders `expected 1..=3 arguments`,
  `panic` renders `expected 1..=2 arguments`, both at the whole
  call; `unreachable` renders bare `expected 0, got N` at the
  closing-paren point. Overflow reports before argument
  evaluation (except `unreachable`, which never evaluates), and
  conversions are skipped on overflow.
- Positional after named reports the mixture shape without
  evaluating anything and preempts every other shape.
- Unknown/duplicate parameter and conversion findings match the
  ordinary call shapes, including fanned-out multi-result
  arguments; fanned overflow reports the range shape.
- Value positions take the no-value shape with the full call
  spelling; clean `panic`/`unreachable` bare statements diverge
  (`Diverge` completion, `SEM026` diverging-call message) while
  errored calls and `assert` never diverge. `defer` never diverges.
- `or_else` fallbacks check through the builtins (the old
  universe-`panic` bridge is gone): erroneous `panic()` reports
  missing; clean diverging fallbacks answer the first result type
  in value positions; pair-operand statement and `defer` forms
  report unused even when the fallback diverges, while lone
  boolean/pointer operands conclude quietly.

## Implementation

Hidden `odin`-convention procedure types minted once per check
state (boolean/string goals from the semantic vocabulary, empty
struct goal with explicit `Source_Code_Location` goal spelling,
recorded defaults for optional parameters), checked through
`semantic.check_call`; divergence rides a `Check_Value` flag read
only by the bare-statement entry. `SEM015` call shapes,
`SEM026` diverging-call reachability, `SEM032` unreachable
result-use.

## Deltas (owning boxes)

- `nil` call arguments stay silent (shared call-conversion gap;
  also affects ordinary calls).
- Rune literals name `untyped integer` with the source spelling
  (shared conversion gap; also affects ordinary calls).
- Explicit `#caller_location` misuse is unchecked (shared
  directive gap; also affects ordinary calls).
- Bare `assert`/`panic`/`unreachable` values, ordinary void
  `or_else` fallbacks, single-bool-call statement-form
  classification, and lone-bool value-fallback reporting stay
  with their owning boxes.
- Spread arguments keep the unchecked path.
