# Untyped boolean expression audit

The reference reported `dev-2026-10-nightly:84bc3fc` and binary SHA-256
`19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`.
On the configured target, comparisons and logical negation yield flexible
boolean expressions. An inferred variable initialized from a negation has
plain `bool` type, including when the negated value has a sized or distinct
boolean type. A fixed boolean context can select its own width. Failed
conversions preserve the untyped source and distinguish runtime expressions
from constant values; integer conversion failures of constant expressions
include the reference suggestion. Ordered comparisons choose the fixed boolean
type when one operand supplies it, and use `untyped bool` for two flexible
operands.

The `boolean_flow_*` corpus cases exercise declarations, calls, returns,
aggregates, operators, casts, and inference. Type-query integration depends on
the separate driver `type_of` work in the current worktree; its four additional
regressions and driver integration remain there until that work is committed.
The local differential reports retain raw reference and candidate evidence.
