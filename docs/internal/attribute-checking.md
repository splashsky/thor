# Attribute and procedure-tag checking

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Preserve required checking,
instantiation provenance, effects/traps, and address escapes. Written metadata
never establishes roots, retention, exports, purity, or removal permission
without the selected reference's semantic policy.

## Implemented boundary

File and body checking now traverse `Attributed_Declaration` wrappers instead
of dropping them: file collection unwraps value/import/foreign attachments
(including `when`-branch children), and body walks unwrap through checking
statements to the attached local declaration. Hoisting, defer, and
initializer/post statements account for the wrapper. Declarations keep their
ordinary shapes and checking; only traversal changed.

Attribute policy (`SEM032`) validates entries in written order with
reference spans: unknown names, value shapes (string/boolean/none),
scope/target applicability (procedure, file variable, constant, body local),
`private`/`test` placement, file `static` globals, `static`+`thread_local`
combinations, `init`/`fini` conventions and arities, `require_results`
result presence, and `link`/`deprecated`/`disabled` values. Duplicates report
at the second entry within one group and at the first entry across chained
groups, matching the reference's inner-first processing. Import attributes
always report unknown. `require_results` and `deprecated` record per
procedure symbol; bare and deferred calls report the must-handle error or
the deprecation warning at the call, while assignments, conditions,
arguments, returns, and procedure-valued variables stay silent. File-level
generic signatures validate at declaration; nested checks in unused generic
bodies validate on instantiation walks. Custom attributes stay rejected
without `-custom-attribute` flags, which the check command does not accept
yet; foreign-region attribute applicability stays with foreign policy.

Procedure suffix tags (`SEM033`) validate optional-result arity over expanded
results, the boolean second result for `#optional_ok`, the allocator-error
second result (spellings ending in `Allocator_Error`) for
`#optional_allocator_error`, and their mutual exclusion. A `---` signature
outside a foreign block reports the foreign-body finding. Signatures tolerate
tags for type construction; optional-tagged types map single-value calls to
their first result and fan out normally in multi-value positions. Grammar
keeps unknown/duplicate/conflict findings. `deferred_*` signature matching
stays accepted without ABI proof.

## Evidence and semantic obligations

Five focused driver tests pin file traversal, chained-duplicate spans,
body call sites, optional arity, and deprecation warnings with exact codes,
messages, severities, and byte spans.

Eight original corpus additions (six rejections, one warning pair, one
acceptance) bind reference messages to exact LF byte offsets with severity:
file-level result-use and deprecation call sites, body deprecation warnings,
`require` on constants, file `static` globals, `static`+`thread_local`
locals, `link_name` value types, and accepted `require` variables.
Pre-existing attribute/tag corpus cases now match the reference first-error
offset on every non-flag case except file-mode `core:fmt` imports (the
candidate checks single files while the reference checks directories),
`using`-statement declarations (separate box), and parser wording/span
deltas on invalid-attachment cases. Custom-attribute cases needing
`-custom-attribute` flags stay reference-only: the candidate has no `version`
command and accepts no build flags, so the compare gate stays blocked
pre-existing and message-and-span differentials substitute.

A HEAD-baseline exit differential over the 90 attribute/tag cases shows 36
intended changes: previously silent violations now report reference-exact
findings, and previously dropped declarations (`Undeclared name: x/f`) now
declare. New `Undeclared name: fmt/s` findings in runtime fixtures are the
same file-mode/`using` methodology artifacts surfacing through newly walked
bodies, not new policy.

Verification passes `python tools/check.py` (180 files, all component and
tooling tests) and `python tools/corpus.py reference` 1528/1528. Deferred
procedure matching, configured custom attributes,
and full optional-result call mapping remain open deltas with
their owning boxes (command/coverage, calls).

## Foreign-region closure

Foreign-region attribute applicability is now closed. Attributed
foreign declarations validate through a foreign policy before shape
handling: signatures, bodies, and variables recognize entries while
rejected shapes (bare types, bodies on signatures, defaulted variables,
literals) report every entry unknown. `linkage` validates the four
kinds at the entry name (`internal` refused on foreign procedures at
the declared name); empty `link_name` reports at its name; `export`
is refused on foreign procedures at the procedure type;
`thread_local` checks the five models with notes; `static` keeps its
parameter and global findings; procedure-only names (`cold`,
`disabled`, `deprecated`, `test`, `init`, `fini`, `require_results`)
report unknown on variables; `private`/`require` check values;
duplicates and private-on-test mirror file rules. Empty import paths
report the invalid-path wording at the whole import statement (with
the `Syntax Error:` prefix only in single form). Signature-dependent
rules run after the procedure type resolves: `init`/`fini` shapes
render the resolved signature (foreign defaults to `"cdecl"`) with
the contextless rule and suggestion note, and void
`require_results` retracts its call-site flag. File `init`/`fini`
moved to the same post-type check with shape-first ordering,
quote-stripped convention comparison, and syntactic rendering for
generics (`$T` spellings kept, poly results `$`-prefixed);
written type texts render verbatim, so named aliases keep source
spelling where the reference resolves. Value-position calling
conventions validate against the reference vocabulary at
procedure-type construction (quoting the literal at its token), and
`none` bodies report at the body open while still walking.

Fourteen focused driver tests (seven foreign-policy, five
procedure/init shapes, two convention) and two semantic tests
(parameter order/counts, convention normalization) pin exact codes,
messages, and spans. Twenty corpus additions (nineteen rejections
and one escaped-convention acceptance) bind reference
messages to exact LF byte offsets with severity across
`foreign_error`, `file_attribute_error`, and `procedure_rejection`.

A HEAD-baseline exit differential shows previously silent violations
now reporting with zero regressions; message/offset differentials
substitute for the blocked candidate-compare gate. Remaining deltas:
the bare-`linkage` null-position parser grumble (exit and first
offset match), type-position conventions (parser-vocabulary
follow-up; the `procedure_unknown_convention` corpus case stays
Thor-failing pre-existing), conditional-path list syntax, and
`-custom-attribute` flags.
