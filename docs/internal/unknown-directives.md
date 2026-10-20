# Keyword and directive inventory

All 39 lexer keywords (`Kw_Import` through `Kw_Matrix`) have grammar
roles in the parser implementation; a sweep of implementation references
found no zero-count orphan, with `Kw_Asm` covered by [asm-grammar](asm-grammar.md).
The directive vocabulary is pinned by test instead of prose: 33 names
across six families.

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Nothing below changes what the
compiler retains or removes: unknown directives never reach semantic
input.

## Registry

`directive_known_name` in `src/parser/basic_directives.odin` composes
every family's own matcher, so no vocabulary is duplicated:

| Family | Names |
|---|---|
| Basic | `file`, `directory`, `line`, `procedure`, `location`, `caller_location`, `caller_expression`, `branch_location`, `assert`, `panic`, `defined`, `config`, `exists`, `load`, `load_hash`, `load_directory`, `hash` |
| Checking | `bounds_check`, `no_bounds_check`, `type_assert`, `no_type_assert` |
| Control | `partial`, `reverse` |
| Call policy | `force_inline`, `force_no_inline`, `must_tail` |
| Unroll | `unroll` |
| Type | `type`, `simd`, `soa`, `row_major`, `column_major`, `sparse` |

The registry test pins all 33 plus rejections. A slice that teaches the
parser a new directive name updates that family's matcher and is covered
automatically.

## Compatibility decision: unknown directives hand off

Reference identity is `dev-2026-10-nightly:84bc3fc` (binary SHA-256
`19E23DBE5153CBB317E3EFDAC1A43951A524E775AC9054DCB937FEC48B8F2D5B`).
Probed with `odin check <dir> -no-entry-point [-json-errors]`:

| Probe | Reference |
|---|---|
| `#unknown_directive` at file scope or as a statement | Exit 1, `Syntax Error: Unknown tag directive used: 'unknown_directive'` at `#` |
| `# 1` in either position | Exit 1, `Unknown tag directive used: '1'` plus `Expected 'identifier', got 'integer'` |
| `x := #unknown_directive 1` | Exit 1 with no unknown-directive error; the directive is accepted, then `Expected ';', got integer` follows |
| `x: #unknown i32` | Exit 1 with no unknown-directive error; cascade only |
| `#force_inline` at file scope | Exit 1, `Only declarations are allowed at file scope, got expression statement`: known names are never "unknown" |

Thor instead hands every unclaimed `#` selection off as a whole-selection
opaque region with prior errors preserved and no new findings, and the
closed discharge gate refuses semantic input (silent exit 1). That
discipline is load-bearing across the parser suite: 25 handoff tests use
`#opaque_operand` as the canonical unparseable placeholder and require
zero new diagnostics with prior errors kept, in clean inputs too
(`Point{#opaque_operand}` must stay a `Region`). Reporting an eager
"unknown directive" finding was built and rejected against those tests:
it parsed what the architecture reserves as opaque.

The difference is therefore wording and timing on invalid programs, not
failure semantics: both compilers reject every probed shape, never accept.
Per the diagnostics contract this is recorded here rather than normalized
away. Three original corpus additions pin the reference behavior (file,
call, and value-cascade rejections).

Verification passes the parser suite at 316/316 with the full gate green,
plus 3/3 new reference cases on the focused run (corpus now 1046 cases).
Candidate compatibility beyond exit codes remains unmeasured; no compiler
CLI or emitter is supplied here.

## Inventory closure

`#` followed by a non-identifier, directives in type positions, and
directives inside foreign bodies all keep the documented handoff:
each holds one silent opaque region for the closed discharge gate
(exit 1, no findings), while the reference reports its unknown-tag
or cascade syntax error at the probed position. Known-but-misplaced
directives at file scope instead report `PAR146` (see
`file-composition.md`); checking directives in value positions keep
their `PAR122` applicability findings. The outline and expression
suites pin all four handoff shapes with exact region counts, the
lexer suite pins the full 40-spelling keyword table (39 kinds: the
legacy `notin` alias shares `Kw_Not_In` with its `LEX012` finding),
and four corpus regressions pin the reference positions
(`unknown_directive_hash_int_reject`,
`unknown_directive_hash_stmt_reject`,
`unknown_directive_type_position_reject`,
`unknown_directive_foreign_body_reject`; corpus 1492/1492 reference).
The keyword sweep over parser sources still finds no zero-count
orphan: every `Kw_*` kind has a grammar role, with `Kw_Asm` covered
by [asm-grammar](asm-grammar.md). A discharge-level
unknown-directive diagnostic stays a possible later step if explicit
errors on invalid programs prove worth the new channel; failure
semantics today are identical on every probed shape.
