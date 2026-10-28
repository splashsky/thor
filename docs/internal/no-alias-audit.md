# `#no_alias` parameter audit

The configured reference reported `dev-2026-10-nightly:84bc3fc`, with binary
SHA-256 `19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`.
Pointer, multi-pointer, raw pointer, cstring, and procedure types accept the
prefix, including aliases and distinct wrappers. Scalar, slice, dynamic-array,
array, map, union, and unconstrained type-variable parameters reject it at the
first parameter token. A pointer to a type variable is accepted. Multiple
invalid parameters each report, and non-generic procedure bodies continue to be
checked. A later prefixed shared name does not apply the no-alias policy to
the shared declaration. Explicit typed nil casts are permitted as defaults;
conversion calls such as `cstring(nil)` remain subject to constant checking.

The `no_alias_*` corpus cases retain the focused behavior, including ordinary,
local, generic, and type-only procedure forms. Additional work remains for
combinations with other parameter prefixes and unrelated dynamic-array
resolution: for example, a dynamic-array parameter with an undeclared element
still needs the reference's additional undeclared-name finding. Local corpus
reports retain raw reference and candidate evidence.
