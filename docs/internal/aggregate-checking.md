# Aggregate and member checking

Reference: `odin` dev-2026-10-nightly:84bc3fc. Probes live outside the
repo under `/tmp/ag1`–`/tmp/ag12` and `/tmp/err1`–`/tmp/err12`.

## Enums

Values start at 0 and each implicit value is one more than the previous
explicit or implicit value (`5, 6, 10, 11` for `A = 5, B, C = 10, D`).
Negative starts count upward (`-3, -2, -1`) and duplicate values are
accepted (`A = 1, B = 1` prints `1 1`). An untyped enum is backed by the
pointer-sized signed integer: `size_of` is 8 on the 64-bit probe target,
and an empty enum is still 8 wide with `len` 0. A typed enum takes its
declared integer width (`enum u8` is 1 byte).

Every value converts to the base width at declaration time. Overflow
(`enum u8 { A = 300 }`) and non-integral values (`A = 1.5`, rendered by
the reference as the rational `3.0/2`) are conversion errors pointing at
the value expression. Checking therefore reports `SEM004` when
`const_to_integer` fails on a value, keeping the reference's distinction
between truncation and overflow in the detail; the failed value is
skipped and sequencing continues from the last good value, since the
reference aborts the whole declaration and never shows a cascade.
Values persist as
`Enum_Value` rows pairing each `Constant`-kind member symbol with its
integer constant, in declaration order, so later selection can resolve a
value from its symbol without re-deriving the sequence.

## Bit sets

A single-type element must be an enum type: `bit_set[f32]` and
`bit_set[u8]` both fail with "Expected an enum type for a bit_set".
Integer and rune intervals are the other element form
(`bit_set[0 ..< 8]`, `bit_set['a' ..= 'z']`), but enum values are not
valid bounds: "'E_Big' is invalid for an interval expression, expected
an integer or rune". Negative lower bounds are accepted
(`bit_set[-3 ..< 5]` is 1 byte).

Storage is relative to the minimum: the width is max minus min plus one
bit, so `{5, 6, 10, 11}` and `{-3, -2, -1}` each fit in 1 byte. The
default backing is the smallest of 1, 2, 4, or 8 bytes covering widths
up to 64 bits (`0..63` is 8 bytes) and 16 bytes up to 128 bits (`0..64`
and `0..100` are each 16 bytes, aligned 16); wider default ranges fail
with "bit_set range is greater than 128 bits, N bits are required" and
need an explicit backing such as `bit_set[0 ..= 128; [3]u64]`. An
explicit underlying type
must be an integer or an array of integers covering the width, else
"Expected an underlying integer or array of integers for the bit set,
got string" or "bit_set range is greater than 8 bits, 64 bits are
required". These are construction failures (`Invalid_Type`,
`Too_Small`) rather than diagnostics, since the driver maps them to the
type expression span. Range bounds persist as
`Bit_Set_Range` rows (lower and upper integer constants plus an
exclusivity flag); enum bounds derive from `Enum_Value` rows at layout
time, so nothing is recorded twice.

## Array counts

Counts are constant integer expressions: `[2 + 3]` and `[len("hello")]`
are accepted and `[0]` is a valid empty array. A negative count fails
with "Invalid negative array count, -4" and a non-constant count with
"Array count must be a constant integer, got x". `check_array_count`
keeps that split as `SEM008` with `Negative_Count` versus
`Invalid_Value`, and caps counts at 64 bits with `Overflow`. Counts never
flow through host `int` conversion.

## Struct and union layout

Tags are aggregate-level only: per-field `#align` is a syntax error, and
field alignment clamps come from `#min_field_align` /
`#max_field_align` on the aggregate. `#align` must be a power of two
(`0` and `3` fail alike) and conflicts with `#packed`. `#raw_union` is a
struct tag that drops the tag field; `union #raw_union` is invalid, as is
`#soa` ("Invalid struct tag '#soa'"), so SIMD/SOA storage stays open.

Measured on the 64-bit probe target, with `{u8, u32, u8}` as the running
example:

| Form | Size | Align | Rule |
| --- | --- | --- | --- |
| Plain struct | 12 | 4 | Offsets round each field up to its effective align; size rounds the end up to the struct align. |
| `#packed` | 6 | 1 | Every align is 1; no padding. |
| `#align(16)` | 16 | 16 | Explicit align replaces the natural maximum. |
| `#min_field_align(2) #max_field_align(4)` on `{u8, u32, u64}` | 16 | 4 | Each field align clamps into `[min, max]`. |
| Empty struct | 0 | 1 | No fields, no padding. |
| `#raw_union {u32, f64}` | 8 | 8 | Payload maximum, no tag. |
| Tagged union | payload + tag | payload align | Tag follows the payload at its own align; union align ignores the tag. |
| Empty union | 0 | 1 | No variants, no tag. |

The tag width is the smallest of 1, 2, 4, or 8 bytes covering variant
count plus one for `nil`: 255 variants of `u8` payload measure `2 1`
while 256 measure `4 1`, and the align stays 1 in both. `#no_nil` keeps
the tag (16 bytes for `{u32, f64}`, same as the plain union).
`#shared_nil` also measures 16 there and is layout-neutral; it only
requires every variant to accept `nil`, which checking models as
pointer-kind variants for now. Union variants are bare types with no
names, so each variant records as a blank member symbol — blanks never
collide — and duplicate detection compares canonical structure:
identical `u8` variants fail with "Duplicate variant type 'u8'" while two
separately declared structs with the same shape coexist, matching the
nominal aggregate rule in `type-identity.md`. That reports `SEM005`.

## Layout input

Field offsets and extents compute on demand from artifact content plus
an explicit `Primitive_Extents` table (per-width integer, float,
boolean, and pointer-sized size/align pairs in bytes) and the target
description for pointer-sized widths. Unmapped primitives fail layout
instead of falling back to host values, so tests inject both host-like
and foreign tables. Tag policy persists in one `Aggregate_Policy` row per
struct or union; combinational validation runs once at attach time: `SEM006` for
non-pointer `#shared_nil` variants (checked both when variants arrive
under a policy and when a policy arrives over variants) and `SEM007`
for misplaced tags, `packed` with `align`, non-power-of-two aligns, and
inverted min/max clamps. Array counts report `SEM008`, keeping the
reference's negative-versus-shape split. Pure queries answer size,
align, field offsets, and tag offsets thereafter. Nominal recursion terminates because only pointers
cross back edges and their extent is fixed.

## Bit-set literals

Range-form bit-set types resolve literal integer bounds to bound
constants (named bounds stay unchecked like sized arrays with
non-literal counts); enum forms resolve the domain as before.
Range bounds render inclusive (`bit_set[0..=2]`, backing appended).
Literal entries check toward the element type (`int` for range
sets): typed values must match exactly
(`Cannot assign value 'n' of type 'u8' to 'int' in a bit_set
literal.`), untyped values convert through the shared composite
entry, and integer constants over range sets must sit inside the
recorded bounds
(`Bit field value out of bounds, 5 (5) not in the range 0 .. 2.`);
keyed entries, range entries quoting the operator
(`Unknown operator '..<'`, operands evaluated first), void and
multi-result calls (single-value shapes), and `nil` report at
their own spans while duplicates stay clean. Clean literals
answer the head type and failed ones poison. One render test,
one entry test with keyed/range/nil shapes, and seven corpus
regressions pin bounds, entries, and clean literals. Implicit
enum members need goal-directed selector resolution from the
select box; direct composite literals in for-headers need
for-header composite parsing from the parser box.
