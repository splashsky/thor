# Platform filesystem capabilities

Driver-injected source discovery and loading live in `src/platform/files.odin`
behind the `File_System` value, so front-end components keep their no-I/O
seam while the driver (and later the linker) can enumerate directories, load
source bytes, and identify files deterministically.

## Operations

- `list_directory(path, entries, name_pool)`: one directory level into caller
  buffers. Names sort by bytes, so enumeration order is identical on every
  platform and run. Dot entries never appear. Symbolic links are never
  followed, so walks cannot loop through them. When either caller buffer
  fills, listing stops with `Too_Many` and the recorded prefix stays valid
  and sorted.
- `read_file(path, out)`: exact bytes into the caller buffer. End of file is
  clean termination (`io.Error.EOF` maps to success, never `IO`). A file
  larger than the buffer — including one that grows past the buffer while
  reading — fails `Too_Large` rather than truncating.
- `canonicalize_path(path, out)`: absolute identity with forward separators
  into the caller buffer. Byte-exact apart from separators: no case folding
  and no extra symlink resolution. Canonicalizing an identity is stable
  (idempotent), which the test asserts directly.
- `hash_bytes(data)`: FNV-1a over 64 bits for change detection. Known vectors
  pin the algorithm: empty input hashes to `14695981039346656037` and `"a"`
  to `12638187200555641996`. Deterministic across runs and platforms; never
  a security or identity claim.

## Failure model

`File_Error` has six values and fails closed. Missing paths report
`Not_Found`. Exhausted caller buffers report `Too_Large` for bytes and
`Too_Many` for entries. Empty paths report `Invalid_Path`. Every other
operating-system failure — permissions, allocation, device errors — reports
`IO`. There is no retry, fallback, or partial-success mode: a failed call
leaves the caller buffers holding only the documented prefix, if any.

## Ownership

Every operation takes caller buffers and never retains them. Adapter-internal
allocations (directory reads, absolute-path resolution) release before
returning: each `os.File_Info` clone frees through `os.file_info_delete`
(names alias their `fullpath` allocation, so exactly one free per entry),
and resolved paths delete after copying into the caller buffer. The test
suite runs under the runner's memory tracker with per-test scratch
directories (the runner executes tests on parallel threads), and a recursive
`remove_tree` helper leaves no generated files behind.

## Dependencies

`config/architecture.json` declares `platform: ["core:io", "core:os"]` for
sources and `["core:os", "core:testing"]` for tests. `core:io` contributes
only the `EOF` discriminant; no streams or readers cross the seam.
`default_file_system` wires the real adapter; tests exercise both the
procedures and the wired value.
