# Selection and index checking

Reference: `odin` dev-2026-10-nightly:84bc3fc. Probes live outside the
repo under `/tmp/refsel`, `/tmp/refsel2`, `/tmp/refidx`–`/tmp/refidx5`,
`/tmp/refhole`, `/tmp/refhole2`, and `/tmp/refswiz`.

`src/semantic/select.odin` checks field selection (`check_select`) and
indexing (`check_index`) over classified operands. Selection reports
`SEM011`, indexing reports `SEM012`.

## Selection

A struct value selects its member-scope fields directly; one pointer
level dereferences automatically (`p.x` on a `^Vec` holds), while a
second level (`pp.x` on `^^Vec`), unions, and every other type report
the missing field. `using` members promote in edge order with direct
members winning (`o.a` finds the embedded field, `o.inner` the field
itself); duplicate promoted names are a declaration error in the
reference, so selection deterministically takes the first edge. The
result type is the field symbol's recorded type; there are no constant
results yet since composite values do not exist.

The `external` flag carries cross-package selection: private fields
stay visible inside their own artifact and hide from outside it, which
is where the Milestone 4 visibility obligation lands once drivers pass
foreign bases. Within one package everything selects normally.

## Indexing

Arrays check constant indices for negativity and against their length,
slices check negativity only, and strings check neither statically:
`s[5]` on `"hello"` passes checking and traps at runtime in the
reference, so our checker accepts it too. Index conversion targets
pointer-sized `int`: untyped integers constrain with conversion
failures on overflow, untyped floats fail as truncation rendered the
reference way (`'3.0/2' truncated to 'int'.`), and untyped booleans and
strings convert by name. Typed integers of any width check as-is with
exact bounds comparison; every other typed index fails as
non-integer (`arr[f]` on an `f32`). Non-constant indices check without
bounds. Pointers dereference for indexing only onto arrays (`pa[0]`
holds, `p[0]` on `^i32` cannot index), matching the reference.

Map keys convert toward the key type when untyped (`m["k"]` holds,
`m[1]` converts toward `string`, `m2["k"]` toward `i32`) and must equal
it when typed, with a dedicated key-mismatch diagnostic. The result is
the value type, and a string index is `u8`.

## Slice expressions

`check_slice` takes optional low and high bounds over the same bases
as indexing, minus maps: arrays, slices, strings, and pointers to
arrays. Missing bounds default outward. Present bounds convert exactly
like indices, including truncation and negativity, with inclusive upper
limits against known array lengths (`arr[0:5]` fails in `0..=3` where
indexing would fail in `0..<3`). Each failing bound reports
independently, so `arr[5:5]` carries two diagnostics the way the
reference does. Constant bounds check order only when both convert:
`arr[2:1]` fails as `Invalid slice indices: [2 > 1].`, while equal
bounds slice empty. Order-error cascades after failed bounds are not
reproduced; checking stops at bound failures instead of substituting
lengths the way the reference's `[3 > 2]` reports do.

Slicing an array or a pointer to one answers a fresh slice of the
element type; slicing a slice or a string keeps the base type.
Constant strings fold bytes in range (`"hello"[1:2]` is `"e"`), while
out-of-range constant slices stay for the runtime trap. Anything else,
including maps, reports `Cannot slice a value of this type.`

## Deliberate diagnostic deltas

Severity, location, and failure partitions match the reference in every
probed case. Wording differs where the reference quotes expression
source text or a full type spelling, which needs a source view and a
type printer the checker does not have yet:

- Missing fields (`'v' of type 'Vec' has no field 'z'`) render as
  `Type has no field 'z'.`
- Bad bases (`Cannot index 'p' of type '^i32'`) render as
  `Cannot index a value of this type.`
- Typed float indices (`Index 'f' must be an integer, got f32`) render
  as `Index must be an integer.`
- Map key clashes (`Cannot assign value 'k' of type 'i32' to 'string'
  in a map index`) render as `Map index key does not match the key
  type.`
- Conversion tails are dropped throughout (`Cannot convert untyped
  value '1' to 'string' from 'untyped integer'.`), the shared framework
  wording.

## Intentional strictness and deferrals

`arr.x` on a `[3]i32` reads element 0 in the reference: arrays take
`x`/`y`/`z`/`w` (and `r`/`g`/`b`/`a` aliases) swizzles bounded by
length, with one letter answering the element type and more answering
a fresh array. Bad letters, out-of-range indices, and non-array bases
report the missing field with the whole selector quoted, exactly like
struct fields. SIMD vectors stay deferred with the vector types;
slices never swizzle. Enum-variant selection (`u.i32`) is a type
assertion, not a field, and likewise waits.
