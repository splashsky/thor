# literal contract

Literal decoding consumes a live source snapshot and a token from
`lexer`. It owns value spelling rules and supplies exact target-independent
values. Parsing owns grammar; semantic analysis owns target conversion and
rounding. No compiler, language, or version identity is embedded.

## Public values and operations

- `Error` distinguishes success, invalid source/token, and insufficient capacity.
- `Text_Result` carries exact `byte_count`, `rune_value` (only for rune tokens),
  `has_errors`, and one structured value diagnostic when needed.
- `Number_Kind` distinguishes integers, decimals, float bit patterns, and an
  invalid imaginary magnitude retained as an exact component.
  `Imaginary_Axis` represents no suffix or the i/j/k axis.
- `Number` carries `base`, most-significant-first numeric `digits` (values 0..15,
  not ASCII), `fraction_digits`, `exponent_negative`, decimal `exponent_digits`,
  kind, and imaginary axis. Its slices borrow the caller's output buffer.
- `Number_Result` adds exact `byte_count`, `has_errors`, and a structured finding.

`measure_text` and `measure_number` validate/count without output arrays.
`decode_text` and `decode_number` validate/count first, then write into caller-owned
buffers. API failures and value errors leave the entire buffer unchanged; success
changes only the returned prefix. Insufficient capacity returns exact required
size. Measured numeric descriptors have empty slices; digit slices are published
only on successful decoding. Counts fit host ints because decoded bytes never
exceed the source snapshot's byte length.

Operations require a live snapshot and an authentic token from its raw lexer
artifact. Numeric decoding requires `malformed == false`; text decoding accepts
malformed tokens so independent literal-value findings can accompany lexical
findings. Operations check source identity, bounds, kind, and delimiters but do
not re-authenticate manually forged tokens. Value errors return `Error.None`,
`has_errors == true`, zero byte count, and a diagnostic. Invalid text values
report a point at the token start. Multiline delimiter and indentation failures
report a point at the first non-whitespace byte on the offending line,
distinguishing insufficient indentation from a differing spaces/tabs prefix.
Integer and float value errors report a point at the input token start, with
wording selected from the token kind and written decimal point or negative
exponent. A lexically valid imaginary token whose magnitude cannot be decoded
returns `Invalid_Imaginary_Magnitude` and its axis, without a finding.
That descriptor has zero base, byte count and fraction/exponent fields and
empty digit slices; measurement and decoding leave output storage untouched.
The driver must check both
outcomes before using a value.

## Text and numeric rules

Quoted strings decode character/byte/Unicode escapes. Octal and hexadecimal byte
escapes produce bytes, including NUL and non-UTF-8 bytes. Unicode escapes above
U+10FFFF and byte escapes above 255 are value errors. Surrogate escapes become
U+FFFD, matching the reference; runes likewise return that scalar. Rune output is
canonical UTF-8, so a byte escape above ASCII differs from its string byte spelling.

Single-backtick strings remove all CR bytes and preserve other bytes. Triple
delimiters with no LF decode their single-line content after removing CR bytes.
With LF, spaces, tabs, and CR may follow the opening delimiter before its newline;
the closing delimiter must have its own line. The closing line defines an exact spaces/
tabs prefix for nonblank content lines. Whitespace-only lines are empty; opening/
final structural newlines are excluded. CRLF becomes LF; bare CR in multiline
content is retained. Quoted multiline content decodes escapes, while raw content
preserves them.
When a triple-delimited token contains exactly one LF, its content extends from
after that LF through the remaining source bytes up to the first NUL, including
the closing delimiter. Indentation failures beyond the token are located at its
end. This matches the recorded reference's observable behavior.

Integers retain exact base digits without host-integer accumulation. Decimals
represent `C * 10^(E - fraction_digits)`, with coefficient C from returned digits
and arbitrary-length signed decimal exponent E (empty means zero). Unary sign is
grammar. Imaginary axis is separate from magnitude. Bit patterns retain exactly
4/8/16 hexadecimal digits for later target-aware interpretation. Separators are
omitted from output; every required digit run in a valid magnitude must be
nonempty and fit its base.
Nothing rounds through a host float or is constrained to a host integer. The
semantic layer still applies reference constant precision and target policies;
successful spelling decoding alone does not establish a valid typed value.

## Ownership and dependencies

No operation allocates, caches state, performs I/O, invokes callbacks, or uses the
context allocator. Source and output memory must not alias; inputs remain immutable
through both passes. Diagnostic strings are static. Callers retain source tokens/
spans alongside decoded values and keep digit buffers alive while descriptors
are used. Mutation/destruction require exclusive ownership; cancellation is
between calls. `core:unicode/utf8` supplies scalar encoding/decoding, not literal
policy. Test-only memory/testing imports verify allocation freedom, exact values,
failure atomicity, and preservation of large coefficients/exponents.

Reachability and dead-code elimination are default, first-class compiler
capabilities. Callers retain source provenance alongside values and exact magnitude;
decoding does not remove declarations or decide when the reference requires
compile-time evaluation.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
