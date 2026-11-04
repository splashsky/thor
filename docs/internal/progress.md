# Implementation status

Thor has a check command and substantial lexer, parser, and semantic checking
code. Directory input discovers selected files and follows imports, while
semantic success remains restricted to proven single-file packages. Package
parse diagnostics are not yet reference-compatible for all malformed input,
including unmatched delimiters and procedure signatures. Recovery after a
missing operand in parentheses can emit extraneous subsequent findings. File-mode
checking has separate limits and can still return success with unchecked semantic
declarations. The existing IR, lowering, and backend contracts do not constitute
a working native compiler. Reference parity is not established.

An opt-in checker result can retain a checked single-statement pure integer return
and lower a selected C-convention i32 function fragment into directly encoded
Windows AMD64 COFF. This is not a complete source-to-native compiler: root policy,
runtime startup, general statements, linking integration and whole-program
semantics still require implementation.

The machine and COFF layers retain explicit external symbol references and
AMD64 relative relocations. This permits cross-object references; source-level
call lowering and complete runtime initialization are still separate obligations.
An explicitly constructed single-call IR fragment can now emit a Win64 call
with unwind metadata; it is not a source-to-executable path.
The optional checked handoff also retains selected direct no-argument integer
call edges, and can lower C-convention i32 fragments through that backend.
This does not establish a complete package, root policy, or executable build.
An explicit fragment root can now drive compiler-owned traversal of those call
edges and emission of reached objects; external bindings remain linker inputs.
An opt-in checked empty zero-result procedure can also lower to a directly
encoded Windows AMD64 C-convention void leaf. This is a function fragment,
not an entry-point or runtime initialization implementation.
Explicit fragment traversal accepts mixed i32-call/return and empty-void roots,
preserving reachable dependencies and excluding unrooted fragments; it is still
not a package-completeness or runtime-startup proof.
Checked direct no-argument C void calls also retain their callee edges and effects
through that traversal, including explicitly external bindings.

An injected COFF linker adapter constructs explicit root and library arguments
and uses a transactional output capability. A Windows provider supports explicit
unlimited-wait process execution, and a native test publisher exercises real
linking. Finite deadlines, cancellation, a production output publisher and
end-to-end build integration remain separate obligations.

Clean expression, type, procedure-body and file-scope foreign-body regions can
be retained during grammar discharge and reused during checking. Other regions and standalone checker calls
still use parser entry points separately. This is a partial migration, not a
complete single-parse frontend; the driver still contains semantic checking.
Finding-free files with ordinary declarations, imports and file-level
`when` branches can also use the retained file grammar tree directly for
expression, type, condition and procedure-body checking; other files use the regional path.
Package inspection can use the same complete file grammar without retaining a
tree for later checking. Assembly groups still keep the completion gate closed.
Warning-free procedure-local foreign blocks with only direct declarations and
empty statements can also reuse the discharged body; other local foreign blocks
still use the existing parse path.
Warning-free file-scope foreign variable and signature type subtrees can now be
borrowed directly from the retained body without a scratch copy or another type parse;
the same is true for eligible direct procedure-scope foreign variables and
signatures. Signature checking activates the owning syntax tree while evaluating
defaults and restores the caller's active tree afterwards.

On the current reference and target, three sequential checks with
`build/m2b-1/thor.exe` had medians of 18.905 s for `examples/all`, 3.377 s
for `examples/demo`, and 3.069 s for `core/fmt`, compared with 28.700 s,
3.605 s, and 3.361 s respectively in `build/m2-baseline/timings-before.json`.
All runs ended in the same pipeline failure, so these numbers measure incomplete
checking rather than successful compilation. The retained evidence is in
`build/m2b-1/timings.json`. The full corpus comparison in
`artifacts/corpus/20261102T223908Z-4ec1ab09/report.json` passed 2901/4364,
with no regressions against `20261102T204817Z-3c8c2abb`.

The 1000-variation seed `2026110209` retained 561 syntax mismatches, 278
tool failures, no abnormal reference exits, and one candidate-only parse
finding on a reference-rejected program. None of the variations had a
successful reference check. Of the 24 mismatches whose first finding
concerned tokens before a later package clause, all 24 match after header
recovery; `build/m2b-2/fuzz-header-results.json` retains their rerun evidence.

