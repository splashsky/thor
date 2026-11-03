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
