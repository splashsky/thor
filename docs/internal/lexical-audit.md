# Lexical, literal, and separator audit

Separators, synthesized semicolons, continuations, and multi-line
boundaries agree with the reference on every probed edge. No lexer,
normalization, or parser change was needed: the audit found the recovery
machinery already aligned.

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Lexing preserves every source
lexeme and its provenance; it never guesses semantic liveness or
suppresses required lexical errors.

## Reference probes

Reference identity is `dev-2026-10-nightly:84bc3fc` (binary SHA-256
`19E23DBE5153CBB317E3EFDAC1A43951A524E775AC9054DCB937FEC48B8F2D5B`).
All probes run `odin check <dir> -no-entry-point [-json-errors]` on a
single-file package. Every probe below agrees with the candidate on exit.

| Probe | Result |
|---|---|
| CRLF line endings throughout | Exit 0 |
| Missing trailing newline | Exit 0 |
| Doubled explicit `;;` separators | Exit 0 |
| Trailing `\` continuation at EOF | Exit 0 |
| `\` joining two lines into one expression | Exit 0 |
| Token on the same line after `\` | Exit 1, `Expected a newline after \` (offset 22); the candidate reports `PAR001` at the same span |
| Unterminated `"` string | Exit 1, `Invalid string literal` (offset 19); recovery leaves LF for the next token on both sides |
| Unterminated `/*` block | Exit 1, `Multi-line comment not terminated` (offset 32) |
| Line comment at EOF without newline | Exit 0 |
| `;` inside a raw multiline string | Exit 0: no separator is synthesized inside literals |
| `#!` first line | Exit 0: a line comment, never a directive |
| Bare CR line breaks | Exit 1, `Expected ';', got identifier` (offset 12): CR is whitespace, not a newline |
| NUL byte | Exit 1, `Illegal character NUL` (offset 20) |
| Invalid UTF-8 byte | Exit 1, file-level invalid-token error (offset 21) |
| Explicit `;` before `}` | Exit 0 |
| Call arguments across lines with trailing comma | Exit 0 |
| Line comment between `)` and `{` | Exit 0 |
| Blank lines around declarations and bodies | Exit 0 |

## Implemented boundary

No code change. Skipped separators never leak into literals or comments,
synthesized semicolons follow the statement-ending rules on both sides,
and multi-line strings, comments, and continuations keep their boundaries.
A manual exit-differential over the nine corpus cases agrees everywhere
with zero crashes; the same-line continuation and both unterminated
delimiters also agree on byte offsets with repository-worded messages.

Nine original corpus additions pin three clean checks (CRLF,
continuation joining, raw-string separators) and six intended rejections
with byte-exact positions, including byte-exact CRLF, bare-CR, NUL, and
invalid-UTF-8 sources. Existing lexer and normalization suites already
cover allocation freedom, source coverage, malformed recovery,
deterministic sizing, and all byte values, so no new unit tests were
added for unchanged behavior.

Verification passes the full gate green, plus 9/9 new reference cases on
the focused run (corpus now 1061 cases). No compiler CLI or emitter
change is supplied here.

## Open work

Whole-file build-tag selection (`#+build` policy) and import resolution
stay driver policy outside this audit. Diagnostic wording for lexical
failures remains repository prose with matching failure partitions.
