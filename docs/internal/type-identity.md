# Semantic type identity and construction

`src/semantic/types.odin` builds the structural core: builtins, aliases,
distinct bindings, pointers, slices, arrays, and maps. Reference probes
against `dev-2026-10-nightly:84bc3fc` pin the identity rules quoted below.
Aggregates and procedure types arrive with member and signature storage.

## Reference rule table

| Case | Reference result |
|---|---|
| `A :: int` then `a: A = 1` | Accepted; the value's type prints as `int` (aliases are transparent) |
| `B :: distinct int` then `b: B = a` | `Cannot assign value 'a' of type 'int' to 'B'` (distinct is opaque) |
| `S :: struct { next: ^S }` | Accepted (nominal recursion through a pointer) |

## Model

Constructors always mint fresh IDs; nothing is interned. Identity has two
layers: `type_identity` resolves transparent alias chains to a canonical
ID, while `types_equal` compares canonical structure, so two separately
built `^int` values are equal but two `distinct int` bindings never are,
even with the same target. Operands must already exist when recorded, so
type-ID cycles are impossible by construction; nominal recursion (like the
struct above) lives one level up through type-name symbols, which checking
resolves once member storage exists.

Integer types carry signedness and a width in bits, with bits 0 meaning
pointer-sized. `integer_width` resolves that against an explicit target
description (`target.Description.pointer_bits`) and never the host; a
zero pointer width is a misconfigured target. Float widths are restricted
to 16, 32, and 64 at construction. Publication re-checks kind ranges,
operand ranges with strict earlier-than ordering, and zeroed unused slots.

## Open gaps

Aggregate types (structs, unions, enums, bit sets, fields, tags) and
procedure types (parameters, results, conventions) need member and
signature storage and come next. Constant values beyond the foundation
seed build on canonical types.
