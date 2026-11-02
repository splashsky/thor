# thor command contract

The `thor` component is the executable command surface. It owns
argument parsing, file input, finding rendering, and process exit
codes. It performs no language analysis of its own: checking
runs through the driver composition entry points, and rendering
reuses `diagnostic` message data.

## Responsibilities

- Read owned process arguments through `platform`, then parse them into a command (`check` with a source path,
  or bare `version`), plus flags for `check`. Anything else is
  a usage error. Windows arguments are decoded from the UTF-16 command line
  before parsing, and are released before process exit.
- Read source through the injected `platform` `File_System` only.
  Directory discovery uses the driver and its explicitly injected
  source suffix. No other file or process access.
  The `version` command touches neither.
- Run the driver front path (snapshot, scan, normalize,
  outline, discharge, declaration checking) over the file bytes.
  Declaration checking runs only on complete units with no
  errors and appends source-ordered findings. The command owns the parsed-unit
  artifact through checking, allowing discharged expression, type and body regions
  to be reused before it is destroyed.
- Resolve the tool host's operating-system and architecture
  words for the check description (documented compatibility
  default mirroring the reference's host-default target).
  The driver itself takes the description as explicit input
  and never infers it; unknown hosts resolve to empty words,
  which mint no configuration names.
- Render every finding to stderr and exit nonzero when any
  finding is an error or the pipeline cannot complete.
- Standard output carries no findings in `check` mode; in
  `version` mode it carries exactly the version line.
- `--json-errors` (also `-json-errors`) selects the reference
  `-json-errors` stream shape: severity words, byte offsets
  with scalar-based start columns and byte-length end columns for
  single-line spans; multiline spans use their start column as the end column.
  Primary messages, `\tat`
  label locations, and verbatim notes. Help text is omitted:
  no probed reference stream carries it. Clean runs emit
  zero bytes. Shape parity is structural; message wording
  and span conventions converge slice by slice.
  Primary messages split at line feeds, trim trailing space, tab, carriage
  return and NUL, and stop at an empty line, matching the reference's
  structured output. An empty line also suppresses later labels and notes.
- `-file` selects file input explicitly; it can occur before or after
  the JSON flag. The file-check path also accepts an explicit file
  without that flag. Directory input checks one unqualified regular
source only when the driver proves its simple entry and absence of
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
A failed semantic proof may still publish grammar diagnostics when the driver
proves conservative single-file source selection and discharge completes with
renderable source errors and no literal-decoding errors. Otherwise a failed proof, missing build suffix, or multiple files
fails as a tool failure. This grammar-only path never authorizes success.
Skipped semantic declarations never authorize success. When checking has already
reported a source error, those findings are retained and rendered with an
incomplete result; otherwise a skipped declaration is a tool failure.

## Contract

- Exit codes, stable: 0 means checked clean, 1 means findings
  or a tool failure (unreadable file, exhausted buffers),
  2 means unusable arguments. `version` always exits 0.
- Units: file sizes in bytes; input limit is 1 MiB and
  findings are capped at 2048 per run. Ranges: empty files
  check clean; files over the limit fail as tool errors,
  never as language findings.
- Lifetimes and ownership: the caller `main` owns the process
  allocator; `check_text` borrows the file bytes and returns
  an owned `Check_Bundle` (snapshot, findings) valid until
  `check_free`. Directory discovery borrows caller-owned path and
  content buffers through checking; rendered output is caller-owned.
- The optional `check_text` package suffix is borrowed for the call.
  Empty selects file checking; nonempty requires the directory-source
  proof and rejects unchecked semantic declarations. Command builds
  receive the suffix through `THOR_SOURCE_SUFFIX` build metadata;
  absent metadata cannot authorize directory checking.
- Failure behavior: an `Insufficient_Buffers` stage result or
  any `Error` other than findings becomes exit 1 with a
  one-line stderr note naming the stage. Findings never mask
  tool failures: a tool failure exits 1 without rendering
  partial findings as success. Incomplete discharge caused by a
  parser API error or exhausted buffers is a tool failure.
- Determinism: findings render in stage order (lexical,
  input, outline, discharge), each in emission order, with
  declaration findings merged in source order last. No
  wall-clock, thread, or locale input reaches the output.

## Non-goals

Declaration checking covers single-name file-level value
declarations with literal, identifier, and operator values;
calls, selectors, composites, multi-value declarations, and
procedure bodies stay unchecked with no findings until later
slices through this same surface. No output file is written
in `check` mode.
