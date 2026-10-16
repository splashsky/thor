# Import search paths and visibility

`resolve_imports` in `src/driver/search.odin` maps every assembled import
spelling to a directory identity without filesystem access, closing the
Milestone 2 search-path tail. Existence is never claimed here: the driver
proves a resolved directory later with `discover_sources`, whose failure is
the missing-path error. Every rule below comes from reference probes
against `dev-2026-10-nightly:84bc3fc`; the reference message is quoted for
each failure so wording drift stays detectable.

## Reference rule table

| Spelling | Resolution | Failure |
|---|---|---|
| `name:rest` with configured `name` | Under the collection directory | — |
| `name:rest` with unconfigured `name` | — | `Unknown library collection: 'name'` |
| `name:` empty rest, rest with `:`, absolute rest | — | `Invalid import path: '<rest>'` |
| Absolute path (`/x`, `C:/x`) | — | `Invalid import path: '<full>'` |
| Anything else, including bare words | Relative to the importing file's directory | Missing dir is a later discovery failure |
| `..` in rests and relative paths | Allowed lexically; resolved then checked | Missing dir is a later discovery failure |

Absolute detection runs before the collection split: that ordering is what
makes `C:/tmp/imp_lib` invalid with its full spelling while `C:foo` takes
the collection route and reports `Unknown library collection: 'C'`. A
`..` rest that escapes its collection (`mine:../usesite`) resolves and
then loads as a package, which surfaces ordinary package errors — observed
when a self-imported directory failed on clause mismatch instead of on the
import itself. Nested rests (`mine:mypkg/sub`) resolve and bind the last
segment (`sub`).

## Names and duplicates

The default import name is the last path segment, never the target's
package clause: a directory `other` declaring `package other_name` binds
as `other`, and `other_name` stays undeclared. Directory/file clause
consistency is enforced per directory (`Different package name, expected
'aaa', got 'bbb'`), which `assemble_package` already reports. Repeating
the same path twice with distinct aliases is accepted; repeating it
unnamed redeclares the derived name (`Redeclaration of 'mypkg'`), which
assembly already flags early as a certain collision.

## Visibility is semantic, not resolution

`@(private)` entities resolve and load normally; using one through a
selector fails where selectors are checked (`'hidden' is not exported by
'mypkg'`). Resolution therefore records no visibility verdict. That check
is a Milestone 4 selector obligation.

## Ownership and cleanup

Resolution borrows everything: imports from assembly, identities from the
caller pool, names from alias or identity bytes. Findings (`PKG008` for
unconfigured collections, `PKG009` for invalid spellings and escapes) join
the shared package message stream on the import's own span. Caller capacity
exhaustion stops resolution with the recorded prefix valid.

## Open gaps

Backslash separators inside spellings are unprobed and stay opaque bytes;
resolution splits on `/` only. Feature and style policies beyond `#+build`
selection have no reference surface yet and wait for check-command
configuration. Multi-directory packages beyond one root plus collections
are untested composition, not new semantics.
