# Owned package inputs and import policy

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Import records preserve source
order, spans, and provenance; collection alone authorizes no loading,
checking, retention, or removal.

## Implemented boundary

The driver now assembles owned package inputs from caller-supplied files
through `assemble_package`, without touching the filesystem. Files keep
caller input order, imports keep outline order, and every traversal runs
in index order, so repeated runs over the same inputs produce identical
records and findings. Package clause names borrow snapshot text; import
paths decode into a caller text pool; imports, internal edges, findings,
trail marks, and path normalization all live in caller arrays whose
exhaustion fails the composition without hiding collected findings.

Clause consistency is enforced per directory against the directory's first
named file. Only locally certain collisions are reported: repeated
explicit aliases (`PKG002`) and repeated paths without aliases (`PKG003`),
whose derived names are necessarily equal. Mixed named/unnamed sharing and
unnamed cross-path collisions need the imported packages' clauses and stay
downstream, as do path existence, loading, visibility, and use checking.
Unused and external imports are never errors here; they are liveness
inputs for later stages. Internal edges resolve explicitly relative paths
lexically against supplied directories, with the lowest-index file as each
directory's representative. Import cycles fail with `PKG004` at the closing
import, one report per participating file in index order, through iterative
depth-first search that never grows the call stack. Undecodable paths are
skipped under the existing lexer finding or a `PKG005`; no edge or
duplicate verdict may rest on unknown bytes.

Eight driver tests cover collection order and decoding, both collision
rules, allowed alias sharing, per-directory mismatch, two-file cycles,
unused and external imports, and buffer exhaustion. Three corpus additions
record the reference's alias collision, package mismatch, and cyclic
importation with exact positions.

Name resolution, import visibility, file selection, build tags, discovery,
loading, and search paths remain open package work; semantic checking owns
all name, type, and use decisions with explicit provenance.

## Evidence

Reference probes establish every boundary: alias collisions and sharing,
unnamed duplicates, unused imports, `using import` rejection, per-directory
clauses, and cyclic importation. Local system-compiler probes and the
[official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
provide grammar evidence. No upstream implementation or fixtures were copied.
Reference identity is `dev-2026-10-nightly:84bc3fc`. Verification passes 18
component checks, 404 compiler tests, 25 tooling tests, and 879 reference
cases. Raw evidence stays in ignored artifacts. Candidate compatibility
remains unmeasured; no compiler CLI, semantic checker, or emitter is supplied
here.

## Next sequence

Implement file and build-tag selection with configured feature and style
policies, then route discovery, import resolution, and compile-time file
access through driver-injected platform capabilities with canonical
identities, digests, and deterministic ordering. Keep filesystem access
behind the platform seam and lookup separate from it.
