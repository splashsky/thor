# semantic contract

`Type_ID`, `Symbol_ID`, and `Expression` identify checked semantic values.

Zero IDs are invalid. IDs are scoped to the semantic artifact and must not be compared across sessions. Type identity is semantic, not a pointer/address or host layout. The artifact owns symbol/type storage. Its published values are immutable. Static errors emit diagnostics and prevent lowering of erroneous expressions. Constant evaluation must reproduce reference behavior and target widths.

Reachability and dead-code elimination are default, first-class compiler capabilities. Semantic artifacts must expose stable symbol dependencies, root reasons, conditional dependencies, and address escapes while preserving the reference's checking and compile-time evaluation rules.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
