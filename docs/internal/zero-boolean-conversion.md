# Numeric zero to boolean diagnostics

Declaration and assignment conversions of untyped numeric zero to boolean
goals append the reference's `false` suggestion, including sized, alias, and
distinct boolean goals. Nonzero and typed numeric values keep their existing
paths. A focused 83-case file-mode audit matched 80 cases versus 30 before,
with no lost matches; calls, returns, and composite elements retain separate
diagnostic obligations. A 270-case goal, value, and declaration/assignment
audit matched 208 cases versus 176 before, with no lost matches. The reference
was `dev-2026-10-nightly:84bc3fc`,
SHA-256 `19E23DBE5153CBB317E3EFDAC1A43951A524E775AC9054DCB937FEC48B8F2D5B`.
