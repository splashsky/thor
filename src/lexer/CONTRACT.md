# lexer contract

`Token_Index` and `Token_Range` address an immutable token stream.

A range is half-open and scoped to one source snapshot's token stream. Index zero is a valid first token; end may equal token count. Token text borrows source bytes for the session. Lexical failures produce structured diagnostics, not terminal output. Token buffers are owned by the lexical artifact. No package resolution, typing, target policy, or filesystem access.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
