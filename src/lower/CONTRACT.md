# lower contract

`Result` identifies the entry block of a validated lowered artifact.

Input is an immutable successful semantic artifact and explicit target policy. Output belongs to a new IR module. A successful result has a nonzero entry scoped to that module. Lowering cannot recover past a static error, emit bytes, invoke external tools, or retain mutable semantic storage. Failures are structured diagnostics with source provenance.

Reachability and dead-code elimination are default, first-class compiler capabilities. Lowering preserves dependency edges, root reasons, effects, and source provenance; it cannot drop required evaluation or diagnostics because a result is unused.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
