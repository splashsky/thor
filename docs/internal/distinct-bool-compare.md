# Distinct boolean comparisons

Equality and inequality between a distinct boolean and an untyped boolean
produce the ordinary boolean comparison result and fold constant operands.
Ordered comparisons report the nominal boolean type on both sides. A 192-case
isolated audit matched 96 versus 24 before, without losing any prior match. The
reference was `dev-2026-10-nightly:84bc3fc`, SHA-256
`19E23DBE5153CBB317E3EFDAC1A43951A524E775AC9054DCB937FEC48B8F2D5B`.

Comparisons of two values of the same distinct boolean type fold equality and
inequality constants, and ordered comparisons report the nominal pair. A
128-case isolated typed-comparison audit matched all cases versus 104 before;
a 224-case operator guard matched 208 versus 200. Neither lost a prior match.
An independent 16-case assertion audit found that all eight false assertions
were accepted in file mode, so positive assertions alone do not establish
constant evaluation. The semantic truth-table test checks folds directly;
assertion checking remains a separate obligation.
