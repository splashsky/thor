# Conversions to `any`

Reference: `dev-2026-10-nightly:84bc3fc`, measured on Windows/amd64.
Thor CLI is file-mode only.

## Measured rule

`any` goals take every value at every conversion site:
declarations, assignments, call arguments, returns, parameter
defaults, composite entries, and conversion calls all accept
untyped constants of every class, typed values, and `nil`.
The answers keep their values; conversions to `any` never
fold. `nil` converts into `any` without a value to classify.

Kept strict on purpose:

- Comparisons keep their own shapes: typed-vs-typed is
  incomparable, untyped sides take the binary got-shape, and
  `nil` compares clean.
- Compound assignment keeps operator shapes: untyped values
  convert strictly (got-shape), `nil` and typed outsiders take
  the binary mismatch shape at the operator point, and `any`
  values take the numeric domain error.
- Union variant trials never take untyped values into `any`
  (unions live in the calls box; the interaction stays open).
- Casts from `any` keep the cannot shape; transmutes, slices,
  and layout keep failing for `any`.

## Shapes (all reference-measured)

- `x: any = 1` (and string, float, bool, nil, typed, and named
  values) concludes silently; the value keeps its type and
  constant for downstream checking.
- Downstream uses keep their own findings: `x + 1` reports the
  binary got-shape, `y: int = x` the assign shape naming `any`,
  call arguments the argument-site assign shape, `if x` the
  non-boolean condition, and `x == n` the incomparable shape.
- `any(v)` concludes with the `any` goal; `any(nil)` concludes
  the same way.

## Implementation

`convert_argument` answers `Fits` for `any` goals unless the
caller passes strictness (compound assignment, union variant
trials); the shared declare/assign/call/return/default/
composite paths inherit it. `check_cast` answers the `any` goal
directly (plus `nil` with an empty operand). Compound `any`
goals pre-check in `check_compound_value`: untyped values take
the strict path, `nil` and typed outsiders the binary mismatch
at the operator point, and `any` values the numeric domain
error. Comparisons keep their existing `unify_other` path,
which names `any` in the got-shape itself.

## Deltas (owning boxes)

- Unions containing `any` keep the variant-list rejection where
  the reference names `any` with the untyped head; union
  checking stays with the calls box.
- `nil` conversions to other goals still fail closed at the
  internal failure instead of diagnosing; nil-conversion
  diagnostics stay open.
- Transmute sizing, slices, layout, and member access on `any`
  values stay with their owning boxes.
