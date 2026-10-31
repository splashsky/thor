# Single-file package proof for parameter prefixes

The package proof admits an empty entry and one empty procedure literal with
a single parameter name of at most 64 bytes and one direct recognized prefix.
Only explicitly checked builtin, pointer-to-int, and int-slice types pass the
proof. Extra declarations, nonempty bodies, unresolved types, generic markers,
longer parameter names and non-ASCII input remain outside it. Single named
parameters now retain their full source span for prefix diagnostics.

A 112-case directive/type/order audit accepted 96 cases, all matching the
reference; the remaining array and typeid cases stayed guarded. A 100-case
format/invalid-form audit accepted 56 cases, all matching. A 24-case package
name and CRLF audit matched throughout. The reference was
`dev-2026-10-nightly:84bc3fc`, SHA-256
`19E23DBE5153CBB317E3EFDAC1A43951A524E775AC9054DCB937FEC48B8F2D5B`.

A 192-case single-name span audit improved from 126 to 192 matches with no
regressions. A 72-case mixed signature and recovery audit improved from 26 to
61 matches without lost matches. A 128-case package length audit admitted 112
cases, all matching; the 65-byte names stayed guarded.

The proof also accepts up to 16 independent, distinct-named pointer-type
definitions of the four documented shapes. A 96-case audit covering the four
prefixes, twelve proven parameter types, and two mixes of such definitions
matched the reference in package mode. Duplicate names, shadowed signature
types, unknown aliases, and other declaration shapes remain guarded.

Named parameter types may reference those definitions in either declaration
order, provided the parameter name differs from the type name. A 128-case
package audit across prefixes, supported named types, declaration orders, and
cross-name shadowing matched the reference. When the parameter has the same
name as its forward-declared type, the checker can miss prefix diagnostics;
those cases remain guarded.
