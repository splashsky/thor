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

Independent recovery of diagnostics for other return values after an undeclared
operand remains a separate obligation.
