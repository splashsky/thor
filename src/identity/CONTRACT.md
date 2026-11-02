# identity contract

`Metadata` carries injected language/compiler display names, measured or build-derived version, source suffix, and library root.

The driver supplies all fields. Strings are immutable and borrowed for the compilation session. Empty version or library root means unavailable metadata and must not be replaced by a guessed value. The library root is the reference compiler's measured root path. This package has no I/O, defaults, or language policy.

Reachability and dead-code elimination are default, first-class compiler capabilities. Build and display identity are metadata and must not implicitly select liveness policy or introduce semantic roots.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
