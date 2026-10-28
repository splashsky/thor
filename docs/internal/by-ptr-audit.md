# `#by_ptr` parameter audit

The configured reference reported `dev-2026-10-nightly:84bc3fc`, with binary
SHA-256 `19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`.
`#by_ptr` rejects pointer, multi-pointer, raw pointer, cstring, and procedure
parameters, including aliases and distinct wrappers. Other sampled types are
accepted. A generic type variable remains valid at declaration, then rejects
a pointer-like inferred type on instantiation; its body remains checked. A
leading `#by_ptr` and `#no_alias` may appear together and the applicable type
violation reports. Later prefixes on shared names do not apply the policy to
the shared declaration. Explicit pointer-like syntax still reports if its
inner name is undeclared.

The `by_ptr_*` cases cover declarations, type expressions, defaults, mixed
prefixes, generics, and diagnostics. Other prefix combinations remain open.
The local corpus reports retain raw reference and candidate evidence.
