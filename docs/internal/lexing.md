# Lexical milestone

Reachability and dead-code elimination are default, first-class compiler
capabilities. This milestone preserves every source lexeme, directive/tag marker,
comment, conditional declaration, and error location for downstream analysis.
No semantic liveness decision is made by the lexer.

## Implemented boundary

The lexer provides allocation-free measurement and scanning into caller-owned
arrays, complete source byte partitioning, explicit EOF, and structured findings.
It recognizes keyword/symbol vocabulary, Unicode identifiers, numeric token forms,
nested comments, BOM/newline trivia, rune/quoted/raw/triple-delimited strings,
encoding errors, and malformed token recovery. Tests cover every byte value and
deterministic mixed-byte inputs in addition to readable examples.

The implementation is original. Semantic spelling facts and edge cases were
checked against the installed compiler, the
[official language overview](https://odin-lang.org/docs/overview/), and
[compiler tokenizer vocabulary](https://github.com/odin-lang/Odin/blob/master/src/tokenizer.cpp).
No upstream source code or fixtures are vendored. Installed compiler experiments
are the authority when documentation/tooling and observed behavior differ.

Based integers preserve hexadecimal-looking digit runs even when the selected
base rejects those digits later. Exponents similarly preserve their token spelling.
Empty base prefixes and float bit-pattern widths have lexical errors. Unicode
escape numeric validity and multiline indentation are separate from lexical
delimiter recognition. Corpus cases exercise compiler acceptance/rejection and
runtime values; unit tests exercise our raw token/ownership contract.

## Remaining sequence

The raw token stream does not synthesize semicolons or apply continuation rules.
Parser input normalization and literal decoding are implemented as separate seams;
see `parser-input.md`. Structural declaration outlines and selected expression/type
grammar now consume normalized tokens; see `syntax-outlines.md`, `expressions.md`,
`postfix.md`, `types.md`, `aggregates.md`, `procedures.md`, and `bodies.md`.
Conditional header context is covered in `conditionals.md` and loop headers
in `loops.md`. Switch headers/cases are covered in `switches.md` and label
attachment in `labels.md`. Polymorphic signatures and constraints are covered in
`polymorphic-procedures.md`; record headers and unnamed fields are covered in
`record-headers.md`. Matrix/bit-set/bit-field syntax is covered in
`specialized-types.md`; aggregate header tags are covered in `aggregate-tags.md`.
Expand remaining
control-flow statements and type/header forms with source-preserving
recovery. Preserve these as
explicit tested seams instead of adding typing or liveness guesses to lexing.

There is no compiler CLI or end-to-end compatibility claim. Reference and harness
validation check independent expectations; lexer tests are not a substitute for
candidate-versus-reference compilation. Reachability analysis should be introduced
with semantics/IR as planned in `reachability.md`, before code emission work.
