# lexer contract

## Public values

- `Kind` classifies raw lexemes: identifiers, keywords, literals, symbols,
  whitespace/newlines, comments, file tags, a leading byte-order mark, invalid
  input, and EOF. Its enumerators describe syntax, not resolved meaning.
- `Token` carries a kind, half-open source byte span, and `malformed` flag for an
  invalid token or a lexeme that produced one or more lexical errors. Its
  diagnostic start and count index the corresponding caller-owned diagnostic
  array in detection order, including errors detected while loading lookahead.
  No token owns source text or diagnostic storage.
- `Token_Index`/`Token_Range` address one caller-owned token array. Index zero is
  valid; a half-open range end may equal the returned token count.
- `Result` returns required/written token and diagnostic counts, dynamic diagnostic
  text bytes, and `has_errors`.
- `Error` describes an API/capacity failure, independently of source errors.

## Operations and ownership

| Operation | Contract |
| --- | --- |
| `classify_word` | Maps an exact word to its keyword kind or `Identifier`; case-sensitive, no identifier validation |
| `is_trivia` | Identifies non-grammar raw tokens; file tags still require explicit driver policy processing |
| `measure` | Scans an immutable source snapshot and returns exact output counts without publishing tokens or diagnostics |
| `scan` | Validates/measures first, then writes to caller-owned token, diagnostic and diagnostic-text buffers; insufficient capacity returns required counts and leaves all buffers unchanged |
| `scan_preallocated` | Scans once into caller-owned buffers; insufficient capacity returns `Insufficient_Buffers` without counts and may modify the buffers |
| `scan_growing` | Scans once, using caller-supplied buffer-growth and formatted-text storage callbacks on demand |
| `spelling` | Checks a token's file identity and byte bounds, returning its complete source spelling borrowed until snapshot destruction |
| `valid_flag_identifier` | Checks the first UTF-8 scalar of a nonempty flag name against the reference's flag-identifier rule; borrows text for the call |
| `vet_tag_token_length` | Returns the byte length of the first vet-tag word or punctuation scalar, allowing `!` only initially and letters, digits, underscores, and hyphens thereafter; empty input returns zero. Borrows text for the call, allocates nothing, and is deterministic |

The caller owns the buffers and publishes their returned prefixes as immutable
lexical artifacts. Dynamically formatted diagnostic strings borrow the returned
text-buffer prefix until the caller releases it; other strings are static. The
snapshot remains live throughout scanning and subsequent
spelling/location queries. Inputs and output arrays must not alias. Success
changes only the returned prefixes; API failures do not publish partial output.
Zero-capacity arrays work when their required count is zero. Every source has one
EOF token, so even empty input needs token capacity. A stream contains at most
the maximum unsigned 32-bit token count; larger output returns `Too_Large`.
`scan_preallocated` has the same inputs, successful output, ownership and
allocation rules as `scan`; it is intended for buffers sized by `measure`.
On any error its output buffers may have changed and none of their contents are
published. It checks every capacity during the scan, including formatted text,
and does not compute required counts on failure.

`scan_growing` receives pointers to caller-owned token and message slices.
When capacity is insufficient it invokes `Grow_Buffers` with required element
counts, including all previously written elements. The callback preserves those
elements and may replace either slice; the updated slices are returned even on
failure so the caller can release them. A false result, nil callback, or returned
capacity below the requested counts gives `Insufficient_Buffers`. For each
dynamically formatted diagnostic, `Allocate_Text` supplies at least the requested
byte count in a distinct writable region whose address remains stable through
the lifetime of the returned diagnostics. A false result, nil callback, or
undersized region gives `Insufficient_Buffers`. The caller owns all returned
storage and must release it even on failure. Buffers and text regions may not
overlap the source or each other. Callbacks run synchronously, must not mutate
the snapshot or re-enter this scan, and are not retained. The scan invokes them
only when storage is needed; it performs no allocation itself. As with
`scan_preallocated`, failures return no counts or published partial artifacts,
but may modify output storage. Callback allocation failure is reported as
`Insufficient_Buffers`. Success has the same tokens, diagnostic order, text,
counts, and source-error behavior as `scan`.

All non-EOF spans are nonempty and partition the entire source without gaps or
overlap. EOF is the empty span at byte length. A leading BOM is retained as trivia.
LF and CRLF form newline tokens; a bare CR is whitespace. Line comments stop
before newline bytes. Block comments retain nested delimiters and interior lines.
An unterminated block comment reports at the end of the source.
No comments, directives, conditional declarations, or lexical errors are removed
based on semantic reachability. `@` and ordinary `#` remain explicit symbols;
`#!` starts a line comment and `#+` a file-tag token ending at a slash or newline.
`//+` is an ordinary line comment. No directive/build-tag interpretation occurs here.

Numeric scanning preserves base-prefixed digit runs, decimal fractions/exponents,
bit-pattern floats, and decimal imaginary suffixes. It follows token boundaries,
including splitting a prefixed integer from a following decimal fraction. Base
digit validity, numeric value/range, escape values, and multiline indentation
are literal-decoding responsibilities; malformed numeric values are not silently
split or accepted as semantic values. Empty base prefixes and incorrectly sized
bit patterns produce lexical diagnostics. Keywords exclude built-in names and
literal identifiers such as boolean/nil spellings. The legacy membership spelling
is classified but reported with a correction by `scan`.
Bit-pattern length diagnostics count hexadecimal digits without separators,
point after the token, and borrow their formatted text from the caller's buffer.

Quoted/rune, raw, and triple-delimited literals retain delimiters and escapes.
Quoted escape structure and rune character count are checked; raw strings do not
interpret escapes. Recovery ends an unterminated single-line quoted literal at
LF or EOF, leaving LF available for the next token. Every consumed byte, including
inside comments and literals, is checked for invalid UTF-8, NUL, and misplaced BOM.

Lexical errors return `Error.None` with `Result.has_errors == true` and structured
error messages. The driver must reject compilation success in that case. Invalid
source handles, capacity failures, and overflow are API failures instead. Messages
are deterministic in detection order, with static borrowed codes/help, static or
caller-buffer-backed prose and snapshot-scoped locations. The driver orders findings through `diagnostic.compare`
before display. No terminal writes, package lookup, or target policy.

Scanning uses stack state, caller buffers, and read-only standard Unicode tables.
It performs no direct allocations, caches nothing, and does not use the context
allocator; `scan_growing` may invoke the caller's storage callbacks.
Cancellation is between calls. Source snapshots must not be destroyed concurrently.
Parser input normalization owns synthesized semicolons and line-continuation
validation; this interface preserves raw newlines and explicit separators.

`core:unicode` supplies identifier character categories, and `core:unicode/utf8`
supplies decoding. Test-only memory/testing dependencies verify allocation freedom,
source coverage, malformed recovery, deterministic sizing, and all byte values.

Reachability and dead-code elimination are default, first-class compiler capabilities. Lexing preserves every source lexeme and its provenance; it never guesses semantic liveness or suppresses required lexical errors.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
