# Inline assembly template and group grammar

This continues [asm-boundary](asm-boundary.md): templates and groups are now
explicit syntax instead of misparsed expressions. Instruction bodies stay
token-only handoffs; no assembler is involved at any stage.

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Bodies carry effects and traps that
must never be silently dropped; every template still fails closed at the
full-unit gate, and groups count as tracked opaque handoffs for the same
reason.

## Reference probes

Reference identity is `dev-2026-10-nightly:84bc3fc` (binary SHA-256
`19E23DBE5153CBB317E3EFDAC1A43951A524E775AC9054DCB937FEC48B8F2D5B`).
All probes run `odin check <dir> -no-entry-point [-json-errors]` on a
single-file package. The reference marks its own seam with message
prefixes: `Syntax Error:` is grammar, bare `Error:` is checking.

| Probe | Result |
|---|---|
| `my_asm :: asm() {}` declared and called | Exit 0 |
| `my_asm :: asm(x: i32) {}` + `my_asm(1)` | Exit 0 |
| `my_asm :: asm(x: i32) -> (y: i32) {}` + used result | Exit 0 |
| `my_asm :: asm() -> (a, b: i32) {}` + used results | Exit 0 |
| `my_asm :: asm() -> i32 {}` + used result | Exit 1, `'my_asm()' call does not return a value`: unnamed single results yield no value |
| `asm` + newline + `() {}` | Exit 0: no same-line binding rule |
| `my_asm :: asm(x := 3) -> i32 {}` | Exit 1, `Syntax Error: Default parameters are only allowed for procedures` at the default (offset 34) |
| `... where x > 0 {}` | Exit 1, `Syntax Error: Expected a body for an asm template` at `where`: no `where` clauses |
| `asm "c" (x: i32) ...` | Exit 1, `Syntax Error: Expected '(', got 'string'`: no conventions |
| `asm(x: ..i32)` | Exit 1, `'..i32' is not a type` with no `Syntax Error:` prefix: variadics reach the checker |
| `x := asm` at EOF | Exit 1, `Syntax Error: Expected '(', got 'EOF'`: the header is mandatory |
| `asm() {}` / `asm() -> i32 {}` as statements | Exit 1, placement error at `asm` with no prefix: checking-time rule |
| `asm {}` anywhere | Exit 1, `Syntax Error: Expected a least 1 argument in an asm group` |
| `asm { x }` as statement, call argument, assigned value, or template-call argument (about ten positions) | Exit 1, `Illegal use of a asm group` with no prefix: no legal position found yet; legality stays deferred to checking |
| `mov`/mnemonic bodies | Parse, then per-target `Unknown mnemonic` / encoding errors with no prefix: validation is checking against the target |

## Implemented boundary

`expression_asm_operand` claims `Kw_Asm` outside type contexts: `(` opens a
template header through the shared procedure list machinery, `{` opens a
group. Headers accept the shared parameter/result layouts; a post-parse
check reports `PAR142` for defaults and `where` clauses while prefixes,
polymorphic names, tags, and variadic markers parse permissively and stay
visible. Bodies are balanced-brace scanned into `Asm_Body_Region` with a
counted nested region; a missing or unclosed body reports `PAR142`. Groups
retain full operand expressions with the shared comma/newline list policy
under `PAR143`. Type-context `asm` keeps the whole-selection handoff.
No placement or legality finding is invented: the reference reports those
at check time, and every template and group fails closed at discharge
(`Asm_Body` outcomes and inline group counts hold the gate) with no
diagnostic that could pass as a check result.

Seven parser tests cover template/group layouts, structural findings,
type-context handoff, atomic publication, upstream errors, 2,000-entry
groups, and 2,000-line bodies. Three driver tests pin the closed gate with
exact `.Asm_Body` outcomes. Eight original corpus additions pin the
reference behavior above (three clean checks, five intended rejections).

Verification passes the parser suite at 315/315 and the driver suite at
317/317 with the full gate green, plus 8/8 new reference cases on the
focused run (corpus now 1043 cases). A manual exit-differential over the
twelve `asm` cases agrees on all eight rejections, keeps the four clean
checks as known fail-closed gaps, and shows zero crashes; the harness
`compare` path still cannot fingerprint the candidate because `thor` has
no `version` command. No compiler CLI or emitter change is supplied here.

## Deltas and open work

Wording of `PAR142`/`PAR143` is repository prose, not reference text;
failure partitions (which inputs fail, and as errors rather than success)
match in every probed case. Newline separation between `asm` and `{`,
`$`/prefixed parameters, tags, and variadic markers are parsed
permissively without reference evidence either way. Statement-position
templates and groups parse cleanly and fail closed at discharge while the
reference reports checker errors there: same fail outcome, deferred
wording. Group legality, template placement, mnemonic/operand validation,
encodings, and unnamed-result value rules belong to checking and lowering
against the explicit target description.
