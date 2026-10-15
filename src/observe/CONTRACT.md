# observe contract

`Event` carries an optional immutable observation.

Strings are borrowed until the sink returns; an asynchronous sink copies them. Sequence is session-scoped; time is monotonic nanoseconds and never part of language behavior. The driver injects the sink. Disabled observation performs no work affecting compilation decisions. Sink failure cannot silently change diagnostics, code bytes, or program behavior. User messages do not include implementation progress.

Reachability and dead-code elimination are default, first-class compiler capabilities. Observations may explain roots, dependency paths, and retention/removal decisions without changing the fixed point, effects, diagnostics, or generated behavior.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
