# Field offsets (`offset_of`, `offset_of_by_string`)

Reference: `dev-2026-10-nightly:84bc3fc`, measured on Windows/amd64.
Thor CLI is file-mode only; the target description comes from
the injected host words.

## Measured signatures

- `offset_of(S, x)` over a struct type `S` and a field name
  answers a typed `uintptr` constant: the byte offset. `using`
  promotion resolves with cumulative offsets.
- `offset_of(s.x)` over a struct value field selection answers
  the same way, dereferencing a single pointer silently.
- `offset_of_by_string(S, "x")` over a struct type and a
  constant non-empty string answers the same way.
- Shadowing file-level declarations win; calls through them check
  as ordinary calls. Bare `offset_of` values stay with the
  procedure-values box.
- Only nominal `uintptr` converts to and from pointers, in both
  directions, with the conversion guidance note naming the
  required spelling.

## Shapes (all reference-measured)

- `offset_of` takes one or two arguments, `offset_of_by_string`
  exactly two. Zero arguments report the missing shape at the
  closing parenthesis point; any other `offset_of` count reports
  the either-or shape at the first argument span.
  `offset_of_by_string` uses the standard too-few/too-many
  shapes at the point.
- A lone named argument reports the field-value shape at the
  whole call; each post-named positional reports the mixture
  shape at its own span, all without evaluating; mixture preempts
  result-use.
- The first argument must be a type: identifiers (including
  named constants) and nil report used-as-a-type, every other
  value reports is-not-a-type, both at the stripped span, while
  parenthesized non-types additionally report the expected shape
  at the outer span. Composite type constructors resolve
  directly. Void calls report the void-use shape and
  multi-result calls the N-valued shape at the stripped span.
- One-argument calls must select a single field: anything else
  reports invalid-expression at the argument span (stripped
  spelling), chains report chained with the raw spelling, and
  type bases report not-an-expression at the base span. `nil`
  bases report the missing shape with the `untyped nil` domain.
- Field arguments must be identifiers (`offset_of`) or constant
  non-empty strings (`offset_of_by_string`), else the expected
  shape at the argument span; void and multi-result string
  arguments gate first.
- Single-pointer crossings report the embedded shape naming the
  pointer; anything unresolvable reports the missing shape naming
  the type (aliases resolved, distinct and pointers kept),
  located at the type argument (or the whole selector).
  Struct lookups suggest close direct fields.
- Bare statement (including parenthesized and deferred) uses
  report result-use at the call span; every other position
  takes the value.

## Implementation

Hidden dispatch after the lookup miss (shadowing wins) with
per-argument shape checks, then evaluation with void and
multi-result gates at stripped spans. Composite type
constructors resolve through the shared type entry; everything
else evaluates as a value. `struct_field_location` walks direct
members then `using` carriers with cumulative offsets, flagging
pointer crossings. Missing fields suggest direct members within
case-insensitive edit distance two, closest first. Resolved
offsets mint typed `uintptr` constants; a `query_builtin` name
rides the value so bare uses report result-use. `uintptr`
stores the reserved width bit so structural identity keeps it
distinct from `uint`; widths, layouts, casts, conversions, and
renderers resolve it to the target pointer width and name it
accordingly. Only `uintptr` converts with pointers, with the
reference guidance notes. `SEM013` query shapes (including the
pointer-cast failures), `SEM032` result-use.

## Deltas (owning boxes)

- Bare `offset_of` values, `type_info_of` (needs the reflection
  box), unlayoutable member types (slices/maps/strings as
  struct members keep the unchecked path, shared with
  `size_of`), and generic-body instantiation stay with their
  owning boxes.
- Suggestion order for several close fields follows an
  internal reference order this port does not reproduce;
  single-suggestion cases match exactly.
- Selector-base and by-string gates quote the stripped span by
  analogy with the measured type-argument gate.
- Spread arguments keep the unchecked path; `using` ambiguity
  and bit-field layout stay with the aggregate box.
