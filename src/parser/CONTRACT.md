# parser contract

Input is an immutable lexical artifact plus its source snapshot; output syntax is owned by a separate parse artifact. Error recovery must remain distinguishable from valid input, preserve source locations, and produce deterministic diagnostics. A nonzero root cannot authorize semantic success. No semantic lookup or target policy.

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

## Declaration outlines

`Input_Token` aliases `syntax.Token`, the storage vocabulary for normalized input.
`measure_outline` and `outline` borrow the authentic normalized token stream and
snapshot, plus caller-owned scratch `[]syntax.Token_Index` of at least token count.
Both validate through `syntax.validate_tokens` before using input. Scratch is
disposable and may change even when output capacity is insufficient; it must not
alias source, input, nodes, or messages. No allocation, I/O, callbacks, target policy,
or recursive nesting is involved. Calls are deterministic and cancellation is
between calls. Counts are limited to `(max(u32)-1)/4` tokens and `(max(int)-1)/4`
tokens to bound node/diagnostic arithmetic before writing.

The required `upstream_has_errors` argument carries the OR of lexer, normalization,
and other prior source-error results. It must not be cleared. `Outline_Result`
reports exact node/diagnostic counts and structural `has_errors`, including upstream
errors and invalid tokens. `Outline_Error` distinguishes invalid source/stream,
short workspace, short outputs, and size overflow. Source findings are successful
API calls with `has_errors = true`. A false flag means only that these structural
checks found no errors; it never authorizes full grammar or semantic success.

Measurement writes only scratch. `outline` first measures and checks capacities;
API failure leaves node/message arrays untouched. Short outputs return exact
required counts. Success writes only returned prefixes; inputs and arrays remain
caller-owned. Output nodes use depth-first IDs starting at one and can be copied
into `syntax.create_tree`, including recovered outlines. The caller owns the error
result and diagnostics independently of that tree. Original findings are not copied
or rendered by this stage.

Outlining checks the initial package clause/name/separator, optional import alias
and quoted path, prohibited `using import`, name-list declaration prefixes,
type/value separator presence, and matching delimiters. It retains file tags,
all named declarations, and other file-level regions. Expression/type/body regions
retain their tokens; their grammar requires separate validation. Attributes,
directives, conditional and foreign constructs remain regions. Import path values
and package-wide consistency are separate from structural import recognition.
No reference compilation is invoked. Recovered nodes do not imply valid syntax.

Balanced top-level semicolons synchronize items. A synthetic separator followed by
an opening brace remains within a region, retaining next-line body structure.
Mismatched closing delimiters consume one opening delimiter; unmatched openings
are reported at EOF. Unterminated groups may retain the remaining file as one
region. No declarations or bytes are removed according to presumed reachability.
Raw trivia is still accessible through source/raw origins. Findings `PAR002` through
`PAR012` identify package/import/declaration/delimiter constraints; emission order
is deterministic and driver publication uses the diagnostic ordering contract.

Reachability and dead-code elimination are default, first-class compiler capabilities. Parsing preserves source structure and reference-required errors independently of later liveness decisions.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
