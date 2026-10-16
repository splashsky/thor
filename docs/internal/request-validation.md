# Request validation before checking

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Validation records every defect
with its class; rejection authorizes no checking, loading, or lowering.

## Implemented boundary

The driver now validates injected requests through `validate_request`
before any checking. Display names and the source suffix must be present
and well-formed, with empty versions explicitly legal since unavailable
metadata must never become a guessed constant. The target description must
be complete — architecture, operating system, ABI, and object format
present with a positive byte-multiple pointer width — because layouts and
calling conventions are explicit input, never inferred from the host.
Inputs must form a nonempty set of distinct, usable paths. Findings carry
identity (`REQ001`), target (`REQ002`), and input (`REQ003`) codes, with
configuration taking precedence over source when both fail. The shared
failure taxonomy names source, configuration, I/O, cancellation, and
internal classes; validation itself can only produce the first two, and
the rest exist so every stage reports precisely. Output requirements
belong to later commands and are never imposed here. Validation borrows
everything and allocates nothing, so cleanup on every path — including
exhausted caller message buffers, which fail closed — is deterministic.

Six driver tests cover the valid request with an empty version, every
identity and target defect class, unusable inputs, precedence, and buffer
exhaustion. No corpus changes were needed: validation exercises our own
invocation surface, not reference language behavior.

Checking, loading, lowering, and command behavior remain downstream
obligations with explicit provenance.

## Evidence

No reference probes were needed: the validated surface is our own
injected configuration, and every rule restates an explicit contract
invariant. Verification passes 18 component checks, 418 compiler tests,
25 tooling tests, and 886 reference cases. Raw evidence stays in ignored
artifacts. Candidate compatibility remains unmeasured; no compiler CLI,
semantic checker, or emitter is supplied here.

## Next sequence

Route discovery, import resolution, and compile-time file access through
driver-injected platform capabilities with canonical identities, digests,
and deterministic ordering. Keep filesystem access behind the platform
seam and lookup separate from it.
