# Polymorphism checking

Reference: `odin` dev-2026-10-nightly:84bc3fc. Probes live outside the
repo under `/tmp/refpoly` (thirty-five files: instantiation timing,
where truth and shape, inference defaults and failures,
specializations, value parameters, recursion, declaration errors,
and determinism reruns) and `/tmp/refpoly2` (fifteen files:
array-length inference and conflicts, explicit value parameters,
generic-body errors at instantiation, recursion acceptance,
procedure-group syntax, and fixed-length specializations).

## Scope

This slice covers polymorphic type variables, declaration
references, call-site inference, substitution, and where-clause
failure diagnostics (`SEM024` in `src/semantic/poly.odin`). The
driver owns `$` scopes and syntax: it declares variables, renders
signatures and where-condition text, and evaluates where verdicts
with semantic type queries. Semantic checking owns variable
identity, declaration references, inference, substitution, and the
diagnostic shapes. Binding and conversion reuse the call slice's
diagnostics and codes (`SEM015`); only inference, specialization,
where, and declaration failures report `SEM024`. Builtins, foreign
declarations, reflection, nil inference, rune-literal defaults,
array-length inference, generic bodies, and recursion-cycle
diagnostics stay open.

## Type variables

Each `$T` declaration mints a fresh Poly kind pooling its declared
name (`artifact_poly`), so identity is the Type_ID and two
identically named variables never compare equal. Unsubstituted
variables fail closed in casts, extents, compounds, slices, and
classification; only inference, substitution, and their own
spellings accept them. `target_spelling` falls back to the bare
pooled name without the `$` sigil when the driver omits a spelling.

## Declaration references

Generic bodies wait for instantiation: an unused generic body with
an unresolved name checks clean, and body errors surface at the
body site once instantiated (`Undeclared name: undefined_name`).
Result types must reference declared variables, checked at
declaration without any call: `Undeclared polymorphic parameter 'E'
in return type` at the result span, with the previous declaration
as a label when the driver knows one (rendered as a bare `\tat`
line in structured output, matching the redeclaration precedent).
`$T` redeclarations report through ordinary name lookup.
Where-clause well-formedness waits for instantiation too: a
non-boolean condition or an undeclared name inside `where` stays
silent until a call arrives.

## Call-site inference

Bound arguments infer in parameter order with first binding
winning; later arguments convert toward inferred types with the
shared conversion rules instead of conflicting (`pair(1, "hi")`
binds `T := int`, then fails the second argument with the `got`
shape). Untyped sides bind their default type (`int`, `f64`,
`string`, `bool`) and typed sides bind exactly. Passing a type
where a value binds reports `Cannot determine polymorphic type
from parameter: 'int' to '$T'` with its suggestion line (driver
territory: types never enter semantic inference). Missing
parameters report with the driver spelling (`Parameter 'x' of type
'$T' is missing in procedure call`); extra positionals report the
usual arity diagnostic. Variables no argument determines report at
their first defaulted parameter (`Cannot infer the polymorphic
type '$T' from this argument` plus the explicit-specialization
guidance note), because defaults never infer. Value parameters
such as `$N: int` are ordinary slots with no inference; explicit
`$T: typeid` slots match normally and constrain the rest.

## Specializations

A `/type` specialization pattern matches composite kinds and binds
nested variables (`$T/[]$E` against `[]int` binds both). Untyped
arguments never satisfy composite specializations, and mismatches
report `Argument's type 'untyped string' does not satisfy the
polymorphic constraint '[]$E'` at the argument span, skipping
conversion for that argument. Fixed array lengths match exactly:
`[2]$T` against `[3]int` reports `Cannot determine polymorphic
type from parameter: '[3]int' to '[2]$T'` (`SEM024`) at the
argument span with `[<count>]<element>` argument spellings, while
a fixed-length specialization such as `$T/[2]$E` reuses the
constraint diagnostic (`Argument's type '[3]int' does not satisfy
the polymorphic constraint '[2]$E'`). Nested conflicts quote the
outermost spellings. `$N` length variables have no artifact
encoding yet (`Type_Info.count` is a plain `u64`), so length
inference from arguments stays open pending a driver-owned
representation decision. Substitution rebuilds first-order
composites around inferred types and answers substituted result
types; unlisted and uninferred variables keep their identity while
structs, unions, procedures, and array lengths pass through.

## Where clauses

The driver evaluates each condition after substitution and hands
verdicts in source order with spellings, spans, definitions, and
caller renderings. The first failing condition reports at its
declaration span: `'where' clause evaluated to false:` with one
notes block per failed evaluation (`\tsize_of(T) == 4`, `\tWith the
following definitions:`, `\t\tT :: int;`,
`path(8:7) at caller location`). Value variables render with type
and value (`N : int : -1;`). Holding conditions stay silent, and
only failing conditions appear, so two false conditions show the
first. Malformed conditions report `'where' clauses expect a
constant boolean evaluation` at the condition span with the caller
location, plus any undeclared names inside. The reference repeats
and reorders these blocks nondeterministically across identical
runs (verified by rerun hashes), so multi-call where failures are
documented noise: the deterministic core is one block per failed
evaluation, and corpus fixtures use single-failure shapes.

## Deliberate diagnostic deltas

Severity, location, failure partitions, and wording match the
reference in every probed case. Empty reference padding lines
cannot travel in diagnostic notes (notes must be non-empty), so
they are skipped in structured rendering. Rune literals arrive as
integers and infer `int` instead of `rune`. Nil has no constant
model, so nil inference and its two declaration-adjacent
diagnostics stay deferred. `$N` length variables encode
driver-side with no artifact kind (`[0]` placeholders plus per-slot
dependencies, bound at calls; see the progress log), generic bodies,
recursion cycles beyond plain
re-instantiation, and polymorphic procedure groups stay open.
Concrete array-length enforcement probed clean for matching
lengths, plain-pattern conflicts, and specialization conflicts.
