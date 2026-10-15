# Internal implementation notes

Reachability and dead-code elimination must be default, first-class compiler
capabilities in every normal build mode. Correctness remains first: explicit
roots, dependency graphs, effect/trap preservation, and reference-required checking
must guide the design from semantic analysis through linking. See
`reachability.md` for the implementation plan; no liveness analysis is implemented
yet. Lexical and syntax stages preserve all source information for those analyses.

The repository has component contracts, dependency enforcement, a differential
harness, and source/diagnostic foundations. No compiler command is provided, and
the repository never forwards compilation to the reference as an implementation.

The raw lexical milestone is implemented: measurement/scanning into caller-owned
arrays, complete source spans and trivia, keyword/symbol recognition, Unicode
identifiers, literal token forms, nested comments, encoding checks, and structured
lexical diagnostics. Lexer tests cover all byte values, repeatable mixed inputs,
buffer failure atomicity, and allocation freedom. See `lexing.md` for scope and
the parser/literal-decoding sequence.

Parser input normalization and exact literal decoding are implemented. Normalized
tokens preserve raw origins and synthesized separator provenance, with continuation
checks and atomic output sizing. A dedicated literal component owns text/rune
values and target-independent base/coefficient/exponent descriptors. Its numeric
representation avoids host integer/float rounding and retains caller-owned digits.
Value diagnostics, raw/multiline newline rules, exact indentation, surrogate
replacement, and header comment/tag behavior have focused tests and corpus cases.
See `parser-input.md` for scope and remaining parsing work.

Immutable syntax storage and structural declaration outlining are implemented.
Trees copy tokens/nodes behind opaque ownership, validate preorder/containment,
and expose allocation-free value queries and child/sibling traversal. Outlines
record package/import/name/type/value structure, preserve other regions and raw
origins, report deterministic structural errors, and propagate upstream errors.
All declarations and conditional bodies remain available for default, first-class
reachability/DCE. Expression/type/statement grammar is not yet parsed: region
presence or a structurally clean outline cannot authorize compilation. See
`syntax-outlines.md` for validation, scope, and the next grammar milestone.

Source snapshots own copied names/bytes and line indexes behind opaque handles.
They validate bounds and map offsets to scalar and byte columns, including EOF,
CRLF, BOM, combining marks, and malformed bytes. Allocation-failure injection
covers cleanup at every allocation point. Immutable queries do not allocate.

Structured messages validate their stable codes and source references, compare
by explicit deterministic keys, and render into caller-owned buffers without
allocation or I/O. Rendering includes secondary locations, notes, help, severity,
and control-byte escaping. Buffer or validation failure does not publish partial
output. The component text format is independently tested; it is not yet wired
to a compiler CLI or asserted as reference-compatible presentation.

Reference and self-test reports validate corpus expectations and harness behavior
only. Candidate compatibility remains unmeasured until a distinct compiler is
supplied. The corpus is a seed, not exhaustive evidence of language compliance.

Next parse expression/type/statement regions and attach attributes/directives with
focused grammar and recovery tests before semantics and typed IR.
Choose and document the first explicit target/ABI before encoding machine code.
Extend the corpus with each semantic addition. Keep accepted public contracts
narrow; add procedures when their ownership and failure semantics are testable.
