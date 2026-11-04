# thor command contract

The `thor` component is the executable command surface. It owns
argument parsing, presentation of rendered findings, and selection of process
exit codes. It performs no language analysis of its own: checking
runs through the driver composition entry points, and rendering
is provided by `diagnostic`.

## Responsibilities

- Read owned process arguments through `platform`, then parse them into a command (`check` with a source path,
  or bare `version`), plus flags for `check`. Anything else is
  a usage error. Windows arguments are decoded from the UTF-16 command line
  before parsing, and are released before process exit.
- Inject the platform console for ordered, byte-exact stdout and stderr writes
  and process exit; the command does not directly perform operating-system I/O.
- Inject the `platform` filesystem and environment into the driver package
  composition entry, together with the configured suffix, library root,
  host-default target and collection flags. File input is acquired by the
  driver's source composition entry through the injected filesystem, with the
  environment, library root and collection flags injected for import resolution. The command
  retains each owned result only through rendering and then destroys it.
  The `version` command touches neither capability.
- Resolve the tool host's operating-system and architecture
  words for the check description (documented compatibility
  default mirroring the reference's host-default target).
  The driver resolves and validates the corresponding target description;
  empty, unknown, or unconfigured words cause a tool failure and nonzero exit.
- Render every finding to stderr and exit nonzero when any
  finding is an error or the pipeline cannot complete.
- Directory and single-file findings share text and JSON rendering. Parse-phase
  text excerpts are cropped around the finding with reference ellipses and
  adjusted carets, with a trailing marker when a span continues past the
  displayed line or window. Trailing whitespace is trimmed. `PAR148` uses the parser's preceding-byte display position without
  changing its stored byte offset. Semantic findings retain diagnostic text
  presentation.
- Standard output carries no findings in `check` mode; in
  `version` mode it carries exactly the version line.
- `--json-errors` (also `-json-errors`) selects the reference
  `-json-errors` stream shape: severity words, byte offsets
  with scalar-based start columns and byte-length end columns for
  single-line spans; multiline spans use their start column as the end column.
  Directory parse findings marked as EOF points use the driver's reference
  column convention, including column zero after a final newline.
  Primary messages, `\tat`
  label locations, verbatim notes, and parser alignment suggestions. Other help
  text is omitted. Clean runs emit
  zero bytes. Shape parity is structural; message wording
  and span conventions converge slice by slice. Primary messages split at
  line feeds, trim trailing space, tab, carriage return and NUL, and stop at
  an empty line, which also suppresses later labels and notes.
- `-thread-count:<n>` (also `--thread-count:<n>`) accepts the reference's
  integer spellings. Positive values retain the sequential parse policy;
  numeric arithmetic wraps to 64 bits, and decimal exponents above 512 are
  invalid. Zero and signed-negative results emit the reference warning and continue. Missing,
  malformed, or repeated flags emit the reference flag error and fail.
- `-max-error-count:<n>` (also `--max-error-count:<n>`) selects a positive
  error limit, default 36. It accepts the same reference integer spellings and
  64-bit arithmetic as `-thread-count`. Missing, malformed, repeated, and
  nonpositive values emit the corresponding reference flag error and fail.
  Findings are counted in emission order before sorting and merging; warnings
  do not consume the limit. Text and JSON use the same retained records, and
  JSON `error_count` counts those records after merging.
- `-warnings-as-errors` (also `--warnings-as-errors`) promotes warnings to
  errors. Parser warnings are promoted at emission, before the error budget,
  and use the reference's syntax-error text and excerpt. A repeated flag or
  nonempty parameter is an argument failure.
- `-no-entry-point`, repeated `-define:name=value`, repeated
  `-custom-attribute:name[,name...]`, and `-integer-division-by-zero:mode`
  accept one or two leading dashes. Definitions and attributes are borrowed
  from the process argument storage through the checking call. The division
  mode is case-insensitive and must be `trap`, `zero`, `self`, or `all-bits`.
  The flag parser reports invalid names, missing values, and duplicates before
  loading sources. Recognized argument errors are emitted in argument order,
  followed by the vet-packages prerequisite error when applicable. Validation
  scratch borrows argument bytes only during the command and is then released;
  allocation failure is reported as a tool failure.
- `-strict-style` and `-vet` with its named variants select parser and checker
  style policies. `-vet-packages` restricts vet checks to named packages;
  `-vet-unused-procedures` requires it. Repeated individual flags and
  nonempty parameters to boolean flags are rejected.
- `-collection:name=path` configures a named collection relative to the
  process working directory, with reference flag validation in both directory
  and file modes.
- Collection roots `base`, `core`, `vendor`, and `shared` are relative to
  `ODIN_ROOT` read through the injected platform environment. If the variable
  is absent or empty, `THOR_LIBRARY_ROOT` build metadata supplies the root.
  A missing or invalid root is a tool failure, never an inferred path.
- The opt-in retained-coverage argument test runs the same argument parser and
  rejection renderer without loading source or invoking a checker. It reports
  explicit argument rejections and authenticated thread-count warnings, not
  unknown arguments, allocation failures, or other successful parsing.
  Warnings are carried before later source diagnostics. Arguments and output are call-borrowed; the
  bounded output buffer must hold all diagnostics. Overflow fails the test
  rather than publishing a truncated result. The test does not alter the
  command's production argument handling.
- `-file` selects file input explicitly; it can occur before or after
  the JSON flag. The file-check path also accepts an explicit file
  without that flag. After a clean graph parse, directory input checks one
  selected source with no explicit imports only when the driver proves its
  simple entry and absence of
file tags, polymorphic markers, bit sets, using, imports, and foreign
tokens. For the assertion forms, the entry is the only file declaration and
every hash belongs to its body. One proven body contains only direct empty `#assert` calls, single named boolean
literal calls, or calls with `nil` or a boolean, integer, float, rune, string,
or raw-string literal followed by an optional direct string or raw-string
literal, optionally parenthesized up to 64 times, including multiline literals with ASCII text and line-feed, carriage-return
or tab whitespace, and no hashes elsewhere. When the first operand is non-boolean, the
ignored second operand may also be an identifier, integer, or rune. Literal
spellings contain only printable ASCII without backslashes except for that
multiline-message whitespace. Call spans contain no non-ASCII bytes or line
breaks outside a multiline message; empty, named, and non-boolean calls
otherwise contain only printable ASCII. Non-boolean literal condition
spellings are at most 1024 bytes, and float conditions contain no exponent marker.
The same body proof also accepts `==` or `!=` between single decimal digits,
with exactly one space on each side of the operator and the same optional
direct-message restriction.
An ASCII-only source is also proven when its entry body consists of one
unannotated single-name boolean literal constant and one direct `#assert` of
that name, in either order. The name is at most 1024 bytes, cannot be `_`,
`true`, or `false`, and the assertion call is printable ASCII.
A separate ASCII-only form accepts an empty entry and one empty procedure
literal with a single named parameter of at most 64 bytes using one of `#no_alias`,
`#by_ptr`, `#no_capture`, or `#any_int`, over a driver-proven builtin,
`^int`, `[^]int`, `[]int`, single-digit `[N]int`, or `proc()` type. The four
prefixes also permit `[dynamic]T`, `[dynamic]^T`, and `[dynamic][dynamic]T`
for the driver's proven builtin element names. Up to 16 additional independent pointer-type
definitions are accepted under the driver's constrained proof and may be named
as parameter types. Its separate self-name proof admits a restricted procedure
name directly or under the documented pointer, slice, and array forms. Name, declaration, and spelling restrictions are
specified by the driver package proof; semantic checking remains required.
The procedure can instead be a bodyless procedure type with a single named or
unnamed parameter and the same type restrictions, excluding references to its
own declaration name.
For the empty procedure literal, the named parameter may instead infer its type
from a single decimal digit or direct unshadowed boolean literal, or use direct unshadowed `nil` with `#no_alias`,
`#by_ptr`, or `#any_int`; other defaults remain outside this proof.
A failed semantic proof, missing build suffix, multiple selected root files,
or explicit imports fail as a tool failure after the source phase. This
grammar-only path never authorizes success.
Skipped semantic declarations never authorize success. When checking has already
reported a source error, those findings are retained and rendered with an
incomplete result; otherwise a skipped declaration is a tool failure.

## Contract

- Exit codes, stable: 0 means checked clean, 1 means findings
  or a tool failure (unreadable file, exhausted buffers),
  2 means unusable arguments. `version` always exits 0.
- Units: file sizes in bytes. Compose and parse storage grows with the input
  using the injected allocator; source file IDs are nonzero 32-bit values.
  Windows candidate builds reserve 64 MiB for the executable's main stack;
  the operating system commits stack pages as needed.
  Ranges: empty and whitespace-only sibling files are ignored; an isolated
  source still requires an entry point. Source buffers grow through the supplied
  allocator until the read succeeds or allocation or representable size fails.
- Lifetimes and ownership: the caller `main` owns the process allocator.
  Driver results own their snapshots and findings until destruction; rendered
  output is command-owned. Command builds receive the suffix through
  `THOR_SOURCE_SUFFIX` metadata; absent metadata cannot authorize directory
  checking.
- Failure behavior: an `Insufficient_Buffers` stage result or
  any `Error` other than findings becomes exit 1 with a
  one-line stderr note naming the stage. Findings never mask
  tool failures: a tool failure exits 1 without rendering
  partial findings as success. A parser API error or exhausted buffers is a tool failure.
- Determinism: directory source findings follow the sequential-reference
  position ordering described in `docs/diagnostics.md`; single-file checking
  preserves its stage and declaration order. No wall-clock, thread, or locale
  input reaches the output.

No output file is written in `check` mode.
