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

Further tables, measured from `core.odin`, the reference checker
(`init_universal`, `build_settings.cpp`), and `when`-selection
plus `int()`-conversion probes on Windows/amd64: `Odin_Optimization_Mode`
(None -1, Minimal 0, Size 1, Speed 2, Aggressive 3; check flows select
Minimal); `Odin_Windows_Subsystem_Type` (Unknown 0, Boot_Application 1,
Console 2, EFI_Application 3, EFI_Boot_Service_Driver 4, EFI_Rom 5,
EFI_Runtime_Driver 6, Native 7, Posix 8, Windows 9, Windows_CE 10;
check flows on Windows select Console, other targets keep the zero
value); `Odin_Build_Mode_Type` (Executable 0, Dynamic 1, Static 2,
Object 3, Assembly 4, LLVM_IR 5; check flows select Executable);
`Odin_Platform_Subtarget_Type` (Default 0, iPhone 1, iPhoneSimulator 2,
Android 3, Playdate 4; check flows select Default);
`Odin_Error_Pos_Style_Type` (Default 0, Unix 1; check flows select
Default). Boolean flags all read false under plain `check`
(`ODIN_DISABLE_ASSERT`, `ODIN_DEFAULT_TO_NIL_ALLOCATOR`,
`ODIN_DEFAULT_TO_PANIC_ALLOCATOR`, `ODIN_NO_CRT`, `ODIN_TEST`,
`ODIN_VALGRIND_SUPPORT`, `ODIN_NO_BOUNDS_CHECK`,
`ODIN_NO_TYPE_ASSERT`, `ODIN_FOREIGN_ERROR_PROCEDURES`,
`ODIN_NO_RTTI`, `ODIN_BEDROCK`) except
`ODIN_USE_SEPARATE_MODULES`, which reads true. String constants:
`ODIN_VENDOR` ("odin"), `ODIN_OS_STRING`/`ODIN_ARCH_STRING`/
`ODIN_ENDIAN_STRING` (lowercase build words), `ODIN_WINDOWS_SUBSYSTEM_STRING`
("CONSOLE" for the selected member), and `ODIN_MINIMUM_OS_VERSION`
(untyped integer 0). Type names stay undeclared, only the constants
resolve, and member spellings above are exact (e.g. `Windows_CE`, not
`WindowsCE`). Installation- and host-CPU-determined names stay
undeclared: `ODIN_VERSION`, `ODIN_VERSION_HASH`, `ODIN_ROOT`,
`ODIN_BUILD_PROJECT_NAME`, `ODIN_MICROARCH_STRING`,
`ODIN_COMPILE_TIMESTAMP`, `ODIN_SANITIZER_FLAGS` (needs bit-set
constants), and `ODIN_DEFAULT_CALLING_CONVENTION` (compiler
internals).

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

## File-placement wording (probed, byte-pinned)

`PAR117` now carries the reference's per-kind nouns with the `Syntax
Error:` prefix, each at a zero-width point: `an if`, `a for`,
`a switch`, `a defer`, and `a block` statement at the statement head
in both the foreign grammar and the file outline (including file
`when`-branch nesting); `a return statement` at the token after the
keyword (the value, otherwise the closing token); `a simple statement`
at the assignment operator for foreign-grammar assignments and for
depth-zero file-outline assignments. A placement finding suppresses
findings for statements nested inside it (frame-inherited flag), so
only the outermost violation reports; `do` keeps the shared wording.
Seven pre-existing foreign cases plus the file `when`-branch case now
compare byte-exact, with two new outline regressions
(`for_file_scope_reject`, `assign_file_scope_reject`); parser suite +2
tests. Remaining with owning boxes: unroll-`do` EOF cascade and `do`
head wording, `#reverse`/`#bounds_check` directive follow-ons, label
and `Expected ';'` follow-ons, direct-taken-`if` dual `PAR116`,
`using`/`else`/expression file-scope wordings, and bare file-scope
`return` end-of-line quirk.

## Deferred gaps (still baseline-failing, out of this box)

- Typo-member suggestions; `Only procedures...` for shapes outside
  literal/procedure-type/struct-type; typed-enum path spellings.
- Import header wordings (`Illegal foreign import name`,
  `without any paths`, single-form `Expected 'string'`, `Invalid
  import path`, separator findings): discharge owns malformed
  headers and preempts checking.
- `Invalid foreign declaration` / missing-brace syntax errors:
  reference-parser territory.
- `You cannot use an X statement ...` wording family: done for
  per-kind nouns and points (see above); remaining follow-on and
  `do`-head shapes listed there.
- `Foreign blocks only allow procedure and variable declarations`
  (directives in blocks) and `#assert` evaluation in taken foreign
  branches: directive boxes.
- Unroll-in-foreign wording: block and `do`-body simple nouns done
  (see above); `do`-body EOF cascade still open.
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
