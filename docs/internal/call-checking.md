# Call checking

Reference: `odin` dev-2026-10-nightly:84bc3fc. Probes live outside the
repo under `/tmp/refcall`–`/tmp/refcall9`, `/tmp/refgroup`–`/tmp/refgroup6`,
`/tmp/refconv`–`/tmp/refconv4`, and `/tmp/refconv3`–`/tmp/refconv5`
(value-shape quadrichotomy and tail sites, shared with the other
value-position slices), plus `/tmp/refgrp` (thirty-one procedure-group
probes: ambiguous and no-match multi-line shapes, the bool/integer
closeness ranking, elimination, bullets, spans, and rendering).

`src/semantic/call.odin` checks direct calls (`check_call`) and
procedure-group calls (`check_call_group`) over resolved procedure
types, parameter symbols, recorded defaults, and group membership.
Call violations report `SEM015`. Successful calls answer the first
result type, or the zero operand for void.

## Argument matching

Positional arguments bind in order and named arguments bind by
parameter name; mixing works (`take(1, b=2)`). A positional
argument may never follow a named one: the reference reports a
single dedicated diagnostic at the first offending positional
(`Non-named parameter is not allowed to follow named parameter
i.e. 'field = value' in a procedure call`) and skips every other
argument finding, so the driver pre-scans argument order before
evaluating anything. Extra positionals fail
exactly once naming expected and actual counts (`Too many arguments
for 'add', expected 2 arguments, got 3.`), unknown names fail each
(`No parameter named 'c' for this procedure type.`), duplicates fail
each (`Duplicate parameter 'a' in procedure call.`), and only the
first missing parameter without a default fails (`Parameter 'b' of
type 'i32' is missing in procedure call`). One call can therefore
report several diagnostics in binding order: unknown, duplicate,
missing, then per-argument conversions. Missing trailing parameters
with recorded defaults score without diagnostics.

Indirect callees (selectors, dereferences, parenthesized calls)
evaluate once: a poisoned callee propagates poison without
findings so failed selector callees report exactly once, and a
deferred callee retries through the ordinary protocol instead of
failing silently. `nil` arguments carry an explicit marker so
conversion sees the untyped nil instead of an empty operand;
previously such calls collapsed the check pipeline.

Failed calls keep reference value shapes: an overflow (extra
positionals) answers an undetermined single value, so outer
selectors, indices, operators, and call arguments skip their own
findings while the arity error stands alone, but a conversion-
failed call keeps its result type, so outer checks still run
against it alongside the conversion error. Other binding
failures (missing, unknown, duplicate) keep the result type the
same way: outer unary, binary, index, and call-argument checks
run clean against it, select bases stay silent, and `&` keeps its
taken shape. Void binding failures keep the call shape with void
uses silent while `&` keeps taken and assignments still count;
void conversions keep the void-use finding. The driver classifies
failures silently (`check_call_trial`) to tell overflows apart
from the rest, including void procedures with no result type to
keep. Multi-result binding failures keep their count, so
assignments still mismatch and unary still names the operator.
Nine corpus regressions pin the shapes.

## Conversions and scoring

Typed arguments must equal the parameter type exactly; anything else
fails (`Cannot assign value '5' of type 'i32' to 'f64' in a
procedure argument`). Missing parameters report without a trailing
period (`Parameter 'b' of type 'i32' is missing in procedure
call`). Untyped constants convert with representability
enforced: integers and floats widen within and across domains with
overflow rejected (overflow takes the numeric shape with the violated
bound), fractional rationals fail as truncation quoting the argument
spelling with the fold after `got` (`'3.0 / 2' truncated to 'i32', got
3.0/2`), whole rationals convert silently, other untyped mismatches
take the same `got` shape
(`Cannot convert '"a"' to 'int' from 'untyped string', got "a"`),
booleans and strings pass only into their own domain, and untyped
values fail into enums with the legacy shape quoting the argument
spelling (`Cannot convert untyped value 'C' to 'Color' from 'untyped
integer'`). Untyped bools toward integer goals (aliases resolved,
distinct bindings unwrapped) also take the legacy shape
(`Cannot convert untyped value 'true' to 'i32' from 'untyped bool'`)
and rank as close failures, below hard failures but above silence;
bools toward every other goal take the `got` shape. Scores prefer
exact defaults first, same-domain conversion next, and cross-domain
conversion last, with defaulted parameters penalized; each match
reports its score alongside success.

