# Inline assembly boundary inventory

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Assembly bodies carry effects and
traps that must never be silently dropped; until lowering exists, any unit
containing `asm` must fail closed at the full-unit gate, never check clean.

## Reference probes

Reference identity is `dev-2026-10-nightly:84bc3fc` (binary SHA-256
`19E23DBE5153CBB317E3EFDAC1A43951A524E775AC9054DCB937FEC48B8F2D5B`).
All probes run `odin check <dir> -no-entry-point [-json-errors]` on a
single-file package; offsets below are byte-exact `-json-errors` positions.

| Probe | Result |
|---|---|
| `my_asm :: asm() {}` declared, called in `main` | Exit 0: empty template declarations are valid syntax |
| Same with `mov rax, 1` body | Exit 1, `Error: 'mov' operands nearly matched the expected encoding forms`: parsing succeeds, the target validates encodings |
| Same with `return 1` body | Exit 1, `Error: Unknown mnemonic for this target platform: return`: mnemonic validation is per-target semantic work |
| `asm { }` as a procedure statement | Exit 1, `Syntax Error: Expected a least 1 argument in an asm group` at the statement span (offset 32, line 4, column 2 in the minimized case) |
| `x := asm() -> i32 {}` at file scope | Exit 1, `'asm' templates must either be defined as a declaration or within a procedure call directly` (offset 19, line 3, column 6) |
| `foo(asm() -> i32 { })` nested as a call argument | Exit 1, same placement error (offset 61, line 7, column 6) |

Placement rule: templates are declarations or direct procedure-call operands;
values in any other position are rejected. Bodies are validated against the
compilation target, never the host.

## Implemented boundary

The inventory slice claimed no `asm` grammar: the driver kept every `asm`
unit behind the existing opaque gate, pinned by two driver tests. That
status is superseded by [asm-grammar](asm-grammar.md), which retains
explicit template/group nodes with structural findings while bodies and
groups keep the gate closed as tracked handoffs. No semantic procedure
changed; no component, dependency allowance, or contract changed beyond
the documented seam additions; no allocation or hot-path behavior changed,
so there is no performance effect to measure.

Parsing `asm` must never introduce an external assembler pipeline. When the
grammar slice lands, it retains token ranges with source provenance through
the iterative workspace and caller-owned buffers, and mnemonic/encoding
validation rides the explicit target contract in semantic/lowering, reusing
these probes. Four original corpus additions pin the reference behavior: one
successful check and three intended rejections with byte-exact positions.

Verification passes the driver suite at 316/316 with the full gate green
and 4/4 new reference cases on the focused run (corpus now 1035 cases).
Candidate compatibility remains unmeasured; no compiler CLI or emitter is
supplied here.

## Next sequence

Retain `asm` template declarations and groups as explicit grammar regions
with placement findings, reusing this probe table. Mnemonic and operand
validation stays deferred to semantic checking against the explicit target
description. Keep effects, traps, roots, and default reachability/DCE
decisions out of the grammar entirely.
