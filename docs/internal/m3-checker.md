# Checker

## Exact values

The package-private `Exact_Value` stores scalar components separately, including
invalid components inside complex and quaternion values. `exact_number` consumes
a decoded `literal.Number`, a flag indicating a written decimal point, a caller
output buffer, and a scratch allocator. `exact_imaginary` constructs an axis
from an already-decoded scalar, including an invalid scalar. `exact_compare`
compares values without retaining them. Numeric text borrows the output buffer;
it must remain live and must not overlap inputs to operations. Scratch allocations
are released before return. These procedures do not emit diagnostics.
`exact_unary` and `exact_binary` fold scalar and boolean operations; their
integer options carry the operand width in bytes, signedness, and the selected
division-by-zero policy. A zero width denotes an untyped integer. Results may
borrow an operand, static text, or the output buffer, so the caller retains
both operands and output until the result is consumed. Negative shifts,
shifts above 1024, zero divisors under the trap policy, invalid operations,
and insufficient output capacity are reported separately through `Error`.
Numeric `+`, `-`, `*`, and `/` also fold complex and Hamilton quaternion
values. Complex division handles the reference's zero components without
applying the scalar integer-division policy.
