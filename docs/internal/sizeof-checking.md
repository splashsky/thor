# Type layout queries (`size_of`, `align_of`)

Reference: `dev-2026-10-nightly:84bc3fc`, measured on Windows/amd64.
Thor CLI is file-mode only; the target description comes from the
injected host words.

## Measured signatures

- `size_of(T)` / `size_of(v)` and `align_of(T)` / `align_of(v)`
  answer an untyped integer constant: the target extent of the
  type, or of a typed value's type. Untyped constants default to
  their implicit type (`1` to `int`, `1.5` to `f64`, `'a'` to a
  4-byte rune, `true` to `bool`, `"hi"` to `string`).
- Shadowing file-level declarations win; calls through them check
  as ordinary calls. Bare `size_of` values report the builtin
  procedure shape and stay with the procedure-values box.

## Shapes (all reference-measured)

- A single positional argument only. Arity violations point at
  the closing parenthesis byte (`Too few/many arguments for
  'size_of', expected 1, got N`).
- A lone named argument reports `'field = value' calling is not
  allowed on built-in procedures` at the whole call without
  evaluating. Mixed named and positional arguments report
  `Mixture of 'field = value' and value elements in a builtin
  call is not allowed` at each mixing argument (each post-named
  positional, the first named after positionals), also without
  evaluating; mixed shapes preempt arity.
- Overflow never evaluates its arguments; every other accepted
  shape evaluates exactly one argument for its own findings.
- Bare statement (including parenthesized and deferred forms)
  uses report `'size_of' requires that its results must be
  handled` at the call span (the parenthesis span for wrapped
  calls), even when the argument itself fails; mixture shapes
  preempt it. Assigned and conditioned uses stay silent.
- Unusable arguments (`nil`, non-type non-values) report
  `Expected a type or value for 'size_of'` at the argument span
  instead of crashing (the reference crashes on `size_of(nil)`,
  which never counts as a valid rejection).

## Implementation

Direct fixed-array type operands now resolve through the type resolver before
layout queries. `size_of_array_type_mismatch_reject` pins the resulting
conversion diagnostic; driver tests cover `size_of([3]int)` and
`align_of([3]rawptr)` against the explicit 64-bit target. Array bounds the
resolver cannot establish retain their separate checking obligations.

Hidden dispatch after the lookup miss (shadowing wins), reusing
the shared `type_extent` seam with primitive tables from the
target description (`check_cast_prims`). Results mint an untyped
integer constant; a `query_builtin` name rides the value so bare
uses report result-use while every value position ignores it.
Unlayoutable types and missing tables keep the unchecked path.
`SEM013` query shapes, `SEM032` result-use.

## Deltas (owning boxes)

- `offset_of` family (2-arg and selector forms, field machinery,
  `uintptr` result vocabulary, `offset_of_by_string`) is a
  follow-up box.
- Bare `size_of` values, `typeid_of` result-use/mixture gaps,
  generic-body instantiation (including `size_of` over
  polymorphic types, e.g. `type_directive_generic_element_called`
  stays silent where the reference reports its `#simd`
  instantiation error), declaration cycles (Thor accepts direct
  self-containment the reference rejects), and spread arguments
  stay with their owning boxes.
