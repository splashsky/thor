# Signature checking

Reference: `odin` dev-2026-10-nightly:84bc3fc. Probes live outside the
repo under `/tmp/refsig/s1`–`/tmp/refsig/s5`.

`src/semantic/sig.odin` checks procedure parameters and result
bindings with defaults (`check_signature`). Parameters and results
share one binding shape and one rule set; calling conventions are
syntax-owned (unknown spellings fail parsing) and never reach this
checker. Signature violations report `SEM017`. Successful signatures
answer one type per binding, parameters then results.

## Defaults

Defaults evaluate per call, so they are not compile-time constants
in general: a bare identifier may name anything but another
parameter, including a mutable global. Bare parameter references fail
(`Default parameter cannot be another parameter.`), and compound
defaults must be constant (`Default parameter 'b' must be a
constant.`). Every default then converts toward its binding type
with the call slice's shared rules: untyped overflow fails, rationals
truncate, and typed values must match (`Cannot assign value 'y' of
type 'int' to 'u8' in parameter value.`). Bare names render from the
binding text, matching the reference exactly; compound values render
canonically. Bindings without a declared type infer from the default
exactly like `:=` declarations. Result defaults follow the parameter
rules word for word.

## Shared corrections

Signature probes corrected two shipped wordings. The missing-parameter
diagnostic never had a trailing period
(`Parameter 'b' of type 'int' is missing in procedure call`), and the
assign family always keeps the word value
(`Cannot assign value '5' of type 'i32' to 'f64' in a procedure
argument.`), both now re-pinned by three or more identical reference
readings.

## Deliberate diagnostic deltas

Severity, location, and failure partitions match the reference in
every probed case. Values render canonically rather than quoting
source, non-constant values render as the bare word value, and type
spellings fall back to `the operand type` outside builtins. The
constant and parameter-reference rules depend on the driver telling
bare identifiers from compound expressions, which syntax alone can
see.

## Tests

Seven signature tests pin plain bindings, default conversion with
bare names, parameter references, compound constant requirements,
default inference, symmetric result defaults, and bool defaults
toward integer goals with the legacy shape.
