# Conditions and loops

Reference: `odin` dev-2026-10-nightly:84bc3fc. Probes live outside the
repo under `/tmp/refstmt/i1`–`/tmp/refstmt/i2` and
`/tmp/refstmt/l1`–`/tmp/refstmt/l7`.

`src/semantic/stmt.odin` checks `if` and `when` conditions
(`check_if`, `check_when`) and `for` headers (`check_for_in`,
`check_for_cond`). Condition violations report `SEM019` and loop
violations `SEM020`. Ranges have no expression representation yet,
and the void-call-as-value rule belongs with expression checking.

## Conditions

`if` needs any boolean value, constant or not
(`Non-boolean condition in 'if' statement.`). `when` needs a
constant boolean: constantness reports first
(`Non-constant condition in 'when' statement.`), then the domain
(`Non-boolean condition in 'when' statement.`). Runtime locals are
invisible to `when` at lookup, so only constants and constant
expressions ever arrive.

## For headers

`for x in E` iterates arrays, slices, strings, and maps behind one
pointer dereference; anything else reports
(`Cannot iterate over '5' of type 'untyped integer'.`). One or two
loop variables bind value and index types, or key and value types
for maps; three or more report first
(`Expected a maximum of 2 identifiers, got 3.`), then iterability
still checks. Strings yield `rune` (a distinct integer) with an
`int` index. Condition loops (`for x > 0`) take any boolean
(`Non-boolean condition in 'for' statement.`).

## Deliberate diagnostic deltas

Severity, location, and failure partitions match the reference in
every probed case. Values render canonically rather than quoting
source, with bare runtime values, and the `rune` spelling falls back
to `the operand type` outside builtins. Range iteration waits on a
range representation; whole-valued float concerns from the
declaration slice apply unchanged.

## Tests

Six statement tests pin boolean conditions, constant-boolean `when`
conditions, array iteration with pointers, map and string iteration
with `rune`, bad headers with ordered diagnostics, and `for`
conditions.

## Switches

Valued switches convert untyped cases toward the operand type with
the call slice's shared rules (`got` shape, numeric shape, legacy
shape for enum goals and untyped bools toward integer goals) and
require identical types from typed cases
(`Cannot compare expression. Mismatched types 'string' and 'int'.`).
Untyped operands infer their default type first. Tagless switches
convert untyped cases toward boolean and leave typed cases
unchecked. Constant cases compare for duplicates by value category
and canonical text (`Duplicate case 'one'.` with the first case as a
label); non-constant cases never collide. Branches check placement
from nesting flags: `break` needs a loop or case, `continue` a loop,
and `fallthrough` the end of a case block. Labeled branches stay
with name lookup. Switch and branch violations report `SEM021`.

## Switch tests

Seven switch tests pin case conversion with mismatch, enum cases,
duplicates with labels, tagless quirks, untyped operands, bool cases
toward integer goals with the legacy shape, and branch placement.

## Defers

Anything but a bare value expression may defer: calls, assignments,
compounds, and control statements all pass, while a bare value
reports (`Expression is not used: '1 + 1'.`). Bare values are fine
as ordinary statements, so the rule is defer-specific; `defer`
of a `return` is syntax. The diagnostic quotes the driver-rendered
spelling. Defer violations report `SEM022`. One defer test pins
both sides.