An additional 1000-variation run from one accepted source, seed `2026110210`,
has 45 reference-accepted inputs; all 45 also succeed on
`build/m2b-5/thor.exe`, with no candidate-only parse findings on those inputs.
It recorded 715 syntax mismatches, 121 candidate tool failures, four
candidate-only parse findings on reference-rejected inputs, and no abnormal
reference exits. Raw records are in `build/m2-fuzz/seed-2026110210`.
After statement-separator recovery, 43 of 375 cases with reference separator
findings now match exactly, with no regressions in that selected subset
(`build/m2b-7/semicolon-rerun.json`). A 2161-case corpus comparison passed
1531, with no regressions and four improvements against
`20261102T225906Z-57ff560f`, plus the two new separator regressions.
The same separator spelling and source-point rule now applies after the initial
package name. All 20 applicable cases from those two retained seeds match after
the change, with no regressions in that subset
(`build/m2b-8/package-separator-rerun.json`).

File attributes on named declarations and imports now reuse the complete
file grammar, including chained groups and attributes in file-level `when`
blocks and `do` branches. Their parsed values remain available through
`Value_Region` handles. The focused 272-case comparison had no regressions
against `20261102T223908Z-4ec1ab09`; a new reference-backed conditional
attribute case also passed with `build/m2b-3/thor.exe`. Full comparison is
still required after these changes.

File-scope foreign imports now retain their parsed declaration and path
expressions inside the file region, including attributed imports. Foreign blocks
still use the regional path. A 293-case foreign/attribute/branch/header
comparison with `build/m2b-4/thor.exe` had no regressions against
`20261102T225906Z-57ff560f`; the isolated foreign-import candidate still
fails its package pipeline, as it did before this change.

File-scope foreign blocks, including attributed and selected-branch blocks,
now retain their parsed file-context body. Checking borrows that body and its
eligible declaration types from the file owner. An existing matrix compares
whole-file and regional checking for cleanly retained cases, including
foreign headers, declarations, attributes, and selected branches. The
293-case comparison using `build/m2b-5/thor.exe` had no regressions against
`20261102T225906Z-57ff560f`.

The full comparison with `build/m2b-3/thor.exe` passed 2906/4369 in
`artifacts/corpus/20261102T225906Z-57ff560f/report.json`. It has no regressions
against the requested historical report; the only improvement among cases
present there is `body_declaration_name`. The full reference run had four
abnormal process exits at 24 jobs; all four passed when rerun individually at
one job (`artifacts/corpus/20261102T230250Z-d5f61c31/report.json`).

The 336-directory syntax sweep with `build/m2b-4/thor.exe` records 2 passes,
one `base/builtin` syntax mismatch, and 333 candidate pipeline failures in
`build/m2b-4/sweep.json`. The earlier 335/336 figure counted pipeline failures
as passes and is not evidence that those packages were successfully checked.

The full comparison using `build/m2b-8/thor.exe` passed 2916/4373 cases
(`artifacts/corpus/20261102T232648Z-561bde19/report.json`), with no
regressions against the requested historical report and seven improvements
among its existing cases; six of those have reference syntax diagnostics.
The full reference run passed 4373/4373 without abnormal compiler exits
(`artifacts/corpus/20261102T232259Z-e59bac2f/report.json`).

On seed 2026110211, the 1000-variation single-source run had 659 reference
syntax mismatches, 138 candidate tool failures, and 28 accepted reference
inputs, all accepted by the candidate. Seven candidate-only parse findings
occurred on reference-rejected inputs. The first-reference-finding groups and
token-minimized representatives are in `build/m2b-8/minimized/classes.json`;
the groups are not claims of distinct root causes. Mapping invalid file-level
statement starters improved 11 variations on a candidate-only rerun, with
no regressions in that rerun (`build/m2b-9/fuzz-rerun.json`).

The full comparison using `build/m2b-9/thor.exe` passed 2918/4375 cases
(`artifacts/corpus/20261102T233826Z-5424ea3c/report.json`), with no
regressions against the requested historical report. Its full reference run
passed 4375/4375 without abnormal compiler exits
(`artifacts/corpus/20261102T233709Z-c02dcb3a/report.json`).

