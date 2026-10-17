# Procedure-body return completion

Reference: `odin` dev-2026-10-nightly:84bc3fc. Probes live outside the
repo under `/tmp/refbody/b1`–`/tmp/refbody/b8`.

`src/semantic/body.odin` folds a driver-classified control-flow tree
(`check_proc_body`) into one completion predicate (`body_completes`).
Valued procedures with unnamed results must return or diverge on
every path; anything else reports `SEM023` at the closing brace:
`Missing return statement at the end of the procedure 'a'` (no
trailing period). Procedures with no results and procedures whose
results are all named are exempt; mixed named/unnamed results are a
reference syntax error, so the rule never sees them.

## Completion

Sequential bodies complete when any statement completes. `return`
with any arity completes, as do `panic` and calls to no-return
procedures (divergence). `fallthrough` completes in every position:
it transfers into the next case, which decides, and a trailing
`fallthrough` diverges. `break`, `continue`, and ordinary statements
never complete, so `for { break }` still misses. `defer` is
transparent and never completes on its own.

`if` needs an `else` with both sides completing and never folds
constants: `if true { return 1 }` without an `else` still misses.
`when` folds on the driver's constant, since `check_when` already
rejects non-constant conditions upstream: only the taken branch
counts, so `when true { return 1 }` passes while `when false` with no
`else` misses. A folded-unknown `when` (only reachable after an
upstream error) behaves like `if`.

Only unconditional loops inherit their body's completion:
`for { return 1 }` passes, while conditional and range loops never
do, even with returning bodies. Switches need a default clause with
every clause body completing, including the default body itself;
without a default the switch never completes even when every present
case returns. An empty clause body completes nothing.

## Driver contract

The driver classifies every statement (`Body_Kind`) and answers the
folded `when` condition (`Body_When`), the unconditional-loop flag,
and the switch's clause bodies including the default body with a
separate presence flag. Statement trees borrow driver storage for the
call; the checker retains nothing.

## Tests

Four body tests pin falloff with the exact diagnostic, named and
void exemptions, branch and loop folding, switch coverage with
`fallthrough` chains, and `when` folding across known and unknown
conditions.
