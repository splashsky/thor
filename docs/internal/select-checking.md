# Selection and index checking

Reference: `odin` dev-2026-10-nightly:84bc3fc. Probes live outside the
repo under `/tmp/refsel`, `/tmp/refsel2`, `/tmp/refsel3`,
`/tmp/refidx`–`/tmp/refidx5`, `/tmp/refhole`, `/tmp/refhole2`,
`/tmp/refswiz`, and `/tmp/refconv3`–`/tmp/refconv11` (value-shape
trichotomy and tail sites).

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
results yet since composite values do not exist. Procedure bases take
the declared-by shape instead (`'S' is not declared by 'p'` at the
whole selector span, `SEM011`), since procedures carry no selectable
fields.

Missing-field findings locate at the base expression with the
driver-rendered domain: nominal types by name (`'s' of type 'S'`),
anonymous structs structurally (`'s' of type 'struct {x: int}'`),
pointers and arrays in reference spelling (`^^S`, `[^]S`,
`[4]f32`). Close direct-field misses suggest up to the reference
shape (`Did you mean?` plus one line per near field,
case-insensitive edit distance at most two over scope members);
pointer bases, empty results, and far misses stay head-only,
matching the reference. `using`-promoted fields are not scope
members, so they never suggest.

The `external` flag carries cross-package selection: private fields
stay visible inside their own artifact and hide from outside it, which
is where the Milestone 4 visibility obligation lands once drivers pass
foreign bases. Within one package everything selects normally.

## Indexing

Arrays check constant indices for negativity and against their length,
slices check negativity only, and strings check neither statically:
`s[5]` on `"hello"` passes checking and traps at runtime in the
reference, so our checker accepts it too. Index conversion targets
pointer-sized `int` with driver-rendered index, base, base-type, and
key spellings. Untyped integers constrain with conversion failures on
overflow (`Cannot convert numeric value '999' from '999' to 'int' ...`
plus the maximum detail), untyped floats fail as truncation quoting
the driver spelling with the fold after `got` (`'3.0 / 2' truncated to
'int', got 3.0/2`), and untyped booleans and strings convert by name
with the same `got` tail (`Cannot convert '"a"' to 'int' from
'untyped string', got "a"`). String folds render with their quotes
(pool text stays unquoted; `quoted_index_folded` adds them), every
other fold echoes verbatim. Out-of-bounds indices carry the fold too
(`Index '5' is out of bounds range 0..<3, got 5`), as do negative
ones (`Index '-1' cannot be a negative value, got -1`). Whole
rationals convert silently with canonical integer folds
(`a[9.0]` fails as `Index '9.0' is out of bounds range 0..<3, got
9`). Typed integers of any width check as-is with exact bounds
comparison; every other typed index fails as non-integer
(`Index 'h' must be an integer, got f32`). Non-constant indices check
without bounds. Pointers dereference
for indexing only onto arrays (`pa[0]` holds, `p[0]` on `^i32` fails
as `Cannot index 'p' of type '^i32'`), matching the reference.

Map keys convert toward the key type when untyped (`m["k"]` holds,
`m[1]` fails toward `string` with the `got` shape, `m2["k"]` toward
`i32`) and must equal it when typed, failing as `Cannot assign value
'i' of type 'i32' to 'string' in a map index`. The result is the value
type, and a string index is `u8`.

## Slice expressions

`check_slice` takes optional low and high bounds over the same bases
as indexing, minus maps: arrays, slices, strings, and pointers to
arrays. Missing bounds default outward. Present bounds carry their own
driver-rendered spellings (falling back to the folded text) and
convert exactly like indices, including truncation and negativity,
with inclusive upper limits against known array lengths (`arr[0:9]`
fails as `Index '9' is out of bounds range 0..=3, got 9` where
indexing would fail in `0..<3`). Each failing bound reports
independently, so `arr[5:5]` carries two diagnostics the way the
reference does. Constant bounds check order only when both convert:
`arr[2:1]` fails as `Invalid slice indices: [2 > 1]`, while equal
bounds slice empty. Order-error cascades after failed bounds are not
reproduced; checking stops at bound failures instead of substituting
lengths the way the reference's `[3 > 2]` reports do.

Slicing an array or a pointer to one answers a fresh slice of the
element type; slicing a slice or a string keeps the base type.
Constant strings fold bytes in range (`"hello"[1:2]` is `"e"`), while
out-of-range constant slices stay for the runtime trap. Anything else,
including maps, reports `Cannot slice 'm' of type 'map[string]int'`.

## Deliberate diagnostic deltas

Severity, location, failure partitions, and wording match the
reference in every probed case. Known deltas that remain:

- Base and type spellings fall back to `the operand type` when the
  driver omits them; drivers always supply them from source via
  rendering, so the fallback only fires in tests.
- Anonymous composite spellings beyond structs (unions, tuples)
  keep the fallback; only structs render structurally so far.
- `using`/embedded struct type members do not resolve yet, so
  `struct{S}` shapes stay unchecked (aggregates box).
- A selector over a call that already failed arity reports the
  field shape plus the arity error where the reference reports
  arity alone (calls box cascade).

## Arrow selectors

Reference: `odin` dev-2026-10-nightly:84bc3fc, probed with
`p->x` (value position), `p->f()` (call callee), undeclared bases,
and missing fields in both positions.

A `->` selector directly under a call callee checks exactly like
`.`: undeclared bases report undeclared, missing fields report the
missing field, and clean calls keep the indirect-call unchecked
path. Every other `->` selector reports `Illegal use of ->
selector shorthand outside of a call` (`SEM011`) at the whole
selector span with a `\tSuggestion: Did you mean 'base.field'?`
note, without evaluating the base or field (so undeclared bases
and missing fields in value position report the arrow shape, not
their own). Parenthesized arrows stay outside a call and report
likewise. Three driver tests pin the value shape (message, note,
span), the clean call callee, and the missing-field call callee;
two corpus regressions pin reference exit agreement
(`arrow_selector_outside_call_reject`,
`arrow_selector_call_accept`).

## Intentional strictness and deferrals

`arr.x` on a `[3]i32` reads element 0 in the reference: arrays take
`x`/`y`/`z`/`w` (and `r`/`g`/`b`/`a` aliases) swizzles bounded by
length, with one letter answering the element type and more answering
a fresh array. Bad letters, out-of-range indices, and non-array bases
report the missing field with the whole selector quoted, exactly like
struct fields. SIMD vectors stay deferred with the vector types;
slices never swizzle. Enum-variant selection (`u.i32`) is a type
assertion, not a field, and likewise waits.
