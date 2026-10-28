# `#no_capture` parameter audit

The configured reference reported `dev-2026-10-nightly:84bc3fc`, with binary
SHA-256 `19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`.
A concrete pointer-like parameter reports the reference reserved-prefix
finding. A non-pointer parameter reports the pointer-like requirement with a
second diagnostic note. If `#no_alias` also rejects the parameter, that note
is attached to its finding; an applicable `#by_ptr` finding takes precedence.
A parameter type containing a polymorphic variable defers `#no_capture` until
specialization, including pointer-to-variable patterns. Generic body checking
continues after the specialized finding. Later prefixes on shared names do not
apply the policy to the shared declaration.

The `no_capture_*` corpus cases cover these shapes, defaults, combinations,
source locations, and repeated specialization. Other parameter prefixes and
combinations remain open. Local corpus reports retain raw reference and
candidate evidence.
