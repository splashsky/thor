# target contract

`Byte_Order` and `Description` carry explicit target properties.

The driver validates a complete description before any layout or lowering. Strings are immutable, session-borrowed identifiers selected from configured target data. pointer_bits is measured in bits and must be supported by that target's layout rules. Alignment and calling-convention policy must be supplied as explicit target data; host widths and ABI are never defaults. No filesystem or process access.

Reachability and dead-code elimination are default, first-class compiler capabilities. Target policy explicitly supplies ABI, runtime, entry, export, and relocation retention requirements; liveness must not assume the host ABI.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
