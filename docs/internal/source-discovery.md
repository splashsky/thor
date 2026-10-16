# Source discovery and loading

`discover_sources` in `src/driver/discover.odin` routes one package
directory through the injected `platform.File_System`, closing the
Milestone 2 item that discovery, file access, identity, digest, and
ordering evidence must cross driver-injected platform capabilities. Lookup
stays where it was: `assemble_package` still resolves imports by pure
string matching with no filesystem access. Discovery only proves the file
set; it never resolves imports or crosses directories.

## What discovery records

For one directory and one requested suffix, the result carries:

- `root`: the canonical absolute identity of the directory itself.
- Per-file `identity` (canonical absolute path, forward separators),
  `bytes` (exact contents), and `digest` (`hash_bytes` of those bytes).
- `files` in deterministic identity-byte order, independent of whatever
  order the operating system enumerates.
- `skipped`: entries seen but not selected — subdirectories, non-regular
  entries, and names outside the suffix. Skips are counted, never silent
  in the aggregate, and never errors.
- `truncated`: caller buffers filled before enumeration finished. The
  recorded prefix stays valid; exhaustion fails closed instead of dropping
  silently.
- `error` plus `failed_path`: the first platform failure that is not
  caller-capacity exhaustion (missing root, unreadable file, I/O). The
  failing path borrows caller input or the path scratch.

An empty suffix keeps every regular file; otherwise a name must end in the
suffix bytes. Discovery is one level deep: nested directories count as
skipped, and their contents never enter the result.

## Ownership and cleanup

Every buffer is caller-owned: the file records, identity and content pools,
entry and name scratch, and path scratch. Discovery allocates nothing, so
cleanup on every path — success, truncation, or failure — is caller buffer
reuse. The failing path stays valid until the caller reuses its scratch.

## Failure taxonomy

Discovery failures reuse the platform's six-class `File_Error` and fail
closed. Missing roots report `Not_Found`, empty directories report
`Invalid_Path`, filled caller buffers report truncation rather than error,
and every other operating-system failure reports `IO`. These stay
distinguishable from the driver's source and configuration classes, which
own the mapping to diagnostics.

## Open downstream work

Search paths across directories, external import targets, and loading
files outside the discovered set (compile-time file reads) remain
downstream. Feature and style policies beyond `#+build` selection are still
open, as recorded in `file-selection.md`.
