# Driver–semantic bridge proposal

Historical proposal: its starting-state and sequencing claims are not current.
See `progress.md` and `frontend-todos.md` for the active status and plan.

## Goal

Make `thor` compile end to end: source text in, checked
semantics (later: IR, objects) out, through one composed path.
Today the driver never calls semantic, parser polymorphic
nodes have no consumers, `artifact_poly` has no production
callers, and no `package main` exists outside tests. The
semantic library is fully unit-tested but unreachable.

## Success Criteria

- `thor check <file.odin>` parses, resolves, checks, and
  reports diagnostics with reference-equal wording, spans,
  and ordering on a growing case list.
- `python tools/corpus.py compare --candidate <thor-binary>`
  passes on every case the bridge claims (distinct binary
  per repo rules).
- Each slice below lands as its own commit with `check.py`,
  unit tests, and corpus evidence green.
- No slice changes reference-mode corpus results.

## Approach

Build the bridge as a thin vertical path and widen it. The
driver already owns composition by contract ("No stage but
the driver performs this composition",
`src/driver/CONTRACT.md`), its allowlist already admits
semantic (`config/architecture.json`), and the diagnostic
renderer already exists (`render_text` in
`src/diagnostic/render.odin`). No allowlist widening is
needed until new imports appear; each slice declares its own.

A new `thor` command component owns argument parsing, file
I/O exclusively through `platform` injection, and process
exit codes. Only platform/linker adapters perform external
I/O per repo rules, so semantic, driver, and diagnostic code
stays I/O-free. The command needs its own `CONTRACT.md` and
`architecture.json` entry (no new package without both).

Structured JSON errors are rendering, and rendering is a
driver choice per `docs/diagnostics.md`: the command encodes
`diagnostic.Message` to the corpus `-json-errors` shape
itself, reusing the validated message data. No JSON writer
in `diagnostic`.

## Steps

1. **P1 command skeleton.** New `thor` component:
   `thor check <file>` reads one file via `platform`,
   runs lexer/parser/driver discharge, renders findings as
   text, exits nonzero on errors. Tests: arg errors, missing
   file, parse-error exit codes. No semantic yet.
2. **P2 JSON error stream.** `--json-errors` flag emitting
   the corpus-compatible shape (positions, severities,
   messages). Tests: byte-exact encoder assertions plus
   structural parity against reference bytes (shape, counts,
   positions); wording parity rides with later slices.
3. **P3 names and types (Slice A).** Driver resolves type
   expressions to `Type_ID`: builtins, composites, and `$T`
   via `artifact_poly` with recorded `$` spellings;
   undeclared names report through lookup. Tests: semantic
   unit tests on resolved signatures; corpus parse-level
   fixtures stay green.
4. **P4 declarations.** Driver checks value/type/procedure
   declarations via `check_declare`/`check_signature`,
   including `check_poly_result` for generic results.
   Tests: declaration corpus rejections through the binary.
5. **P5 calls (Slice B).** `call.odin` detects `Poly` in
   callee signatures, builds `Poly_Param` sets, answers
   `check_poly_call`. Tests: inference/substitution through
   the binary; first `compare` run on poly fixtures.
6. **P6 bodies and obligations (Slice C).** `Generic` /
   `Instantiation` producers, per-set body checking with
   the probed first-error-per-span suppression
   (`docs/internal/poly-instantiation-proposal.md`).
   Tests: `b2`/`b3`/`m4` shapes through the binary.
7. **P7 coverage claim.** Widen the `compare` case list to
   everything the bridge supports; document the remainder
   (lowering, `$N`, builtins, foreign, reflection) as the
   next proposals.

## Validation Plan

- Every slice: `odin check src/<touched> -no-entry-point
  -vet -strict-style -warnings-as-errors`, `odin test`
  for the touched package, `python tools/check.py`.
- P1–P2: shell-driven CLI probes (exit codes, stdout/stderr
  split, exact JSON bytes) kept as throwaway scripts
  outside the repo, plus committed renderer tests.
- P3–P6: `python tools/corpus.py compare --candidate
  <distinct-thor-binary>` on claimed fixtures; raw
  evidence kept alongside comparisons per repo rules.
- Highest-risk validation: P2 byte-equal JSON, because
  every later `compare` run trusts it.

## Risks / Open Questions

- Lower/IR/codegen entry state is unprobed (no public
  `lower` entries found by pattern search); phases past
  checking stay conditional on discovery during P6.
- Assumption: `render_text` wording needs no change for
  CLI parity; corpus text-mode comparison will confirm.
- Non-goals: object emission, linking, `$N` variables,
  builtins, foreign symbol resolution, reflection.
