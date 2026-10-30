# Distinct boolean logical operands

Logical conjunction and disjunction between a distinct boolean and an untyped
boolean retain the distinct result type and fold constant operands. A 192-case
isolated audit matched 144 versus 96 before; a 384-case guard matched 348 versus
324. Neither lost a prior match. The reference was `dev-2026-10-nightly:84bc3fc`,
SHA-256 `19E23DBE5153CBB317E3EFDAC1A43951A524E775AC9054DCB937FEC48B8F2D5B`.