The five-source seed 2026110212 run completed 1000 variations with 685
reference-syntax mismatches, 124 candidate pipeline failures, no abnormal
reference exits, and 31 accepted reference inputs, all accepted by the
candidate. Seven candidate-only parse findings occurred on rejected inputs:
six invalid declaration-name expressions and one invalid star type.
`build/m2b-9/minimized/classes.json` records first-reference-finding groups,
their counts, token-minimized representatives, and both raw outputs. These
overlapping recovery phenomena are not established root-cause classes.

The final 336-directory candidate syntax sweep reused the unchanged reference
binary's earlier sweep evidence and yielded two exact matches, one
`base/builtin` syntax mismatch, and 333 candidate pipeline failures
(`build/m2b-9/sweep.json`). The three-run medians for `examples/all`,
`examples/demo`, and `core/fmt` were 7.922, 2.313, and 2.047 seconds,
respectively, compared with 28.700, 3.605, and 3.361 seconds in the initial
baseline. Every measured run stopped with pipeline failure, so those are
failure-path timings rather than successful-compilation performance.

A trial removing the second file-tree copy did not demonstrate a timing win:
the three-run medians for `examples/all`, `examples/demo`, and `core/fmt` were
7.563/2.188/2.015 s before and 8.000/2.344/2.031 s after. Both versions
reported pipeline failure in all runs. The trial was discarded; raw evidence
is in `build/m2b-6/timings-comparison.json`.

The differential harness records the reference and candidate binaries, inputs,
raw outputs, and independent expectations. Run it against a freshly built,
distinct candidate to measure the current state; old reports and topic notes
are historical evidence, not current compatibility claims. Topic notes under
this directory retain probes and decisions. Earlier versions of the milestone
checklist and this status are available in Git history.

The parse-message inventory has 232 static `PAR`/`LEX` code-and-message sites
without a reference-style severity prefix (219 parser, 13 lexer). This count
does not establish which sites are reachable or whether other dynamic messages
match. Recovery and wording remain separate compatibility obligations;
malformed headers and variadic signatures still expose recovery differences
when the reference reports multiple parse errors.

The active plan is `frontend-todos.md`. Reachability and DCE remain requirements;
`reachability.md` describes their correctness obligations. Do not duplicate
per-case progress here or treat a unit-test count as a coverage claim.

The recursive-descent prototype is private and is not a diagnostic producer.
It currently covers token recovery and a subset of expressions, but not file
parsing or driver integration. The existing diagnostic path remains in use.

In the pinned reference, the file-scope `return` recovery can report at the
following token without consuming it; subsequent file-scope validation can
report a second error at that same token. The global diagnostic collector sorts
by full token position and merges equal-position findings, keeping the first
headline. Adding a second malformed file changed which of those headlines was
retained for that file in a 100-run, single-threaded probe; all 100 outputs
were identical. Evidence is under `build/m2c-probes/cross-file-runs/`. This
does not establish a general same-line suppression rule: separate positions on
the same line can both be reported.

The recursive-descent prototype has not been cut over. With `build/m2c-2`,
the complete reference corpus passed 4375/4375 and comparison passed
2918/4375, with no regressions or improvements against
`artifacts/corpus/20261102T233826Z-5424ea3c/report.json`. The new reports
are `artifacts/corpus/20261103T000229Z-e2119472/report.json` and
`artifacts/corpus/20261103T000307Z-56299757/report.json`.

Fresh variation seed `2026110301` contains 1,000 cases. All 38 inputs accepted
by the reference were accepted by the candidate; there were no abnormal
reference exits. There were 675 syntax-output mismatches, 118 candidate
pipeline failures, and four candidate-only parse findings on inputs that the
reference rejected semantically. Those four are two duplicated variations
of a literal used as a declaration name, which the reference diagnoses during
checking. The raw evidence is `build/m2-fuzz/seed-2026110301/`.

The following groups use the first reference finding, not established root
causes. Each example is token-minimized and its complete source and raw
outputs are in `build/m2c-2/minimized/<group>/`.

