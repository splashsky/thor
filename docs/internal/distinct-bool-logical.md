# Distinct boolean logical operands

Logical conjunction and disjunction between a distinct boolean and an untyped
boolean retain the distinct result type and fold constant operands. A 192-case
isolated audit matched 144 versus 96 before; a 384-case guard matched 348 versus
324. Neither lost a prior match. The reference was `dev-2026-10-nightly:84bc3fc`,
SHA-256 `19E23DBE5153CBB317E3EFDAC1A43951A524E775AC9054DCB937FEC48B8F2D5B`.

Typed boolean operands through distinct wrappers also participate in logical
operations, including mixed widths and nominal types. The first fixed typed
operand supplies the result type. A 224-case isolated typed-operator audit
matched 192 versus 144 before; a 104-case result-type and positive-assertion
audit matched all cases versus 4 before. A semantic truth-table test verifies
constant results directly. A 384-case operator guard retained
all 348 previous matches. None lost a prior match.

Mixed distinct-boolean and typed integer, float, or string logical operands
report a type mismatch at the operator point. A 48-case isolated typed outsider
audit matched 12 versus none before; a 224-case operator audit matched 200
versus 192, and a 104-case result-type guard retained all prior matches. None
lost a prior match. Other typed outsider categories retain separate obligations.
