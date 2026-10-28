# `#any_int` parameter investigation

The configured reference reported `dev-2026-10-nightly:84bc3fc`, binary
SHA-256 `19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`.
Probes use `odin check <file> -file -no-entry-point`, with a `package probe`
header. The raw local probe sources are under `build/prefix-probe/`.

Parameter types `int`, `uintptr`, an enum, and a distinct enum are accepted;
`string`, pointer, array, bit set, `typeid`, and `$T` are rejected at the
first parameter name with `A parameter with '#any_int' must be an integer,
got ...`. A later prefix on a shared binding is ignored. Duplicate prefixes
are a syntax error. A `#by_ptr` violation wins over the integer diagnostic on
a pointer, and a `#no_alias` violation wins on a string.

For `f :: proc(#any_int x: int) {}`, typed `u8`, distinct integer, and enum
arguments are accepted. Typed floating arguments fail the usual conversion;
untyped fractional values produce truncation and out-of-range untyped integers
produce the ordinary bound diagnostic. A defaulted integer argument may be
omitted. An enum parameter accepts the prefix, but ordinary conversions still
apply: arguments of `int`, a different enum, and an untyped integer are all
rejected. Thus declaration eligibility and call conversion are distinct rules.
Procedure types differing only in this prefix remain assignable. An exact
integer overload and an `#any_int` overload can coexist and accept a matching
integer argument; the exact integer overload wins; two different `#any_int` overloads are ambiguous for a third integer type.

The semantic artifact records the validated policy, including through generic
call checking and procedure values. The focused corpus checks declarations,
argument conversion, prefix precedence, diagnostics, and overload selection.

A procedure value retains the policy declared on its static procedure type:
assigning an ordinary procedure to an `#any_int`-annotated procedure type
permits a `u8` argument; assigning an annotated procedure to an ordinary
procedure type rejects the same argument. This must be carried by parameter
symbols in procedure types, not by the initializer's declaration.

Unresolved names inside pointers, slices, decimal-bound arrays, dynamic
arrays, and maps with resolvable keys retain their structural diagnostic
spellings and underlying name findings. Already-bound integer constant expressions also render their evaluated array
counts; division and remainder by zero report at the divisor and render a zero
count. Other unresolved composite forms, forward-dependent array bounds, unsupported operators,
and multiple missing names remain open. Integral float and rune constants,
non-integer constants, runtime values, and unknown bound names are checked. Negative and oversized integer counts
report their own findings and render zero in the enclosing type. Parenthesized and direct unknown names, value names, and implicit
context names report both findings with their original positions and prefix
precedence. Anonymous procedure and bit-set types render structurally.

Fractional arithmetic now uses allocator-backed recovery scratch; whole and
fractional results, large operands, and zero division have focused corpus
comparisons.

Procedure types with one unresolved member render nested parameter and result
shapes, shared names, and normalized calling conventions. Defaults, generic
inner signatures, and multiple unresolved names within non-procedure
composites remain open. Multiple missing procedure members now retain their
individual name findings, including nested pointers, slices, and arrays.

Standalone maps now recover unresolved key and value names together and check
resolved or structurally recoverable keys before reporting those names. The
focused corpus covers direct, pointer, array, slice, struct, union, and
procedure keys. Maps nested in maps or procedure signatures have additional
reference recovery behavior that remains open, as do unresolved names inside
composite struct and union keys. Anonymous struct key spelling also depends
on type-rendering work outside the committed frontend.

Resolved map keys are also checked by the type traversal, including nested
maps, fields, local declarations, signatures, and forward aliases. Unresolved
map keys outside `#any_int` recovery and generic key instantiation remain open.

Ordinary, non-nested map types now report unresolved key and value names in
aliases, variables, parameters, and locals, including implicit context and
value names. Nested unresolved maps and `#any_int` nested map ordering still require
checking. Forward map keys now retry even when the map value is unresolved,
including local and signature types. Settled failed declarations now retain
their type-use diagnostics, including pointer suppression and multiple uses.
Result checking after an invalid result type retains separate diagnostic gaps.

Map keys now reject structurally zero-sized arrays and aggregates, including
zero counts around unresolved elements. Empty unions and procedure elements
render in map-key diagnostics. Nested unresolved map recovery remains open.
