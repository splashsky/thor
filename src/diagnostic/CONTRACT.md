# diagnostic contract

`Severity`, `Label`, and `Message` are the structured diagnostic surface.

The producer owns all strings and slices through consumption by the diagnostic sink; consumers treat them as immutable and copy before retaining them. Stable codes express a condition, not wording. Source spans follow the source contract. Empty help means no known correction. An empty primary span with file zero is permitted only for a non-source driver finding. Rendering and stream writes are driver/platform responsibilities. See docs/diagnostics.md for deterministic ordering and human-first language.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