| First-finding group | Count | Example mismatch |
| --- | ---: | --- |
| delimiter | 170 | `main : proc` at EOF: signature message differs from expected `(`. |
| statement-separator | 136 | `package` followed by `main {`: an extra unmatched-opener message is emitted. |
| operand-expression | 131 | A `case` token in a brace expression gets an unexpected-token message rather than expected operand. |
| statement-recovery | 100 | A stray `)` at file scope gets an unmatched-delimiter message rather than expected statement. |
| type-parameter | 53 | `main : proc(` at EOF gets different closing-parenthesis wording. |
| package-header | 22 | `package : main` loses the later separator finding. |
| file-placement | 20 | A file-scope unclosed block gets extra separator and delimiter findings. |
| other-syntax | 19 | `main : {` is treated as a declaration rather than a label and block. |
| selector | 15 | A missing selector in a case clause recovers with different subsequent messages. |
| list-separator | 9 | An unclosed procedure field list loses the expected comma and closing-brace findings. |

The 336-directory sweep had two exact syntax matches, one syntax mismatch,
and 333 candidate pipeline failures; it cannot establish clean parsing for
those failures. Three-run median times in seconds were 7.969, 2.234 and 2.047
for `examples/all`, `examples/demo`, and `core/fmt`; the prior medians were
7.922, 2.313 and 2.047. Every timing ended in a pipeline failure, so these
do not measure successful compilation. Evidence is in `build/m2c-2/sweep.json`
and `build/m2c-2/timings.json`.

The recursive-parser switchover passed 3,180/4,381 corpus cases, with zero
regressions and 256 improvements against
`artifacts/corpus/20261102T233826Z-5424ea3c/report.json`. Evidence is in
`artifacts/corpus/20261103T020955Z-b274c508/report.json`; focused continuation,
header and warning cases are in
`artifacts/corpus/20261103T020950Z-0f58969c/report.json`. Repository checks
passed (`build/m2c-4/check-switch-final.log`). Parser non-test lines fell from
10,051 to 8,786 across the switchover (6,445 at `6190a0c5`).

On the existing `2026110301` parse-only seed, newline caret presentation fixed
49 mismatches with no new mismatches. The combined probe matched 1,196/1,366
cases (`build/m2c-3/parse-diff-summary.json`). Focused corpus comparisons passed
8/8 (`artifacts/corpus/20261103T021459Z-aaaab33c/report.json`), as did
repository checks (`build/m2c-4/check-newline.log`).
The final full comparison passed 3,182/4,383 with zero regressions and 256
improvements against the same baseline
(`artifacts/corpus/20261103T021505Z-4b0c55bf/report.json`).

Further recovery fixes and unused regional-entry removal passed the repository
checks. The reference corpus passed 4,392/4,392; the distinct-candidate comparison
passed 3,196/4,392 with zero regressions and five prior syntax-error gains
(`artifacts/corpus/20261103T023824Z-f840e6e3/report.json`).

Fresh seed `2026110302` recorded 102 syntax-output mismatches and 173 candidate
pipeline failures among 1,000 variations. Two reference-accepted inputs had no
parse findings in the independent probe, but both production checks failed later.
Classes and minimized examples are under `build/m2d-10/minimized/classes.json`.

The package sweep had two exact results, one syntax mismatch, and 333 production
pipeline failures (`build/m2d-10/sweep.json`). Instrumented audits established
315 failures after clean parsing; 18 hit a file-size limit before completion.
Three-run median failure timings for `examples/all`, `examples/demo`, and
`core/fmt` were 4.156, 1.062, and 0.938 seconds respectively
(`build/m2d-10/timings.json`); these are not successful compile timings.
Parser non-test size is 8,506 lines, versus 6,445 at `6190a0c5`.

Allocator-backed compose and parse storage removes the former source, package,
finding, and retained-text limits. Recovery fixes cover expression spans,
selectors, parameter types, keyword notes, matrix indices, and package headers.
The reference was `dev-2026-10-nightly:84bc3fc` with SHA-256
`19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`.
The reference corpus passed 4,405/4,405; comparison passed 3,212/4,405,
with zero regressions and three existing syntax-case improvements against
`artifacts/corpus/20261103T023824Z-f840e6e3/report.json`
(`artifacts/corpus/20261103T035016Z-c9a4bdd5/report.json`).

