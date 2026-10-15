# platform contract

`Process_Result` owns captured process status and output byte streams.

The adapter owns returned buffers until explicitly transferred or released by its caller. Process launch failure, cancellation, and timeout are distinct from a process exit and must not be represented as a successful result. Operation APIs require explicit paths, environment, stdin, working directory, and deadlines. Only this adapter touches OS APIs; it contains no language or target semantics. Never print captured output implicitly.

Reachability and dead-code elimination are default, first-class compiler capabilities. Platform adapters expose explicit linking/runtime capabilities and do not infer language liveness, remove inputs, or hide externally observable effects.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
