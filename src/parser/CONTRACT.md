# parser contract

`Unit` identifies the root of a parse artifact.

Input is an immutable lexical artifact plus its source snapshot; output syntax is owned by a separate parse artifact. A successful unit has a nonzero root. Error recovery must remain distinguishable from successful parsing, preserve source locations, and produce deterministic diagnostics. Recovery cannot authorize semantic success. No semantic lookup or target policy.

Reachability and dead-code elimination are default, first-class compiler capabilities. Parsing preserves source structure and reference-required errors independently of later liveness decisions.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
