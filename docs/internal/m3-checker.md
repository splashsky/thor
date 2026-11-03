# Checker

## Exact values

The package-private `Exact_Value` stores scalar components separately, including
invalid components inside complex and quaternion values. `exact_number` consumes
a decoded `literal.Number`, a flag indicating a written decimal point, a caller
output buffer, and a scratch allocator. `exact_imaginary` constructs an axis
from an already-decoded scalar, including an invalid scalar. `exact_compare`
compares values without retaining them. `exact_bool`, `exact_string`, and
`exact_rune` construct values from decoded inputs. Strings borrow decoded text;
numeric text borrows the output buffer;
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
`exact_convert` takes an explicit kind, size in bytes, signedness, and byte
order. It checks integer ranges up to 128 bits, preserves the reference's
separate scalar and aggregate float-rounding paths, and reports truncation,
overflow, invalid values, and invalid descriptions. Byte order does not change
the mathematical value. The caller retains the original value and output while
using the converted result.
`exact_format` writes diagnostic spellings into caller output, including quoted
strings and complex components. The caller supplies the string display limit;
the reference minimum is 36 bytes. Opaque compound and procedure spellings are
rendered by the syntax-owning caller.
