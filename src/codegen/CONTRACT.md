# codegen contract

`Result` identifies the primary code section of an emitted machine artifact.

Input is validated typed IR plus explicit target/calling-convention data. Output is an owned machine artifact; a successful result has a nonzero text section. This component selects and directly encodes instructions and manages registers/fixups. No assembly text or external compiler process. Every instruction encoding and ABI seam requires independent byte/layout tests and executable differential regressions.

Reachability and dead-code elimination are default, first-class compiler capabilities. Code generation consumes explicitly validated liveness results and preserves all required effects, ABI entry points, exported addresses, and runtime obligations.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
