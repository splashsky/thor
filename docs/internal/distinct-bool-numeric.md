# Distinct boolean numeric operands

Untyped numeric operands converted toward a distinct boolean in arithmetic and
comparison expressions report the nominal goal, folded numeric value, and the
`false` suggestion for zero. Untyped booleans and unrelated nominal goals
retain their previous paths. A 384-case isolated audit matched 228 versus 78
before; a separate 432-case audit matched 326 versus 286. Neither lost a prior
match. The reference was `dev-2026-10-nightly:84bc3fc`, SHA-256
`19E23DBE5153CBB317E3EFDAC1A43951A524E775AC9054DCB937FEC48B8F2D5B`.

Logical conversions of untyped numeric operands toward distinct booleans use
the same nominal and folded diagnostic shape. A 384-case isolated audit
matched 288 versus 228 before; a 432-case guard matched 342 versus 326.
Neither lost a prior match. Other distinct-boolean logical forms retain
separate checking obligations.
