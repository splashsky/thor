# source contract

## Public values

- `File_ID`: a session-scoped source identity. Zero is invalid. The driver assigns
  distinct increasing IDs in source input order; the package does not allocate IDs.
- `Span`: a half-open byte interval with a file identity. Bounds satisfy
  `start <= end <= byte length`; empty spans locate insertions, including EOF.
- `Snapshot`: an opaque owning handle. Nil is empty. Never forge a handle,
  reinterpret its representation, or use a copied handle after destruction.
- `View`: immutable borrowed `file`, `name`, `text`, and `line_count` metadata.
- `Position`: one-based `line`, Unicode scalar `column`, and `byte_column`.
  Columns count tabs as one scalar, combining marks individually, and a valid
  UTF-8 BOM as one scalar. They are not terminal cell or grapheme measurements.
- `Error`: explicit validation/allocation outcomes. `None` means success.

## Operations

| Operation | Inputs and result |
| --- | --- |
| `create_snapshot` | Nonzero ID, nonempty name, source bytes in a string, explicit allocator; returns an owned snapshot or nil and an error |
| `destroy_snapshot` | Pointer to the owning handle; frees all storage and zeros the handle; nil pointer or nil handle is harmless |
| `view` | Live handle; returns immutable metadata borrowed until destruction |
| `validate_span` | Live handle and span; checks identity and byte bounds without requiring UTF-8 boundaries |
| `locate` | Live handle and byte offset including EOF; returns a position, rejecting offsets inside valid multibyte scalars |
| `line_span` | Live handle and one-based line; returns the line's source byte range without its LF or CRLF terminator |

Creation copies the name and bytes and builds a line-start index. Arbitrary bytes
are preserved; encoding acceptance belongs to the lexer. LF advances the line;
CR alone does not. CRLF remains present in the snapshot, including its offsets.
An empty file and the empty suffix after a trailing LF each have a line. Invalid
UTF-8 bytes count individually for location mapping and can be diagnosed by byte.

Only creation allocates: its allocator must support allocation and individual
free, remain valid through destruction, and return correctly sized aligned
storage. Every creation failure releases partial state. Nil allocation results
are failures even if an allocator omits an error. `Too_Large` rejects a line
index whose allocation size cannot fit a host integer. Destruction uses the same
allocator, whose free operation must succeed. Other operations neither allocate
nor inspect ambient context. Borrowed text is not mutable storage.

The driver owns each snapshot for its compilation session and destroys it after
all diagnostics and IR source references are released. Queries may run concurrently
against a live immutable snapshot; destruction requires exclusive ownership.
Cancellation is between calls. Operations have no cancellation callback, I/O,
or writes to borrowed input buffers; creation and destruction call the supplied
allocator. Loading bytes is an injected platform operation.
No filesystem access, process launch, terminal output, or target policy.

`core:mem` supplies the explicit allocator contract and `core:unicode/utf8`
supplies scalar decoding. `core:testing` is a test-only dependency. Allocation
failure injection, source ownership, newline/encoding boundaries, EOF, and
reference-observed positions are covered by component tests.

Source snapshots preserve bytes and locations for all input, including declarations later found unreachable. Reachability and dead-code elimination are default, first-class compiler capabilities; they do not authorize source mutation or premature pruning.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
