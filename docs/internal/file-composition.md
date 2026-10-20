# File-level declaration composition audit

Attributes lead declarations, directives lead values, and `when`
conditions either. Stacking anything else is rejected by both compilers.
No outline, grammar, or driver change was needed: the audit found the
composition machinery already aligned.

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Composition changes what a
declaration carries, never whether it survives: prefixes add obligations
and findings, never retention or removal permission.

## Reference probes

Reference identity is `dev-2026-10-nightly:84bc3fc` (binary SHA-256
`19E23DBE5153CBB317E3EFDAC1A43951A524E775AC9054DCB937FEC48B8F2D5B`).
All probes run `odin check <dir> -no-entry-point [-json-errors]` on a
single-file package.

| Probe | Result |
|---|---|
| `@cold f :: #force_inline proc ...` + call | Exit 0: attribute on the declaration, directive on the value |
| `@cold @private f :: proc ...` + call | Exit 0: attributes stack freely |
| `when`/`else` branches with `#force_inline` values + call | Exit 0: conditional and directive composition |
| `f :: #force_inline proc ...` + call | Exit 0: directive on the value alone |
| `@cold #force_inline f :: proc ...` | Exit 1, `Expected a value or foreign declaration after an attribute, got expression statement` (offset 21): directives cannot interrupt attribute attachment |
| `#force_inline @cold f :: proc ...` | Exit 1, `Only declarations are allowed at file scope, got expression statement` (offset 15): `#` never heads a declaration |
| `@cold when ... { ... }` | Exit 1, `Expected a value or foreign declaration after an attribute, got when statement` (offset 20): attributes attach to declarations, not conditions |
| `@(cold) #force_inline ...` and `#force_inline @(...) ...` on values | Exit 1, `Expected an operand`: attributes and directives do not interleave on values |

## Implemented boundary

No code change. The outline attaches `@` groups to the following
declaration through `Attributed_Declaration` and retains directive-led
values inside their regions; the driver discharges both through the
existing entries. A manual exit-differential over the six composition
cases agrees everywhere (three clean checks pass on both, three
rejections fail on both, zero crashes), and thor's `PAR108` fires at the
same offset as the reference's attachment error for `@cold when`.
Invalid orderings fail closed on both sides with no silent success.

One outline test pins the composition (`@cold` around a
`#force_inline`-led value and stacked `@cold @private`, with exact
region texts). Six original corpus additions pin three clean checks and
three intended rejections with byte-exact positions.

Verification passes the parser suite at 317/317 with the full gate green,
plus 6/6 new reference cases on the focused run (corpus now 1052 cases).
No compiler CLI or emitter change is supplied here.

## Open work

`@(require)` imports parse on both sides; import resolution itself stays
skipped as package policy. Known-but-misplaced `#` at file scope now
fails closed with `PAR146` at the directive name (assert/panic
statements and unknown/operand directives keep their paths); stray
expression statements fail with the shared `PAR117`, while foreign
forms, closers, and lexer failures keep their silent regions.
Multi-line signatures keep trailing `where` clauses in the
declaration region instead of orphaning them (which had silently
skipped whole files), and imports in branches point at the path.
Five corpus regressions pin the directive corners; the outline
suite pins the spans. Attribute applicability findings (such as
unknown attributes on foreign forms) stay semantic checking work,
as do `#assert` evaluation and compile-time `#panic`.