Fresh seed `2026110310` recorded 37 syntax-output mismatches and 195 pipeline
failures in 1,000 variations; all 195 syntax-clean reference inputs had no
candidate syntax errors in the independent gate. A separate seed from an accepted
program had 21 accepted inputs, all accepted by the candidate. Evidence and
minimized classes are under `build/m2e-final/`.
The 336-directory sweep had 333 clean parses and three exact syntax outputs,
including all 18 previously size-limited directories; 333 production checks
still failed later in the pipeline (`build/m2e-final/sweep-default.json`).
Three-run median failure timings for `examples/all`, `examples/demo`, and
`core/fmt` were 8.781, 1.344, and 1.125 seconds, respectively
(`build/m2e-final/timings-default.json`). The first exceeds its 7.922-second
baseline; these measure incomplete checking, not successful compilation.

An interleaved three-run frontend measurement on the Windows AMD64 host used
the reference `dev-2026-10-nightly:84bc3fc` (SHA-256
`19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`).
The candidate retains the same lexer measurement and output semantics but
avoids repeating the measurement before writing its already sized buffers.
Medians in seconds before and after the change were:

| Workload | Before | After |
| --- | ---: | ---: |
| Empty main | 0.260 | 0.180 |
| Main importing `core:fmt` | 2.090 | 1.806 |
| Malformed import of `core:strings` | 0.689 | 0.657 |
| `examples/demo` | 2.173 | 1.863 |
| `examples/all` | 15.319 | 14.282 |
| `core/fmt` | 2.147 | 1.992 |

Only the empty main completed successfully; the import and library checks
ended in pipeline failures, and the malformed import produced its syntax
error. These are not successful compile timings. Raw outputs, compiler
digests, workload sources, and the alternating-run reproducer are retained in
`build/fe-probes/paired-scan.json` and `build/fe-probes/paired-scan.py`.
Timing varied substantially with shared-host load.

A separate temporary timing build, with its source instrumentation removed,
reported median load/lex/parse totals for the malformed import of 0.904 s,
including 0.097 s measuring, 0.219 s scanning, and 0.304 s parsing. The empty
main spent 0.276 s loading and 0.001 s in the existing checker, out of 0.309 s
wall time. The imported `core:fmt` probe did not enter that checker and spent
2.612 s loading, including 0.272 s measuring, 0.604 s scanning, and 1.192 s
parsing. Instrumentation and host load affect these measurements; timings and
the reproducer are in `build/fe-probes/profile.json` and
`build/fe-probes/build_profile.py`.

The subsequent fmt-import trace on `32f5b176` measured a 0.998 s median
instrumented wall time over three runs. All 232 loaded files were scanned twice:
the `check_text` sizing pass took 0.158 s (16% of wall), and the preallocated
output pass took 0.165 s (17%). Each file entered `parse_file` once, totaling
0.398 s (40%). Input normalization made three token-stream passes, totaling
0.088 s (9%). Package inspection took 0.024 s (2%) and literal validation
0.014 s (1%); file-tag selection was 0.0003 s and is included in parse time.
There were no regional parser calls, old-checker calls, or diagnostic excerpts:
this import probe ends in the existing package pipeline failure.

Discovery took 0.073 s (7%), including 345 file-read calls for 232 distinct
paths. Of those calls, 341 succeeded and four returned `Too_Large`. Sixty-six
paths were read more than once, up to six times; directory-level buffer growth
restarts discovery and rereads already successful files. The injected
`File_System.read_file` has neither a size query nor a resumable read, so it
cannot guarantee one call for arbitrary file sizes while retaining successful
compilation after `Too_Large`. A streaming or sizing capability would require a
platform contract change. No compiler change was made for this trace.
Per-file counts, stage durations, raw records, and the temporary-build
reproducer are retained in `build/fe-deep/`.

The read-path contract limitation above remains a measured follow-up; its
0.073 s share does not justify changing the platform seam for this workload.
Hot-loop counters across each scan of the same 232 files recorded 4,119,035
`current` calls and 3,156,762 `advance` calls, of which only 283 and 276,
respectively, encountered non-ASCII bytes. Each pass produced 774,991 tokens.
Parsing produced 588,599 nodes with 186 buffer growths, rather than a separate
allocation for each node. Counter evidence and its temporary-build reproducer
are in `build/fe-hot/`.

An ASCII lexer fast path preserves the existing NUL and non-ASCII decoding
paths. Alternating three-run wall-clock medians, in seconds, were:

