# File-conditional selection and foreign declarations

Reference: Odin dev-2026-10-nightly:84bc3fc on Windows/amd64, probed
byte-exact via `-json-errors` (plus `odin run` for taken values and
`-target:` for cross-target enum values). Corpus: 14 new cases
(`file_when_*`, `file_foreign_*`) plus 20 flipped pre-existing
foreign/when cases; driver suite +25 tests.

## Reference-measured configuration tables

`Odin_OS` members in value order (via negative-array-bound errors per
`-target:` plus switch-exhaustiveness listing): Unknown 0, Windows 1,
Darwin 2, Linux 3, FreeBSD 4, OpenBSD 5, NetBSD 6, WASI 7, JS 8,
Orca 9, Freestanding 10. `Odin_Arch`: Unknown 0, amd64 1, i386 2,
arm32 3, arm64 4, wasm32 5, wasm64p32 6, riscv64 7. `Odin_Endian`:
Little 0 (`int(ODIN_ENDIAN)` prints 0 on little-endian hosts).
`ODIN_DEBUG` is a bool constant (false under plain `check`).
`int(ODIN_OS)` prints 1 on Windows. The `Odin_OS`/`Odin_Arch` type
names are NOT visible to user code (`Undeclared name: Odin_OS`); only
the constants resolve. User file-scope declarations shadow the
constants cleanly. Re-measure when the reference vocabulary changes.

## Selection semantics (probed)

- Only the taken branch's declarations enter scope (same name in
  every branch is legal); untaken uses report `Undeclared name`.
- Non-constant conditions report `Non-constant condition in 'when'
  statement` at the condition span and discard; non-boolean
  constants report `Non-boolean condition in 'when' statement`.
- Undeclared names in conditions report `Undeclared name` at the
  condition span with no non-constant follow-on.
- Typo members report `Undeclared name 'X' for type 'Odin_OS_Type'`
  plus `Did you mean?` suggestions (not implemented).
- Foreign taken branches skip non-declaration statements silently
  (even calls to undeclared procedures); signatures still resolve.

## Foreign wordings (probed, all byte-pinned)

- `A foreign procedure cannot have a body` at the body braces.
- `A foreign variable declaration cannot have a default value` at a
  zero-width point at the name start.
- `Only procedures and variables are allowed to be in a foreign block,
  got basic literal | procedure type | struct type` at the name span;
  the procedure-type shape carries the note `\tDid you forget to
  append '---' to the procedure?`.
- Missing block library: `Undeclared name: <lib>` at the name span.
- Plain-import library name: `'<lib>' cannot be used as a library
  name` at the name span.
- List paths: strings pass (including folded `"a"+"b"`, user
  constants, taken `when` conditionals); undeclared idents report
  once with no follow-on; untyped constants report `got value of
  type 'untyped integer | float | bool'`; everything else reports
  `got '<written spelling>'` (`if` conditionals included).

## Design (seams)

- No outline/discharge/parser change: foreign items stay opaque
  regions for discharge; checking consumes them by header scan.
- Config names resolve as a `check_ident` lookup fallback (never
  scope entries); enums are hand-minted with measured tables.
- Selector folds (`==`/`!=` with `.Member`) live in the shared
  `check_eval` binary path, so conditions and values share them.
- Selection runs phased around the fixpoint (literal pass, drive,
  constant pass, drive, settled reporting drive); pending names
  defer in declaration and body paths; only the final drive
  abandons stalled work.
- `thor check` defaults empty description identity to the tool host
  (documented compatibility default); the driver never infers.
- Symbol-less records carry rejected foreign shapes to checking so
  their wordings report while their names stay absent.

## Performance posture

No hot-path changes: the identifier fallback and body hooks run only
after lookup already failed, the binary selector fold runs only on
silent comparison failure, and selection/foreign work runs only on
files containing `when` or `foreign` regions (one outline pre-scan
plus ~30 artifact appends otherwise). No measurement was taken
beyond the unchanged suites and corpus timing.

## Procedure-scope foreign blocks

The same selection semantics run inline in body walks (`check_body_foreign`):
file imports match across scopes, taken declarations declare through the
body-name entry with signature/variable checking and no body walks, taken
calls stay unchecked, and taken direct control statements report `Syntax
Error: Foreign blocks only allow procedure and variable declarations`
(whole single-line statements, one-byte points for multiline ones, measured
across nine reference probes). Nested selections recurse with pending-name
registration; deferred dependencies retry the walk. `foreign import` in
procedure bodies reports `Syntax Error: You cannot use foreign import
within a procedure. This must be done at the file scope` at the name point
(`foreign` when nameless) from the body grammar (`PAR144`, blank names
`PAR145`), consuming through the item so discharge completes with the
finding and checking stays skipped, matching the reference's single
diagnostic. Procedure bodies parse `foreign` blocks as statements (token-only
body regions with counted obligations, attributed/malformed shapes keep the
handoff); foreign regions nested under procedure bodies discharge as
procedure placement (threaded through pending scopes), so direct items skip
file-placement findings while directives/attributes keep `PAR116`. No
outline change; no file-scope behavior change.

## Deferred gaps (still baseline-failing, out of this box)

- Typo-member suggestions; `Only procedures...` for shapes outside
  literal/procedure-type/struct-type; typed-enum path spellings.
- Import header wordings (`Illegal foreign import name`,
  `without any paths`, single-form `Expected 'string'`, `Invalid
  import path`, separator findings): discharge owns malformed
  headers and preempts checking.
- `Invalid foreign declaration` / missing-brace syntax errors:
  reference-parser territory.
- `You cannot use an X statement ...` wording family: parser box.
- `Foreign blocks only allow procedure and variable declarations`
  (directives in blocks) and `#assert` evaluation in taken foreign
  branches: directive boxes.
- Unroll-in-foreign wording (`PAR117` vs reference `You cannot use...` shapes).
- Directive evaluation in taken foreign branches (`#assert`).
- Nested taken foreign blocks with errors inside (unprobed; clean ones recurse).
- Forward local uses of selected names within the same walk (uses before the block report; later uses defer and resolve).
- Local imports inside foreign-body `when` branches (kept on the handoff path).
- Duplicate-declaration spans (decl start vs reference name span):
  pre-existing, consistent for taken-branch duplicates.
- Generic-instantiation uses of pending names keep reporting
  (no deferral there).
- `ODIN_DEBUG` injection: always false until a debug input exists.
- Conditional import paths with unselectable conditions skip
  silently.
