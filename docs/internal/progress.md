# Internal implementation notes

See [Frontend remaining work](frontend-todos.md) for the ordered checklist from
the remaining grammar obligations through semantic checking, default reachability/
DCE, and the validated typed IR handoff.

Reachability and dead-code elimination must be default, first-class compiler
capabilities in every normal build mode. Correctness remains first: explicit
roots, dependency graphs, effect/trap preservation, and reference-required checking
must guide the design from semantic analysis through linking. See
`reachability.md` for the implementation plan; no liveness analysis is implemented
yet. Lexical and syntax stages preserve all source information for those analyses.

The repository has component contracts, dependency enforcement, a differential
harness, and source/diagnostic foundations. No compiler command is provided, and
the repository never forwards compilation to the reference as an implementation.

## Current status

- HEAD: foreign declaration checking closed (linkage/link_name/export/
  thread_local/static/private/require/init/fini/test/deprecated/
  disabled/cold policy with reference spans and entry/value/duplicate
  rules; empty-path statement-span reporting; post-type init/fini/
  require validation with resolved-signature rendering; foreign `"c"`
  convention default; value-position convention vocabulary with escape
  decoding; file init shape-first ordering and quote handling;
  `SEM025` findings; `SEM032`/`SEM033`).
- Reference: `dev-2026-10-nightly:84bc3fc`.
- Gates: `python tools/check.py` green; `python tools/corpus.py reference`
  1570/1570; `compare` blocked pre-existing (candidate has no `version`
  command, so message-and-span differentials substitute).
- Known flake: `import_package_mismatch_reject` fails intermittently in full
  runs; passes in isolation and on retry. History stays append-only.

## What is done (summary)

- Lexing, normalization, exact literal decoding, immutable syntax storage, and
  structural declaration outlining, each with focused ownership/failure tests.
- Grammar: expressions, postfix, types, aggregates, bodies, conditionals, loops,
  switches, labels, polymorphic/record/specialized headers, tags, prefixes,
  shared names, attributes, foreign declarations/bodies, directives (basic,
  checking, control, call-policy), unroll, procedure groups, `when` selections,
  full-unit discharge, package inputs, file selection, discovery, and request
  validation. See the per-topic notes (`lexing.md`, `expressions.md`,
  `postfix.md`, `types.md`, `aggregates.md`, `bodies.md`, `conditionals.md`,
  `loops.md`, `switches.md`, `labels.md`, `polymorphic-procedures.md`,
  `record-headers.md`, `specialized-types.md`, `aggregate-tags.md`,
  `procedure-tags.md`, `parameter-prefixes.md`, `shared-names.md`,
  `local-attributes.md`, `file-attributes.md`, `foreign-declarations.md`,
  `foreign-bodies.md`, `type-directives.md`, `basic-directives.md`,
  `checking-directives.md`, `control-directives.md`, `unroll-loops.md`,
  `call-policies.md`, `procedure-groups.md`, `attribute-groups.md`,
  `file-when.md`, `full-unit.md`, `package-inputs.md`, `file-selection.md`,
  `source-discovery.md`, `request-validation.md`, `file-composition.md`,
  `unknown-directives.md`, `lexical-audit.md`, `asm-grammar.md`).
- Semantics (Milestone 3): artifact tables, obligations/provenance, name lookup
  (`SEM001`/`SEM002`/`SEM003`), type identity, exact constants, aggregate/member
  checking (`SEM004`–`SEM008`).
- Language checking (Milestone 4): operators, strings, selection/slice/swizzle,
  casts, calls/groups, declarations, signatures, returns, conditions/loops,
  switches/branches, defer, body completion, generics/instantiation, builtins,
  foreign selection, and file-level composition (`SEM009`–`SEM031` plus group,
  gate, and conversion shapes). See `operator-checking.md`,
  `select-checking.md`, `cast-checking.md`, `call-checking.md`,
  `declare-checking.md`, `signature-checking.md`, `return-checking.md`,
  `statement-checking.md`, `body-checking.md`, `polymorphism-checking.md`.
- Each slice landed with reference probes, focused tests, corpus regressions,
  and a HEAD-baseline exit differential with zero crashes; deltas and open
  items were recorded per slice.

## History

The per-slice log that used to live in this file is preserved in git history
(`git log -- docs/internal/progress.md`). Do not re-append slice narratives
here; record new slices in their topic note and in `frontend-todos.md`.

Next: the remaining frontend items per `frontend-todos.md` (20 boxes). Choose
and document the first explicit target/ABI before encoding machine code. Extend
the corpus with each semantic addition. Keep accepted public contracts narrow;
add APIs only when ownership and failure semantics are testable.
