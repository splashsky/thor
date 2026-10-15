# parser contract

`Unit` identifies the root of a parse artifact.

Input is an immutable lexical artifact plus its source snapshot; output syntax is owned by a separate parse artifact. A successful unit has a nonzero root. Error recovery must remain distinguishable from successful parsing, preserve source locations, and produce deterministic diagnostics. Recovery cannot authorize semantic success. No semantic lookup or target policy.

## Input normalization

`Input_Token` carries kind, source span, raw token `origin` index, and `synthetic`
marker. `Input_Result` carries exact output counts and `has_errors`. `Input_Error`
distinguishes invalid source/stream, insufficient buffers, and output overflow.
`measure_input` counts without writing; `normalize_input` validates/counts before
writing to caller-owned token and diagnostic arrays. Insufficient capacity returns
required counts and leaves both arrays unchanged. Other API failures publish no
output. Success changes only returned prefixes. Neither operation allocates,
performs I/O, invokes callbacks, or uses the context allocator.

Inputs must be the complete raw stream produced by `lexer` for the same immutable
snapshot. Validation checks one terminal EOF, kinds in range, source identity,
contiguous nonempty lexeme spans, and byte bounds. It does not authenticate a
manually forged token's spelling or kind. Source and input/output arrays must not
alias and remain unchanged through both passes. Arrays remain caller-owned;
consumers retain the raw stream and snapshot while using origins or source views.
Input/output counts fit unsigned 32-bit indices and host ints. Mutation and source
destruction require exclusive ownership; cancellation is between calls.

Whitespace, BOM, and comments are omitted from grammar input while remaining in
the raw artifact. File tags remain explicit records for driver file-policy handling.
Newlines insert a semicolon only after a statement-ending kind. Comment interiors
never trigger insertion; comments and invalid tokens preserve pending state. EOF
can insert one final semicolon. Explicit semicolons prevent duplicate insertion.
Synthetic separators have empty spans at the LF byte (including CRLF) or EOF and
point to the raw newline/EOF token. Original tokens preserve spans and indices.

Backslashes suppress insertion across whitespace/newlines. Their next observable
token, including comments and tags, must start on a later source line. Chained
continuations are checked against the token they ultimately expose. Invalid
continuations produce structured `PAR001` findings while retaining grammar input
for recovery. Raw lexical errors also set `has_errors`; original messages remain
owned by the lexer caller instead of being duplicated. A source error is not an
API failure: `Input_Error.None` alone never authorizes success. The driver combines
and orders findings before rendering. Test-only memory/testing imports verify
allocation freedom, cross-component origins, and failure atomicity.

Reachability and dead-code elimination are default, first-class compiler capabilities. Parsing preserves source structure and reference-required errors independently of later liveness decisions.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