| Workload | Before | After |
| --- | ---: | ---: |
| Empty main | 0.155 | 0.153 |
| Main importing `core:fmt` | 1.072 | 1.035 |
| Malformed import of `core:strings` | 0.353 | 0.342 |
| `examples/demo` | 1.204 | 1.186 |
| `examples/all` | 9.937 | 8.337 |
| `core/fmt` | 1.113 | 1.045 |

Only the empty main completed successfully; the import and library checks
ended in pipeline failures, and the malformed import produced its syntax
error. Exit status and output matched for all paired runs. The reference is
the same version and digest recorded above. Raw outputs, compiler digests,
workload sources, and the reproducer are retained in
`build/fe-hot/ascii-paired.json` and `build/fe-hot/paired.py`.
These wall times remain sensitive to shared-host load.

The driver now supplies growable token/finding buffers and stable diagnostic
text storage to one lexer scan per file, rather than measuring and scanning.
Interleaved three-run wall-clock medians, in seconds:

| Workload | Before | After |
| --- | ---: | ---: |
| Empty main | 0.143 | 0.121 |
| Main importing `core:fmt` | 1.005 | 0.866 |
| Malformed import of `core:strings` | 0.365 | 0.335 |
| `examples/demo` | 1.244 | 0.995 |
| `examples/all` | 16.812 | 11.532 |
| `core/fmt` | 1.531 | 1.349 |

Only the empty main completed successfully; the import and library checks
ended in pipeline failures, and the malformed import produced its syntax
error. Exit status and output matched for all paired runs. The reference is
the same version and digest recorded above. Raw outputs, compiler digests,
workload sources, and the reproducer are retained in
`build/fe-hot/single-lex-paired.json` and `build/fe-hot/paired.py`.
These wall times remain sensitive to shared-host load.

Preallocated parser input normalization now validates and produces its output
in one pass; the existing atomic measured interface remains available.
Interleaved three-run wall-clock medians, in seconds:

| Workload | Before | After |
| --- | ---: | ---: |
| Empty main | 0.294 | 0.242 |
| Main importing `core:fmt` | 2.161 | 1.727 |
| Malformed import of `core:strings` | 0.510 | 0.480 |
| `examples/demo` | 1.916 | 1.745 |
| `examples/all` | 13.725 | 10.059 |
| `core/fmt` | 1.682 | 1.400 |

Only the empty main completed successfully; the import and library checks
ended in pipeline failures, and the malformed import produced its syntax
error. Exit status and output matched for all paired runs. The reference is
the same version and digest recorded above. Raw outputs, compiler digests,
workload sources, and the reproducer are retained in
`build/fe-hot/normalize-paired.json` and `build/fe-hot/paired.py`.
These wall times remain sensitive to shared-host load.

Candidate optimization level, measured at `c9c8d31e`: `tools/build.py` uses the
build compiler's default optimization. A manual `-o:speed` build of the same
source checked the `core:fmt` import probe in 0.60 s against 0.92 to 0.99 s for
the default build (three runs each), and `examples/all` in 3.6 to 3.7 s against
6.6 to 14.1 s (two runs each). The reference takes about 0.08 s on the probe.
Changing the candidate build's optimization level is a toolchain decision; it
needs a full corpus comparison of the optimized candidate before adoption.

## M3 parse mismatch triage

The 53 cases below were triaged from the raw reference and candidate stderr
in `artifacts/corpus/20261103T164922Z-db59233e` on main `a8253400`.
The reference reports `dev-2026-10-nightly:84bc3fc`; its SHA-256 is
`19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`.
Class A (51 cases) denotes differing parse-phase output, a tool failure in
place of a parse-only result, or a failure to complete a warning-only check.
Class B (2 cases) denotes matching or withheld parse output followed by a
checker diagnostic that is missing or different. Warning-only checks are
class A even where the immediate obstacle is checker completion.

The historical causes comprise attributes (6), lexer (7), exact numeric
conversion (2), imports (4), labels (1), loop initializers (1), unroll (8),
matrix (3), bit-set (1), bit-field (1), parameters (9), warning/checker
completion (4), tags (2), implicit-selector type recovery (1), type-switch
recovery (1), and checker output (2). The targeted comparison at
`artifacts/corpus/20261103T171228Z-38df6d08/report.json` passes 34/53;
17 class A and both class B cases remain different.
The full comparison in `artifacts/corpus/20261103T171331Z-d0b1b5b1/report.json`
passes 3387/4636, with 34 improvements and no regressions or timeouts against
`20261103T164846Z-c90f9fbc` (3353/4636).

