# diagnostic contract

## Public values

`Severity`, `Label`, and `Message` carry structured findings. `Entry` adds a
session-scoped emission `sequence` for ordering. `Render_Error` distinguishes
invalid messages, invalid source references, insufficient output capacity, and
integer size overflow from success (`None`).
`Reference_Record` pairs a message with its borrowed source snapshot and the
reference EOF display convention.
`Budget` tracks an emission-order error limit, the number of accepted errors,
and whether the first error beyond that limit has stopped publication. Its
limit is a positive `int`, measured in findings before sorting or merging.

The producer owns every string and slice through sink consumption; consumers
borrow them read-only and copy before retention. Codes are stable condition
identifiers, with nonempty ASCII letters/digits/underscore/hyphen/dot spelling.
The main message and each note must be nonempty. Label text may be empty:
location-only labels (such as a redeclaration's previous site) render as a
bare location, matching the probed reference shape. Help is optional.
No identity, version, implementation progress, or terminal styling is inserted.

Source spans follow the source contract. An all-zero primary span denotes a
non-source driver finding. Labels always identify source spans. The driver keeps
all referenced snapshots alive and immutable throughout consumption/rendering.
For `PAR150`, the primary span identifies the preceding token and the finding's
location is its end; retaining the token is necessary for reference byte-column
calculation. Other primary spans identify the finding directly.

## Operations

| Operation | Contract |
| --- | --- |
| `validate` | Checks severity, code, nonempty main/note messages, and structural span rules without resolving snapshots; label text may be empty |
| `compare` | Returns -1/0/1 by file input order, start byte, severity (error/warning/info), code, then emission sequence |
| `budget_accept` | Accepts a finding severity in emission order, updating a borrowed budget; nil means unlimited |
| `measure_text` | Validates message and resolves all source locations, returning exact UTF-8 output byte count or zero and an error |
| `render_text` | Writes into a caller-owned byte buffer after a validation/measurement pass; returns bytes written or required capacity on `Insufficient_Buffer` |
| `reference_offset` | Returns the reference tokenizer's effective byte offset for a finding in the supplied source text |
| `reference_column` | Returns the reference tokenizer's display column for a finding and its resolved scalar column |
| `reference_position` | Resolves the reference line and column of a finding against a live snapshot, including token-end byte counting |
| `measure_reference_text`, `render_reference_text` | Measure or write one finding in reference text presentation, including excerpts and notes |
| `measure_reference_json`, `render_reference_json` | Measure or write an ordered record batch in reference JSON presentation; an empty batch writes no bytes |

`compare` requires validated entries. File IDs follow source input order; the
driver assigns unique emission sequences within each batch. Source-less findings
sort before source findings. No pointer addresses or hash iteration affect order.
The comparator does not mutate or sort the caller's collection.
With a non-nil budget, errors increment `errors` until `limit` is reached.
Warnings and information do not consume the limit and remain accepted until
the next error sets `stopped`; afterward all severities are rejected. The caller
supplies valid severities and a valid initial budget, owns its exclusive mutable
access, and may copy it to roll back a failed producer call. The operation
allocates nothing, performs no I/O, and is deterministic; cancellation is
between calls.

The text format is `name(line:column): severity [code]: message` followed by a
newline. Driver findings omit the location. Labels follow on indented lines with
their locations, then `note:` and `help:` lines in producer order. A label with
empty text renders as a bare indented location with no trailing separator. Names are
provided metadata, not filesystem lookups. All ranges, including ends, must
resolve to the stated snapshot and scalar boundaries; missing or ambiguous file
IDs fail. Newline, terminal control, directional formatting, and malformed UTF-8
bytes in text are escaped as uppercase `\\xHH` bytes. Ordinary Unicode is retained.
Rendering is plain text and does not emit color or access a stream.

Reference text presentation crops long excerpts by terminal-cell widths and
positions carets by grapheme boundaries. A grapheme's width is the normalized
East Asian width of its first scalar, as measured in the selected reference.
The optional `unix_positions` argument to reference text measurement and
rendering changes source prefixes from `name(line:column) ` to
`name:line:column: ` without changing excerpts. It defaults to false. Unix
positions with generic semantic presentation return `Invalid_Message`; the
special reference-form semantic codes continue to use reference presentation.
For `PAR148`, the displayed column is one less than the tokenizer position,
while the excerpt caret remains anchored to the unchanged byte offset; the
independent EOF display convention also applies.
Reference JSON reports tokenizer byte offsets and source display columns
independently, including lookahead characters for lexical findings. Encoding
findings use the prior scalar column, clamped to one. Token-end findings count
bytes from the token's start column, or from the final newline within that token,
and display the resulting location as a point in both reference formats. The
ordinary text format locates the same point using source scalar columns.
`reference_position` borrows its inputs only for the call, allocates nothing,
returns source location errors, and is deterministic; cancellation is between
calls. For
multiline spans its end column is at least the starting display column.
Promoted alignment findings render their source excerpts and suggestions as
errors; unpromoted warnings retain their excerpt-free presentation.
Deprecated-import warnings are likewise excerpt-free until promoted to errors.
A reference record borrows its message and snapshot only during
the call. Semantic text uses the standard message presentation above except
`SEM060` through `SEM063`, whose false-constraint, type-cycle, generic-record
arity, and procedure-group membership findings use
reference text presentation. `SEM_SINGLE_ENUM_SWITCH` renders its location and
message only, without an excerpt or severity prefix, in either semantic mode.
`SEM_GENERIC_MISMATCH` uses reference presentation in either semantic mode;
its optional help is a reference caret annotation, displayed after the caret
in reference text and omitted from reference JSON. Generic text renders it as
help. The producer owns it under the same rules as other help text.
`SEM_NAMED_ASSIGNMENT` uses reference presentation in either semantic mode,
including any assignment suggestion in its notes.
`SEM_SCALAR_CAST` likewise uses reference presentation for incompatible scalar
cast findings.
A single-space `SEM060` note represents the
reference's blank separator: reference text renders a blank line and reference
JSON renders an empty string.

Rendering and measurement perform no allocations, require no context, and have
no I/O. The output buffer must not alias message strings, slices, or source
storage. Inputs remain immutable through both passes. Validation errors and
insufficient capacity leave the entire output buffer unchanged. Success writes
only its returned prefix. Callers own publication to stderr or a structured sink;
the driver explicitly selects presentation policy. There are no callbacks or
mid-call cancellation points. See `docs/diagnostics.md` for ordering and wording.

`core:unicode/utf8` decodes text for safe escaping. Test-only `core:mem` verifies
that rendering never uses the context allocator, and `core:testing` supplies
assertions. Cross-package tests exercise source resolution and allocator-free
rendering, invalid input, buffer sizing, severity, ordering, and escaping.

Reachability and dead-code elimination are default, first-class compiler capabilities. They preserve reference-required findings and deterministic source provenance; diagnostics must not disappear merely because code is later removed.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
