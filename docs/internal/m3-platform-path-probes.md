# Import path observations

These observations use the Windows reference reporting
`dev-2026-10-nightly:84bc3fc` (SHA-256
`19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`).
They describe this host and filesystem, not a portable result for every
operating system.

A missing final component reported `Path does not exist`; a missing parent,
a child of a regular file, an overlong component, and `NUL` reported
`Invalid path`. A regular file and a file with a trailing dot reported
`Expected a directory for a package, got a file`. `CON`, `AUX`, `PRN`,
`COM1`, and `NUL.txt` reported a missing path. A differently cased existing
directory was found; a trailing space within a directory component changed
the result to `Invalid path`. Absolute and UNC spellings were rejected as
invalid import paths before filesystem lookup. The focused corpus records
reproducible relative spellings and exact comparisons.

On a private directory with read and traversal permission denied to the
current account, importing the directory itself reported `Unknown error
whilst reading path`, while importing its child reported `Expected a
directory for a package, got a file`. The candidate matched both results.
Permissions were restored immediately. These results depend on account and
ACL state, so they are not corpus fixtures.

An import whose decoded path begins with NUL resolves to the importing
directory in the reference. Its subsequent duplicate-package and invalid
import-name diagnostics require the package checker, rather than a directory
error classification.

The earlier corpus baseline used CRLF bytes for some ordinary source fixtures.
Fresh checkouts use LF under the repository attributes, so comparisons against
that report must distinguish changed source digests.
