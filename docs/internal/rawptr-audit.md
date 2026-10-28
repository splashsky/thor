# Raw pointer reference audit

This audit prepares the `rawptr` type-resolution and conversion work.
It does not establish general compatibility. The measured reference is
`dev-2026-10-nightly:84bc3fc`, with SHA-256
`19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`.
On the configured Windows/amd64 check target, 30 original probes
recorded compiler stdout, stderr, status, input, version and binary digest
in `artifacts/rawptr-probes/20261028T165212Z-dd6d7c2a/`. Reproduce with
`python tools/probe_rawptr.py --candidate <distinct-candidate>`; each run
creates a fresh ignored evidence directory.

Observed reference behavior:

- A variable can be zero-initialized or initialized with `nil`; equality
  with `nil` and equality/ordering between raw pointers are valid.
- `^int` converts implicitly to `rawptr` in a variable declaration,
  call argument and return; the reverse assignment is rejected. Explicit
  casts work in both directions, and raw pointers compare with `^int`.
- `rawptr` casts to and from `uintptr`. Casts between it and `int` are
  rejected with guidance to convert through `uintptr`; conversion of the
  tested integer constant also reports that it cannot be represented.
- Dereference, index and slice reject the operand, naming `rawptr`;
  pointer addition with an untyped integer reports conversion failure.
  Bitwise `&` rejects with the integer/boolean/bit-set domain finding.
- Its measured size and alignment match `uintptr`. `transmute` to
  `uintptr`, conversion to `any`, aliases, distinct bindings, and casts
  to `cstring` are accepted. The tested `rawptr(nil)` constant is not
  compile-time known. Comparing with `cstring` reports a type mismatch.

The candidate used for the audit lacks raw-pointer resolution, so these
probes expose genuine frontend gaps rather than a completed feature.
Implement the type as an owned semantic identity with explicit target
pointer layout; integrate directional assignment and comparison, casts,
nilability, structural/nominal rendering, specialization, aggregate and
procedure usage, and diagnostic ownership. Verify pointer families,
constant and calling-convention behavior, other targets and flags, and
all consumers before authorizing a typed IR handoff. Required checking,
address escapes, and default liveness remain explicit; a type spelling
alone supplies no effect or retention policy.
