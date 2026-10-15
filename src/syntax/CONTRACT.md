# syntax contract

`Node_ID` and `Node_Ref` identify syntax in an immutable parse artifact.

Node zero is invalid. IDs are scoped to a parse artifact; consumers must retain its owner. Spans are source byte ranges and preserve original locations. Syntax describes written structure, never resolved types or backend layout. Trees and trivia are owned by the parse artifact; mutation must complete before publication.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
