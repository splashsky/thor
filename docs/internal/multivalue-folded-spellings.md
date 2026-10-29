# Multi-value folded spellings

Body declarations, assignments, and returns retain each evaluated value's
folded spelling in walk-owned scratch before evaluating a sibling. This keeps
subsequent literal decoding from overwriting earlier diagnostic values; call
arguments and composite entries retain their existing handling. A 25-case audit
matched all cases versus 10 before. A separate 109-case return audit matched 58
versus 52 before, and a 192-case multi-value guard audit matched 183 versus 129;
neither lost a prior match. The reference was
`dev-2026-10-nightly:84bc3fc`, SHA-256
`19E23DBE5153CBB317E3EFDAC1A43951A524E775AC9054DCB937FEC48B8F2D5B`.

Independent sibling return conversions now continue after an operand whose own
evaluation reported undeclared names, when result arity matches and each source
operand occupies one result. Unreported typeless failures and arity mismatches
remain guarded. A 301-case main-tree audit matched 272 versus 241 before; a
120-case arity and expansion audit matched 98 versus 86. Neither lost a prior
match.
