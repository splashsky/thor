# Reflection queries (`type_info_of`)

Reference: `dev-2026-10-nightly:84bc3fc`, measured on Windows/amd64.
Thor CLI is file-mode only; the target description comes from
the injected host words.

## Measured signatures

- `type_info_of(T)` over a type answers a `^Type_Info` runtime
  value naming the runtime type information. Typeid values
  (including `typeid_of` calls and stored typeids) answer the
  same way.
- `Type_Info` is not a user-visible name; only diagnostics
  render it. Member access and reflection metadata stay with
  the reflection box.
- Shadowing file-level declarations win; calls through them check
  as ordinary calls. The answer is a runtime value, never a
  compile-time constant.

## Shapes (all reference-measured)

- A single positional argument; arities other than one report
  at the closing parenthesis point, and named shapes never
  evaluate.
- A lone named argument reports the field-value shape at the
  whole call; each post-named positional reports the mixture
  shape at its own span. A named argument mixed with positionals
  reports once at the named argument.
- Void calls report the void-use shape and multi-result calls
  the N-valued shape at the argument, both before any
  result-use finding.
- Bare statement (including parenthesized and deferred) uses
  report result-use at the call span; every other position
  takes the value.
- Types and typeid values answer; anything else (values, nil,
  untyped constants, `any`) reports the expected shape at the
  argument span.

## Implementation

Hidden dispatch after the lookup miss (shadowing wins) with
per-argument shape checks, then a single evaluation gated for
void and multi-result calls. The answer mints one hidden empty
struct spelling `Type_Info` per compilation (cached in the
check state, nested so user lookup never sees it) and answers
a pointer to it; diagnostics render `^Type_Info` through the
nominal renderer. `SEM013` query shapes, `SEM032` result-use.

## Deltas (owning boxes)

- `Type_Info` member access, reflection metadata, and the
  runtime type-information representation stay with the
  reflection box (Thor answers an opaque empty struct).
- Untyped-to-`any` conversions, bare `type_info_of` values,
  spread arguments, and generic bodies stay with their owning
  boxes.
