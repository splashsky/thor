# Sized boolean reference audit

The configured reference reported `dev-2026-10-nightly:84bc3fc`; its binary
SHA-256 was `19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`.
On the configured Windows amd64 target, `b8`, `b16`, `b32`, and `b64`
have sizes and alignments of 1, 2, 4, and 8 bytes respectively. Each has
a distinct identity from plain `bool` and the other widths. Untyped boolean
constants convert to each; assignments and comparisons between fixed but
different boolean types fail. Logical conjunction uses its first fixed
boolean operand, while comparisons and logical negation can convert their
boolean results to a sized or distinct boolean destination. These findings
are exercised by the `sized_boolean_*` corpus cases; exact output and raw
compiler evidence are retained in the local corpus reports.
