# Poly instantiation wiring proposal

## Goal

Route end-to-end generic procedures through the committed
`src/semantic/poly.odin` core (`check_poly_result`,
`check_poly_call`), so `identity(i32(42))` checks via inference
instead of today's non-generic path. Out of scope: `$N` length
variables (needs an artifact encoding decision), polymorphic
procedure groups, builtins, foreign, reflection.

## Reference findings (all probed, `/tmp/refpoly2`)

- Unused generic bodies check clean, even with undeclared names
  inside (`b1`: empty output).
- Instantiated body errors report once, at the body site — never
  at the call (`b2`: `Undeclared name: undefined_name` at 4:9;
  `b3`: conversion against the substituted type at the literal
  span 4:9).
- Direct and mutual generic recursion checks clean (`r1`, `r2`:
  empty output). No cycle diagnostic at check time.
- Explicit `$N: int` slots never infer (`a3`); `[$N]` inline
  lengths do (`a1`).

## Design

1. **Callee detection** (`call.odin`): after resolving the callee
   symbol, ask whether its procedure type references `Poly`
   variables (new package-private query in `poly.odin` over the
   existing `Type_Info`). Non-generic callees keep today's path
   byte-for-byte.
2. **Parameter construction** (`declare.odin` owns symbols):
   build `[]Poly_Param`/`[]Type_ID` variables/`result` from the
   callee's recorded signature at the call site, with driver
   spellings. `Poly_Where` conditions arrive from the driver
   already evaluated per call (established seam).
3. **Body deferral** (driver + obligations): declarations whose
   signatures reference `Poly` record a `Generic` obligation
   (`artifact_obligation` exists; no producers yet) instead of
   checking the body. The existing `check_poly_result` runs at
   declaration.
4. **Instantiation** (driver): each generic call site records an
   `Instantiation` obligation (`Provenance.Instantiation_Site`
   names the generic with the call span). The driver checks the
   body once per distinct substitution set, so body errors
   surface at body spans exactly as probed.
5. **Recursion guard** (driver): an instantiation stack keyed by
   (generic symbol, substituted signature) rejects re-entry with
   a new `SEM024` diagnostic; reference accepts all probed
   recursion, so the guard fires only on genuine infinite
   re-instantiation during checking, never on mere self-call.

## Contract and seam changes

- `src/semantic/CONTRACT.md`: one paragraph on the generic
  call path and obligation ownership.
- `config/architecture.json`: no new packages; driver gains
  documented use of existing semantic entry points.
- No new imports beyond the allowlist (driver already depends
  on semantic).

## Verification

- Unit tests: generic call through `call.odin` entry (inferred
  type answers, body-site error positions via obligations).
- Corpus: `b2`-shape and `b3`-shape rejection fixtures plus one
  clean-instantiation run fixture.
- Gates: `python tools/check.py`, `odin test src/semantic`,
  `python tools/corpus.py reference`, plus one `compare`
  run with a distinct candidate for the new fixtures.

## Instantiation error model (probed `/tmp/refpoly2/m1`–`m4`)

Bodies check per instantiation set, but each body span reports
only its first error across sets, in call order; clean sets do
not occupy a span:

- `m1` (one undeclared name, two calls): one error.
- `m2` (type-dependent error, clean call first): the later
  call's error reports.
- `m3` (clean, then `int` failure, then `f64` failure at the
  same span): only the `int` error reports.
- `m4` (always-failing span plus type-dependent span):
  both spans report once each.

Driver design consequence: instantiation body-checking keeps a
per-generic set of reported (span, code) keys and suppresses
repeats. The recursion guard waits for a hanging-input
reproducer with a retained timer.

## Slicing (revised: no production code mints `Poly` yet)

`artifact_poly` has no production callers: `$T` syntax never
reaches semantic types today, so wiring splits four ways, in
order:

- **A. Syntax to signature**: `$T`/`$N`/explicit slots and
  `/spec` spellings flow from driver syntax into `Poly` types
  and recorded spellings (driver + declare + contracts).
- **B. Call dispatch**: `call.odin` detects `Poly` in the
  callee signature, builds `Poly_Param`/variables/result, and
  answers `check_poly_call` (semantic only).
- **C. Bodies and obligations**: `Generic`/`Instantiation`
  obligation producers, per-set body checking with the
  per-span suppression above (driver).
- **D. Deferred**: `$N` encoding, polymorphic groups,
  recursion guard.

## Open questions

1. Slice A needs the driver's `$` scope representation before
   semantic can name declared variables: driver-owned input.
2. Builtins, foreign, and reflection remain separate
   checkboxes outside this proposal.