The follow-up selected comparison in
`artifacts/corpus/20261103T174833Z-77a20292/report.json` passes 47/55,
including all 11 assigned parse cases and two added lexer regressions. Of the
original 53, 45 pass; the remaining eight comprise two exact-number cases, four
checker-dependent warning cases, and the two class B checker cases. Additional
shared-name and newline-span fixtures each pass independently. The reference
run `artifacts/corpus/20261103T175459Z-1cf3ddce/report.json` passes 4651/4651.

| Case | Class | Root cause and disposition |
| --- | --- | --- |
| `attribute_assignment` | A | Attribute target assignment span and wording; fixed. |
| `attribute_control` | A | Attribute target control-statement span; fixed. |
| `comp_attr_dir_decl_reject` | A, fixed | Attribute target uses the recovered directive-expression span. |
| `comp_dir_attr_decl_reject` | A, fixed | Expression statement uses the recovered directive-expression span. |
| `file_attribute_conditional` | A | Attribute target conditional span; fixed. |
| `foreign_body_attr_when` | A | Attribute target conditional span; fixed. |
| `conditional_lexical_error` | A, fixed | Invalid tokens now report fatal parse and tokenizer findings with reference recovery. |
| `lex_bad_utf8_reject` | A, fixed | Invalid UTF-8 lookahead and fatal-token findings use reference positions and order. |
| `lex_formfeed_reject` | A, fixed | Illegal-character and fatal-token findings use reference positions and text. |
| `lex_nul_reject` | A, fixed | NUL lookahead, illegal-character, and fatal-token findings match the reference. |
| `lex_unterminated_block_reject` | A | Unterminated block-comment EOF wording and position; fixed. |
| `lexical_missing_digits` | A, fixed | Empty base prefixes report their base-specific tokenizer error and fatal-token recovery. |
| `lexical_open_comment` | A | Unterminated block-comment EOF wording and position; fixed. |
| `m3exact_exponent_limit` | A | Exact integer conversion permits a reference-rejected exponent. |
| `m3exact_fraction_exponent_limit` | A | Exact rational conversion permits a reference-rejected exponent. |
| `foreign_import_nonstr` | A | Invalid unnamed foreign import path diagnostic; fixed. |
| `import_missing_path` | A, fixed | Missing path preserves the newline token span and invalid-token finding. |
| `import_using` | A | Unnamed using-import diagnostic position; fixed. |
| `m3_import_using` | A | Unnamed using-import diagnostic position; fixed. |
| `label_using` | A | Illegal using-declaration diagnostic after a bad declaration; fixed. |
| `loop_initializer_only` | A | Initializer-only loop syntax diagnostic; fixed. |
| `unroll_argument_separator` | A | Unroll argument expression nesting; fixed. |
| `unroll_argument_spread` | A | Unroll argument expression nesting; fixed. |
| `unroll_bare_for` | A | Unroll operand parsing with expression nesting; fixed. |
| `unroll_binding_expression` | A | Unroll binding identifier-list recovery; fixed. |
| `unroll_binding_selector` | A | Unroll binding identifier-list recovery; fixed. |
| `unroll_input_membership` | A | Top-level membership prematurely consumed in unroll input; fixed. |
| `unroll_newline` | A | Unroll argument expression nesting; fixed. |
| `unroll_trailing_binding` | A | Unroll trailing binding recovery; fixed. |
| `special_matrix_column` | A | Matrix operand nesting and recovery; fixed. |
| `special_matrix_comma` | A | Matrix operand nesting and recovery; fixed. |
| `special_matrix_newline` | A | Matrix operand nesting and recovery; fixed. |
| `special_set_domain` | A | Bit-set operand nesting and recovery; fixed. |
| `special_field_names` | A | Multiple names in a bit-field; fixed. |
| `procedure_default_names` | A | Default value on multiple names; fixed. |
| `procedure_unnamed_default` | A | Unnamed default closing-delimiter recovery; fixed. |
| `procedure_variadic_names` | A | Multiple names on variadic parameter; fixed. |
| `procedure_variadic_order` | A | Variadic parameter ordering; fixed. |
| `record_empty_parameters` | A | Empty record parameter names; fixed. |
| `record_mixed_parameters` | A | Mixed polymorphic and ordinary record parameter names; fixed. |
| `record_unnamed_parameters` | A | Unnamed record parameter list; fixed. |
| `shared_name_unnamed_then_named` | A, fixed | Non-name expression in an initial shared parameter group now receives the reference name-conversion diagnostic. |
| `shared_name_unnamed_using` | A, fixed | Prefix validation now uses the total count of initial unnamed parameter entries. |
| `multiple_region_warnings` | A | Warnings are withheld when checker completion fails. |
| `tag_warning_alias` | A | Warning is withheld when checker completion fails. |
| `tag_warning_align` | A | Warning is withheld when checker completion fails. |
| `tag_warning_union` | A | Warning is withheld when checker completion fails. |
| `proc_tag_missing` | A | Unknown procedure-tag diagnostic after a missing name; fixed. |
| `tag_missing_name` | A | Empty aggregate field recovery after a missing tag name; fixed. |
| `type_implicit_selector` | A | Declaration type is optional, leaving an implicit selector for statement recovery; fixed. |
| `switch_type_initializer` | A, fixed | Post-initializer switch selectors stop before membership for type-switch recovery. |
| `switch_type_binding_count` | B | Checker emits the right binding-count finding without the reference's `Syntax Error:` prefix. |
| `body_warning_undeclared_reject` | B | Exact parse warning is retained but withheld when checker completion fails; reference then emits an undeclared-name error. |

