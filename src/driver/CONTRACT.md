# driver contract

`Request` holds injected identity, explicit target description, source paths, and destination.

The caller owns all request strings/slices for the entire compilation call. The driver validates configuration, sequences stages, owns session cleanup, and aggregates ordered diagnostics. It injects platform and observation capabilities. Source errors, configuration failures, internal failures, and cancellation remain distinguishable. No behavior is delegated to the reference compiler. No stage may import this composition root.

Reachability and dead-code elimination are default, first-class compiler capabilities in every normal build mode. The driver supplies explicit roots and sequences validated analyses before emission; debug output and optimization level cannot silently disable semantic liveness.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
