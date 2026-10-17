# thor command contract

The `thor` component is the executable command surface. It owns
argument parsing, file input, finding rendering, and process exit
codes. It performs no language analysis of its own: checking
runs through the driver composition entry points, and rendering
reuses `diagnostic` message data.

## Responsibilities

- Parse `os.args` into a command (`check`), a source path, and
  flags. Anything else is a usage error.
- Read the source file through the injected `platform`
  `File_System` only. No other file or process access.
- Run the driver front path (snapshot, scan, normalize,
  outline, discharge) over the file bytes.
- Render every finding to stderr and exit nonzero when any
  finding is an error or the pipeline cannot complete.
- Standard output carries no findings in `check` mode.
- `--json-errors` (also `-json-errors`) selects the reference
  `-json-errors` stream shape: severity words, byte offsets
  with located lines and columns, primary messages, `\tat`
  label locations, and verbatim notes. Help text is omitted:
  no probed reference stream carries it. Clean runs emit
  zero bytes. Shape parity is structural; message wording
  and span conventions converge slice by slice.

## Contract

- Exit codes, stable: 0 means checked clean, 1 means findings
  or a tool failure (unreadable file, exhausted buffers),
  2 means unusable arguments.
- Units: file sizes in bytes; input limit is 1 MiB and
  findings are capped at 2048 per run. Ranges: empty files
  check clean; files over the limit fail as tool errors,
  never as language findings.
- Lifetimes and ownership: the caller `main` owns the process
  allocator; `check_text` borrows the file bytes and returns
  an owned `Check_Bundle` (snapshot, findings) valid until
  `check_free`. Rendered output is caller-owned.
- Failure behavior: an `Insufficient_Buffers` stage result or
  any `Error` other than findings becomes exit 1 with a
  one-line stderr note naming the stage. Findings never mask
  tool failures: a tool failure exits 1 without rendering
  partial findings as success.
- Determinism: findings render in stage order (lexical,
  input, outline, discharge), each in emission order. No
  wall-clock, thread, or locale input reaches the output.

## Non-goals

P1 runs grammar-level discharge only: no name resolution,
no type checking, no semantic analysis. Those arrive in
later slices through this same surface. No output file is
written in `check` mode. Literal-value errors carry no
message text from discharge (counts only), so they fail the
exit code silently until a later slice publishes them.
