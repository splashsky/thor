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
| `#!` on a later line | Exit 0: still a line comment |
| Deeply nested `/* /* /* */ */ */` | Exit 0 |
| Space between call name and `(` | Exit 0 |
| Form-feed control character | Exit 1, `Illegal character` (offset 32); the candidate reports `LEX011` at the same position |
| Explicit `;` detaching `else` from `if` | Exit 1, `'else' unattached to an 'if' statement` (offset 49); the candidate reports `PAR054` at the same span |
| Raw CR inside a `"` string | Exit 1, `Invalid string literal` (offset 18); the candidate reports `LEX008` at the same span |
| 5000-digit integer literal | Exit 1, numeric conversion diagnostic at the deferred use (offset 5040); the candidate fails the check pipeline closed with no finding (capacity delta below) |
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
invalid-UTF-8 sources. A second battery adds seven more: later-line
shebang, nested block comments, and spaced calls check clean; form-feed
control bytes, detached `else`, raw-CR strings, and a 5000-digit literal
reject with pinned positions. Existing lexer and normalization suites already
cover allocation freedom, source coverage, malformed recovery,
deterministic sizing, and all byte values, so no new unit tests were
added for unchanged behavior.

## Literal capacity cliff

Integer literals around 500 digits convert with full diagnostics, but a
5000-digit literal fails the check pipeline closed (`thor: check pipeline
failed`, exit 1, no finding) where the reference reports the numeric
conversion diagnostic. Both sides reject; only the finding is lost to
capacity. The corpus pins the reference shape
(`lex_long_literal_capacity_reject`); raising the decode/evaluation
budgets is deferred to a measurement-first optimization slice, never a
correctness fix.

Verification passes the full gate green, plus 9/9 new reference cases on
the focused run (corpus now 1061 cases). No compiler CLI or emitter
change is supplied here.

## Open work

Whole-file build-tag selection (`#+build` policy) and import resolution
stay driver policy outside this audit. Diagnostic wording for lexical
failures remains repository prose with matching failure partitions.

Adjacent gaps this audit probed but deliberately leaves to their own
boxes: file-scope `#assert` evaluation (the candidate fails closed and
silent where the reference checks; body asserts are unevaluated too) belongs
to the builtins box, and attributed file-level declaration recording
(the outline attaches across newlines identically, but uses report
`SEM025`) belongs to the attributes box. Neither is a lexical edge.
