# linker contract

`Request` carries explicit object paths, library selections, and destination.

Paths and slices are immutable and borrowed for the adapter call. The driver supplies target policy and an injected platform process capability. Linking resolves objects, symbols, and library dependencies; no source parsing, machine instruction generation, or delegated compilation. Output publication must be atomic on success and leave no valid-looking artifact on failure. Linker status and raw diagnostics remain available to the driver.

Reachability and dead-code elimination are default, first-class compiler capabilities. Linking honors explicit entry/export/runtime roots, foreign references, and relocation requirements; it must not be the only owner of the compiler's reachability analysis.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
