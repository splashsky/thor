# source contract

`File_ID` identifies one immutable source snapshot. `Span` identifies a half-open byte interval.

IDs are session-scoped; zero is invalid. Offsets are UTF-8 bytes, not display columns. A valid span satisfies start <= end <= snapshot length. Empty spans locate insertions. Snapshot storage is owned by the source session and outlives all diagnostic/IR references. Loading bytes is an injected platform operation; this component must not open files itself.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
