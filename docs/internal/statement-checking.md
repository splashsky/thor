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

## Loop and switch coverage

Empty case bodies check normally: absent `Case_Body` children walk
as empty instead of aborting the clause, so case conversion and
exhaustiveness still report. Type-switch clauses take exactly one
binding name before `in` (blanks count), reported zero-width at the
operator (`Expected 1 name before 'in'.`). `for` post statements
must be simple: declarations report
(`'for' statement post statement must be a simple statement.`)
while assignments and calls keep their paths.

A lone binding whose type matches the membership-test operand
(map keys, bit-set elements with `int` for range sets) reports the
shadowing shape with the membership note
(`'x' shadows a previous declaration which might be ambiguous with
'for (x in m)'.`); mismatched types, constants, and all other
iterables shadow silently, and inline/unroll loops never report.
Unresolved labeled branches still diverge, so later statements
report unreachable exactly like resolved ones.

Bit sets iterate element values (`int` for range sets) behind
aliases, distinct bindings, and one pointer dereference, with at
most one binding further names reported at the second name and
left undeclared (`Expected a maximum of 1 identifier, got 2.`,
singular for one). Bare types never iterate (only enums iterate
through the normal entry), reporting the type-shape at the input
(`Cannot iterate over the type 'int'.`) and aborting; header
diagnostics strip parentheses for spans and spellings. `#unroll`
inputs restrict to arrays, strings, and enums (multi-result calls
take the single-value shape instead of splatting): rejected inputs
report at the input
(`Cannot iterate over 'm' of type 'map[int]int' in an '#unroll
for' statement.`), then `for`-valid inputs continue so names
declare and bodies walk, while invalid ones skip the body.

## Optional-result exits

`or_else`, `or_return`, `or_break`, and `or_continue` validate
two-result calls with boolean (or, for `or_else`, nilable) last
results, quoting the last type on rejection. `or_return` needs
enclosing results (named when several) with the end value
converting to the single result, and never runs inside a defer;
unlabeled `or_break`/`or_continue` need an enclosing non-inline
loop (or switch for `or_break`) with `or_continue` refusing
switch labels, and neither runs inside a defer. Statement-position
`or_else` with a diverging void fallback stays clean while other
valued forms report unused; lone boolean/pointer operands take the
statement form. An unresolvable `panic()` fallback bridges as
diverging until builtins resolve it. Optional-exit violations
report `SEM034`; these forms never diverge the walk. The driver
mirrors loop/switch/defer/inline depths with the result snapshot
per procedure for containment.

## Open deltas

Three-or-more-valued `or_else` operands, file-scope context calls,
missing-return cascades after other errors, composite literals as
iteration inputs (the parser drops element lists in for-headers),
implicit enum members in composites, the int-to-enum nil-suggestion
note, and `not_in` headers stay with their owning boxes.
