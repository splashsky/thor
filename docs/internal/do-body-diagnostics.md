# `do` body diagnostic audit

The configured reference reported `dev-2026-10-nightly:84bc3fc`; its binary
SHA-256 was `19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`.
On the configured target, loop and conditional `do` bodies reject blocks and
empty statements with different syntax diagnostics. A single-line block
points to its whole span; a multiline block points to its opening brace.
Checking directives are unwrapped before selecting the invalid statement.
A valid statement on a different line reports the enclosing `if`, `when`,
`else`, or `for`, at the unwrapped statement token; an assignment points at its assignment operator. Block and empty-statement errors take precedence
over the line rule.

The `do_diagnostic_*` corpus cases cover these findings and valid bodies, with
raw reference and candidate output retained in local corpus reports. Missing
bodies and checking-directive diagnostics have separate recovery behavior and
remain to be audited independently.
