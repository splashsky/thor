# Differential corpus

Reachability and dead-code elimination are default, first-class compiler
capabilities. Liveness fixtures must prove both removal of dead work and retention
of required effects, roots, diagnostics, and compile-time evaluation.

All fixtures are original, minimal programs for behavioral comparison. The
manifest is authoritative: positive checks, static rejections, and executable
programs with exact process expectations. Paths are package directories, so
multi-file and local-import cases exercise package compilation too.

Run `python tools/corpus.py reference` to validate expectations independently.
Run `python tools/corpus.py self-test` to validate both harness paths with the
reference. Run `python tools/corpus.py compare --candidate <path>` for a distinct
compiler. Use repeated `--case <id>` arguments for a focused regression.

Text expectations encode UTF-8 bytes, including final line endings. Programs
must emit the same bytes on the selected host; no runtime normalization applies.
Compiler diagnostic fragments identify the intended negative condition; complete
compiler streams still participate in differential comparison. See
`docs/compatibility.md` for normalization and evidence rules.

An optional `library_root` names a fixture-local directory. Each compiler receives
that relative path as `ODIN_ROOT` in the fixture working directory.

Source-location cases request structured errors and assert byte offsets plus
one-based lines and scalar columns on the same diagnostic as the intended message.
The reference can report column zero for an end-of-file diagnostic after a newline;
structured expectations retain that value exactly.
Successful checks can assert warnings; `diagnostic_severity` binds error/warning/info
to that same source diagnostic. Exit status and complete streams remain separate
requirements, including warning promotion and unrelated findings.
They distinguish Unicode scalar columns from byte columns and terminal tab stops.

`literal_raw_lines` contains intentional CR/CRLF bytes and has a binary Git
attribute so checkout line-ending conversion cannot change the test input.
