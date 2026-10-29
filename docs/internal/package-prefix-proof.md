# Single-file package proof for parameter prefixes

The package proof admits an empty entry and one empty procedure literal with
a single one-byte parameter name and one direct recognized parameter prefix.
Only explicitly checked builtin, pointer-to-int, and int-slice types pass the
proof. Extra declarations, nonempty bodies, unresolved types, generic markers,
long parameter names, and non-ASCII input remain outside it. Parameter names
longer than one byte expose a reference end-column difference and stay guarded.

A 112-case directive/type/order audit accepted 96 cases, all matching the
reference; the remaining array and typeid cases stayed guarded. A 100-case
format/invalid-form audit accepted 56 cases, all matching. A 24-case package
name and CRLF audit matched throughout. The reference was
`dev-2026-10-nightly:84bc3fc`, SHA-256
`19E23DBE5153CBB317E3EFDAC1A43951A524E775AC9054DCB937FEC48B8F2D5B`.
