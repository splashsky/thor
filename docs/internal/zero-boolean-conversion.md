# Numeric zero to boolean diagnostics

Declaration and assignment conversions of untyped numeric zero to boolean
goals append the reference's `false` suggestion, including sized, alias, and
distinct boolean goals. Nonzero and typed numeric values keep their existing
paths. A focused 83-case file-mode audit matched 80 cases versus 30 before,
with no lost matches. A 270-case goal, value, and declaration/assignment
audit matched 208 cases versus 176 before, with no lost matches. The reference
was `dev-2026-10-nightly:84bc3fc`,
SHA-256 `19E23DBE5153CBB317E3EFDAC1A43951A524E775AC9054DCB937FEC48B8F2D5B`.

Positional and named call arguments use the same zero-to-boolean suggestion.
Across 294 goal/value/context probes, 174 matched versus 144 before, with no
lost matches. A 48-case argument-order, builtin, overload, and generic audit
matched 45 versus 21 before, with no lost matches.

Return values use the same zero-to-boolean suggestion. A 48-case return audit
matched 41 versus 20 before, with no lost matches; the broader 294-case audit
matched 186 versus 174 before, with no lost matches. Other return recovery and
alias spellings retain separate diagnostic
obligations.

Composite entry conversions use the same zero-to-boolean suggestion. A
294-case goal/value/context audit matched 210 versus 186 before, with no lost
matches. A 48-case array, structure, slice, and map audit matched 44 versus 11
before, with no lost matches. Distinct element spelling and other composite
recovery remain separate obligations.

Signature defaults use the same zero-to-boolean suggestion. A 48-case audit
matched 40 versus 10 before, with no lost matches; generic and procedure-type
default checking remains a separate obligation.

Binary conversion toward typed booleans uses the same suggestion, including
zero float rendering. A 432-case goal, operator, value, and operand-order audit
matched 286 versus 166 before. A 192-case expression and value guard audit
matched 115 versus 99; neither lost a prior match. Distinct boolean operator
conversion has independent remaining differences.
