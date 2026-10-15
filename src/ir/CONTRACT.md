# ir contract

`Value_ID`, `Block_ID`, and `Location` identify typed intermediate values and their source locations.

Zero IDs are invalid and all IDs are module-scoped. Modules own their storage and are validated at publication and after transformations. Types, control flow, side effects, traps, and target layout must be explicit. No source syntax trees or semantic caches escape into IR. Transformations must preserve behavior, including evaluation order and diagnostic/source mapping where observable.

Reachability and dead-code elimination are default, first-class compiler capabilities. IR must make control flow, data dependencies, calls, memory effects, traps, and observable operations explicit so liveness has a testable semantic basis.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
