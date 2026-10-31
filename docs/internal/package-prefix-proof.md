# Single-file package proof for parameter prefixes

The package proof admits an empty entry and one empty procedure literal with
a single parameter name of at most 64 bytes and one direct recognized prefix.
Only explicitly checked builtin, pointer, slice, small fixed-array, and empty
procedure types pass the proof, along with independently proven named pointer
types described below. Other declarations, nonempty bodies, unresolved types,
generic markers, longer parameter names and non-ASCII input remain outside it.
Single named parameters retain their full source span for prefix diagnostics.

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
order. A 128-case
package audit across prefixes, supported named types, declaration orders, and
cross-name shadowing matched the reference. Parameter names matching their
forward-declared types now defer until the type resolves; a 32-case audit of
same-name signatures matched the reference in both declaration orders.

A package audit of the four prefixes against `[^]int`, `proc()`, `typeid`, and
single-decimal-digit fixed arrays `[N]int` matched 104/104 reference results
across both declaration orders. Dynamic arrays and more complex bounds remain
guarded; an `#any_int` dynamic-array probe was incorrectly accepted in file mode.
Another 96-case audit of spacing, inline comments, and declaration order across
the four new type shapes also matched.

Self-referential parameter types retain the existing declaration-name and
spelling restrictions. An earlier proof excluded digits, underscores, and
`uint` because builtin-first resolution could incorrectly accept shadowing;
scope-first resolution removed that issue. The original shape/order audit
matched 56/56 and the restricted name audit matched all 108 admitted cases.
The expanded proof matched 200 builtin-shadowing cases and 288 spelling,
name-length, and cross-name combinations in package mode.
The parameter may share the procedure name: 120 cases spanning four prefixes,
15 supported builtin, self, and named types, and both declaration orders matched.
Another 168 same-name cases matched across builtin-shadowing, digit, underscore,
and ordinary procedure names and six parameter type shapes.

Direct `#any_int` dynamic-array parameters now report the invalid type when
their element is already independently resolved. Forward-declared element
names defer the procedure walk until they resolve; a procedure's own name as
the direct dynamic-array element now reports the type-use finding and the
corresponding prefix diagnostic. Dynamic arrays remain guarded in package
mode until the remaining obligations are proven.
Independent errors in a sibling parameter or procedure body can still be missed
after a resolved dynamic-array diagnostic. A 128-case forward-name audit of
empty bodies matched across prefix combinations, both parameter-name forms,
and direct or nested dynamic arrays.
An 80-case single-file audit across prefix combinations and element shapes
matched 76 cases; the four remaining mismatches used nested dynamic arrays.
Those nested dynamic-array shapes now render recursively when their leaf type
is independently resolved. A 72-case nested audit matched the reference across
prefix combinations, supported and missing element shapes, and distinct aliases.
