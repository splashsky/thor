# Length and capacity queries (`len`, `cap`)

Reference: `dev-2026-10-nightly:84bc3fc`, measured on Windows/amd64.
Thor CLI is file-mode only; the target description comes from
the injected host words.

## Measured signatures

- `len(x)` over strings, slices, arrays, dynamic arrays, and
  maps answers an untyped integer constant when the length is
  statically known (fixed arrays, constant strings) and a typed
  `int` otherwise.
- `cap(x)` over arrays, dynamic arrays, and maps answers the
  same way; strings, slices, and other types report.
- Shadowing file-level declarations win; calls through them check
  as ordinary calls. Bare `len`/`cap` values stay with the
  procedure-values box.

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
- Anything else outside the domain reports at the call span,
  naming the untyped class, the nominal type (aliases resolved),
  or the structural shape, with a `card` hint for bit sets.

## Implementation

Hidden dispatch after the lookup miss (shadowing wins) with
per-argument shape checks, then a single evaluation gated for
void and multi-result calls. Fixed arrays answer their count
and constant strings their decoded byte length; everything else
sized answers a typed integer. Unlayoutable and
non-representable arguments keep the unchecked path. `SEM013`
query shapes, `SEM032` result-use.

## Deltas (owning boxes)

- `offset_of` family (needs field machinery plus `uintptr`
  vocabulary) and `type_info_of` (needs the reflection box)
  stay with their own boxes.
- Bare `len`/`cap` values, ordinary void/multi-result
  fallbacks, single-bool-call statement-form classification,
  and lone-bool value-fallback reporting stay with their
  owning boxes.
- Spread arguments keep the unchecked path; generic bodies
  keep the unchecked path.