The body-warning fixture's parser finding was checked independently for its
severity, offset and zero-width span, message, and suggestion. Publishing it
without the subsequent checker finding would produce a misleading partial
transcript, so the existing pipeline failure remains preferable. Likewise the
warning-only cases require a complete check, not unconditional warning output.
The exact-number limits require the reference's normalized coefficient and
overflow rules as well as exponent bounds; they are not addressed by a simple
exponent cutoff.

## M3 retained checker integrations

The retained checker in `src/semantic` is developed by component branches and
integrated onto `main` in batches. Production `thor check` still uses the
previous checker; retained-only corpus cases therefore fail in production
comparisons until the single switch, which happens once retained coverage
includes every corpus case plus `base:runtime`, `core:fmt` and `examples/demo`,
with library bodies checked strictly. Each integration is accepted only with
zero regressions after isolated reruns of reference process crashes
(exit codes 0x80000003, 0xC000012D, 0xC0000142 and 0xC0000409 under host
memory pressure; each rerun case passed in isolation).

| Main | Compare | Report |
| --- | --- | --- |
| `6daf0186` | 3452/5021 | `20261104T023138Z-ecca8885` |
| `5049a88e` | 3456/5046 | `20261104T031656Z-7b39712a` |
| `1bbc0a86` | 3458/5067 | `20261104T050202Z-3d5aadfd` |
| `43570aec` | 3460/5102 | `20261104T054639Z-05dcd087` |
| `bfb94a7f` | 3461/5133 | `20261104T065617Z-80ac2278` |
| `a19a6c86` | 3470/5202 | `20261104T075115Z-00fe046d` |
| `8c42862c` | 3476/5304 | `20261104T083651Z-837fc4f4` |
| `b809d505` | 3481/5411 | `20261104T095028Z-7844fdf3` |
| `9d113d74` | 3493/5568 | `20261104T105117Z-65ee44b0` |
| `b5629634` | 3497/5667 | `20261104T120717Z-10b8bd87` |
| `887a5c77` | 3505/5831 | `20261104T134035Z-306f0e53` |
| `e9733ad8` | 3516/5939 | `20261104T151657Z-9c10b87f` |
| `7c60f964` | 3518/5978 | `20261104T161153Z-98f11fe7` |

Existing fixtures are not extended with new forms; additional forms get new
cases (for example `m3expr_*_wrapped`) so that earlier evidence stays
comparable. The retained development coverage harness reports 603 cases
covered with matching output, 5 covered with mismatches under correction, and
the rest uncovered; most first stops are foreign-block declaration proofs.
