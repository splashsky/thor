# Call checking

Reference: `odin` dev-2026-10-nightly:84bc3fc. Probes live outside the
repo under `/tmp/refcall`–`/tmp/refcall9`, `/tmp/refgroup`–`/tmp/refgroup6`,
and `/tmp/refconv`–`/tmp/refconv4`.

`src/semantic/call.odin` checks direct calls (`check_call`) and
procedure-group calls (`check_call_group`) over resolved procedure
types, parameter symbols, recorded defaults, and group membership.
Call violations report `SEM015`. Successful calls answer the first
result type, or the zero operand for void.

## Argument matching

Positional arguments bind in order and named arguments bind by
parameter name; mixing works (`take(1, b=2)`). Extra positionals fail
exactly once naming expected and actual counts (`Too many arguments
for 'add', expected 2 arguments, got 3.`), unknown names fail each
(`No parameter named 'c' for this procedure type.`), duplicates fail
each (`Duplicate parameter 'a' in procedure call.`), and only the
first missing parameter without a default fails (`Parameter 'b' of
type 'i32' is missing in procedure call`). One call can therefore
report several diagnostics in binding order: unknown, duplicate,
missing, then per-argument conversions. Missing trailing parameters
with recorded defaults score without diagnostics.

## Conversions and scoring

Typed arguments must equal the parameter type exactly; anything else
fails (`Cannot assign value '5' of type 'i32' to 'f64' in a
procedure argument.`). Missing parameters report without a trailing
period (`Parameter 'b' of type 'i32' is missing in procedure
call`). Untyped constants convert with representability
enforced: integers and floats widen within and across domains with
overflow rejected, rationals fail as truncation (`'3.0/2' truncated
to 'i32'.`), booleans and strings pass only into their own domain,
and untyped values never convert into enums. Scores prefer exact
defaults first, same-domain conversion next, and cross-domain
conversion last, with defaulted parameters penalized; each match
reports its score alongside success.

## Procedure groups

Group members flatten in declaration order with nested groups
recursed to a depth cap. A single member checks directly with its
errors surfacing under the group name. Multiple members trial
silently: each trial rolls diagnostics back by counter, and the
unique lowest score wins without a second pass. Zero winners and
tied winners fail alike (`No procedures or ambiguous call for
procedure group 'mix' that match with the given arguments.`).
Duplicate signatures are a declaration error reported elsewhere, so
ties only arise from genuinely ambiguous arguments such as `(1, 2)`
against `(i32, i64)` and `(i64, i32)`.

## Deliberate diagnostic deltas

Severity, location, and failure partitions match the reference in
every probed case. Values render canonically rather than quoting
call-site source (`'five'` arrives as `'5'`), rational truncation
renders in decimal form (`'3.0/2'`), non-constant values render as
the bare word value, and type spellings fall back to `the operand
type` outside builtins (enums included). Counts render exactly
(`got 3`), and one irreproducible `got 3` reading against a
two-argument procedure is recorded as reference noise.

## Tests

Twelve call tests pin positional/named matching, arity errors,
unknown and duplicate names, untyped conversion with overflow,
enum and truncation rejection, defaults, multiple diagnostics per
call, non-procedure callees, best-overload resolution with result
types, ambiguity, single-member error surfacing, and empty groups.
