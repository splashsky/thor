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

## Aggregates and procedures

Structs and unions build over a member scope whose field symbols reuse
the scope machinery: names, duplicates (`SEM001` covers clashing fields
for free), and lookup all work unchanged. The type ID exists before its
fields are appended, so a field can point back through a pointer with no
forward reference; nominal recursion through type-name symbols resolves
at checking time. Procedure types carry parameter and result scopes plus
an opaquely recorded convention (empty means unspecified; valid spellings
are checking policy). Aggregates and signatures compare nominally — two
separately declared identical structs are incompatible, as the reference
probe above shows — while aliases into them stay transparent.

## Open gaps

Enums and bit sets need value and width policy and come with constants
and aggregate checking. Convention spellings, assignability beyond
identity, and anonymous structural equivalence are checking-time rules.
