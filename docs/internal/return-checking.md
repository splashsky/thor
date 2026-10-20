# Return checking

Reference: `odin` dev-2026-10-nightly:84bc3fc. Probes live outside the
repo under `/tmp/refstmt/r1`–`/tmp/refstmt/r5`.

`src/semantic/stmt.odin` checks return statements (`check_return`)
against the procedure's result types in order. Return violations
report `SEM018`. The void-call-as-value rule belongs with expression
checking and stays open.

## Arity

Bare returns fill named results and nothing else: with unnamed
results they report `Expected 1 return values, got 0.`, always with
the plural. Values in a void procedure report once at the first
value (`No return values expected.`). Any other count mismatch
reports once at the statement without checking pairs
(`Expected 1 return values, got 2.`), except a single value, which
names its domain (`Expected 2 return values, got 1 (untyped
integer).`, `got 1 (i32)` for typed values). Multi-valued calls
expand before counting, so `return two()` for three results reports
plain `got 2`. Shared declarations expand before counting too: `->
(a, b: int)` binds two results, so `return a, b` and `_, _ = foo()`
check clean while `return 1` reports `Expected 2 return values, got
1 (untyped integer)`. The procedure type records one symbol per name
for the same reason, so calls answer both results.

## Conversion

Matched values convert pairwise with the call slice's shared rules:
untyped overflow fails with the numeric shape, fractional rationals
truncate with the `got` shape, whole rationals convert silently,
other untyped mismatches take the same `got` shape, enum goals and
untyped bools toward integer goals take the legacy shape, and typed
values must match
(`Cannot assign value 'five' of type 'i32' to 'f64' in return
statement`). Each failing position reports at its own value span,
so one return can carry several diagnostics.

## Deliberate diagnostic deltas

Severity, location, failure partitions, and wording match the
reference in every probed case. Values render with the driver
spelling quoted first and the fold after `got`. Whether results are
named arrives as one flag because the parser rejects mixed named and
unnamed results outright. Suggestion second lines are not emitted.

## Tests

Seven return tests pin matching results with bare forms, unnamed
bare returns, void values, per-position conversion, enum mismatches,
bools toward integer goals with the legacy shape, and arity with the
single-value tail.