## Procedure groups

The driver supplies members in declaration order with rendered
signatures, qualified names, declaration sites, and parameter
spellings; nested-group flattening and duplicate-signature
declaration errors are driver responsibilities. A single member
checks directly with its errors surfacing under the group name.
Multiple members trial silently with rollback, eliminate
binding-blocked candidates (arity, name, and missing violations),
and rank survivors by hard failures, then close failures, then
score. Zero survivors and hard-tied survivors fail with the no-match
diagnostic (`No procedures or ambiguous call for procedure group
'mix' that match with the given arguments.`); clean-tied survivors
fail with the ambiguous diagnostic (`Ambiguous procedure group call
'mix' that match with the given arguments`); a unique survivor
rechecks with errors surfacing unless fully clean, answering the
first result type. Duplicate signatures are a declaration error
reported elsewhere, so success ties only arise from genuinely
ambiguous arguments such as `(1, 2)` against `(i32, i64)` and
`(i64, i32)`, and close ties from untyped bools against two integer
kinds. Group diagnostics span the callee name. Continuation lines
travel in diagnostic notes for verbatim structured rendering
(`msgs` arrays join the head line with the notes): the given
argument types in call order (` • untyped integer`, named as
` • q = untyped integer`, `No given arguments` for empty calls,
typed arguments canonical such as ` • i32` or ` • Foo` while `byte`
renders `u8`), then for ambiguous calls one bare-name candidate
line per tied member (`mix_a :: proc(a: i32, b: i64) at
path(3:1)`), and for no-match calls the `Did you mean one of the
following overloads?` line plus one qualified, `at`-aligned
candidate line per member (`main.mix_a :: proc(a: i32)    at
path(3:1)`).

## Deliberate diagnostic deltas

Severity, location, failure partitions, and wording match the
reference in every probed case. Values render with the driver
argument spelling quoted first and the fold after `got`; type
spellings fall back to `the operand type` outside builtins when the
driver omits the parameter spelling. Counts render exactly
(`got 3`), and one irreproducible `got 3` reading against a
two-argument procedure is recorded as reference noise. Suggestion
second lines are not emitted. Closeness ranking covers the probed
table only (untyped bool toward signed, unsigned, machine, and
distinct integer goals); untested pairs such as bools toward enum or
distinct-enum goals rank as hard failures. Hard-count ordering
among several failing survivors is a reasonable extension beyond
the probed ties. Multi-argument failed-call spellings keep source
separators where the reference normalizes them, and multi-result
unary findings span the operator where the reference points at it.

## Tests

Twenty-two call tests pin positional/named matching, arity errors,
unknown and duplicate names, untyped conversion with overflow,
enum and truncation rejection, bool-to-integer legacy rejection,
defaults, multiple diagnostics per call, non-procedure callees,
best-overload resolution with result types, ambiguous multi-line
notes, no-match multi-line notes with alignment, empty and named
argument bullets, typed bullets, binding survivor surfacing, close
bool winners and ties, hard ties, distinct-integer bools,
single-member error surfacing, and empty groups. One more pins
overflow collapsing against missing and conversion keeping the
declared result type with the silent trial classification. Seven
driver tests pin the outer shapes: undetermined overflows, silent
missing unary, taken missing addresses, silent missing selects,
checked conversion selects, silent void missing, and void-use
keeping void conversions.
