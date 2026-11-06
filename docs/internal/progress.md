# Implementation status

This file records implementation status and open items. The active plan is
`frontend-todos.md`. Reachability and DCE remain requirements;
`reachability.md` describes their correctness obligations. Retained-checker
design, reference findings and component queues are in `m3-checker.md`. Do not
duplicate per-case progress here or treat a unit-test count as a coverage claim.

Reference: `dev-2026-10-nightly:84bc3fc`, SHA-256
`19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`.

## Current state

- `thor check` accepts file, directory and package input, discovers selected
  files and follows imports. Production checking uses the previous checker.
- The retained-tree checker in `src/semantic` is in development and reachable
  only through opt-in probes. An empty diagnostic-obligation ledger permits a
  completed development result, not production compilation (see
  `m3-checker.md`).
- Backend pieces exist but are not a source-to-executable `build`: direct
  Windows AMD64 COFF emission for selected checked function fragments, retained
  call edges, explicit fragment-root traversal, and an injected COFF linker
  adapter. Runtime startup, root policy, whole-program lowering and build
  integration are not present.
- Reference parity is not established. Measure the current state with a fresh,
  distinct candidate; old reports are historical evidence only.

## Milestones

- M1: closed at 2882/4352 corpus cases.
- M2: closed at 3268/4451 corpus cases.
- M3 (retained checker and the single checker switch): in progress; see the
  integration table below.
- M4: `build` through typed IR, direct code generation and the linker, covering
  the run-mode corpus cases (about 184).

## Open items from earlier triage

- `m3exact_exponent_limit`, `m3exact_fraction_exponent_limit`: exact
  conversion permits reference-rejected exponents; the fix needs the
  reference's normalized coefficient and overflow rules, not an exponent cutoff.
- `multiple_region_warnings`, `tag_warning_alias`, `tag_warning_align`,
  `tag_warning_union`: warnings are withheld because checker completion fails;
  they require a complete check, not unconditional warning output.
- `switch_type_binding_count` (class B): the binding-count finding lacks the
  reference's `Syntax Error:` prefix.
- `body_warning_undeclared_reject` (class B): the parse warning is withheld when
  checker completion fails; the reference then reports an undeclared name.
- 232 static `PAR`/`LEX` message sites (219 parser, 13 lexer) lack a
  reference-style severity prefix; reachability is not established.
- Recovery differs from the reference for malformed headers, variadic
  signatures and unmatched delimiters when it reports multiple parse errors.
- The injected `File_System.read_file` has no size query or resumable read, so
  discovery rereads files after `Too_Large`; fixing it is a platform contract
  change.
- Candidate optimization level: a manual `-o:speed` build was markedly faster;
  adopting it needs a full corpus comparison of the optimized candidate.

## Performance notes

These timings measure incomplete checking: only the empty main completed;
import and library workloads ended in pipeline failure. Latest interleaved
three-run medians (seconds): empty main 0.242, `core:fmt` import 1.727,
`examples/demo` 1.745, `examples/all` 10.059, `core/fmt` 1.400
(`build/fe-hot/normalize-paired.json`, reproducer `build/fe-hot/paired.py`).
At `c9c8d31e` a `-o:speed` build checked the fmt-import probe in 0.60 s versus
0.92 to 0.99 s by default; the reference takes about 0.08 s. Trace evidence is
in `build/fe-deep/`. Retained probes for `core:fmt` and `examples/demo` exceed
120 s.

## M3 retained checker integrations

The retained checker in `src/semantic` is developed by component branches and
integrated onto `main` in batches. Production `thor check` still uses the
previous checker; retained-only corpus cases therefore fail in production
comparisons until the single switch, which happens once retained coverage
includes every corpus case plus `base:runtime`, `core:fmt` and `examples/demo`,
with library bodies checked strictly. Each integration is accepted only with
zero regressions after isolated reruns of reference process crashes
(exit codes 0x80000003, 0xC0000005, 0xC000012D, 0xC0000142 and 0xC0000409
under host memory pressure; each required rerun case passed in isolation).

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
| `463bbe1c` | 3537/6256 | `20261105T035609Z-83d57bc8` |
| `3a7a9a67` | 3551/6388 | `20261105T072626Z-eab4ca47` |
| `c1e64ece` | 3551/6558 | `20261105T105204Z-3b93ae8c` |
| `5593e239c` | 3551/6734 | `20261105T150853Z-9517f53e` |
| `32e5df5a5` | 3553/6850 | `20261105T175247Z-a8429a67` |
| `c0e72c350` | 3553/6992 | `20261105T221946Z-82c5f2bd` |
| `c92e8f66a` | 3553/7170 | `20261105T225124Z-88e794af` |
| `369376fd5` | 3558/7238 | `20261106T003209Z-b081f6e5` |
| `1995e1927` | 3559/7332 | `20261106T024536Z-6a0f3075` |
| `d228dbd02` | 3559/7342 | `20261106T050443Z-5f309a13` |
| `22bfe54a` | 3587/7533 | `20261106T174215Z-95066161` |

Integration w's reference passed 6734/6734, with zero comparison regressions.
The cross-owner branch was dropped after its imported-group alias driver test
expected a body-stage stop in file 2 but reached completeness in file 1, for
both bare and wrapped forms. The full environment digest differs from r3;
configured overrides match, and w used worktree-local temporary storage.

Integration x's reference passed 6850/6850, with zero comparison regressions.
The previously failing imported-group alias test passed; no reference failures
or regressions required isolated reruns. Configured environment overrides match
r4, although the full environment digest differs; x used worktree-local scratch.

Integration y's reference passed 6992/6992, with zero comparison regressions
and no reference failures requiring isolated reruns. The 318 candidate exit-2
usage responses match r5 exactly. Configured environment overrides match r5,
although the full environment digest differs; y used worktree-local scratch.
Runtime and fmt-decls were dropped after driver test failures; their failure
details were reported at the time.

Integration z's reference passed 7170/7170, with zero comparison regressions
and no reference failures requiring isolated reruns. The 318 baseline candidate
exit-2 usage responses remain unchanged; ten new cases also return exit 2.
Configured environment overrides match r6. Both runtime and fmt-decls passed
their integration checks.

Integration aa's reference passed 7238/7238, with zero comparison regressions
and no reference failures. Candidate observations for all existing cases are
unchanged. One already-failing case's reference-only diagnostic duplicated
part of its output; two isolated reference reruns passed without the duplicate.
The 328 baseline candidate exit-2 usage responses remain unchanged; ten new
cases also return exit 2. Configured environment overrides match r7.

Integration ab's reference passed 7332/7332, with zero comparison regressions
and no reference failures. Candidate observations for all existing cases are
unchanged. Two already-failing cases' reference-only diagnostics duplicated
part of their output in the comparison; both isolated reference reruns for each
case passed with the duplicate. Configured environment overrides match r8.

Integration ac's reference passed 7342/7342, with zero comparison regressions,
reference failures, or process failures. Candidate and reference observations
for all existing cases are unchanged; configured environment overrides match
r9. A distinct candidate was used. Full retained census results and isolated
reruns are recorded in `handoff.md` and `build/evidence/r10/`.

Integration ad's reference passed 7533/7533 with zero comparison regressions,
reference failures, or process failures. Candidate observations for all
existing cases are unchanged; configured environment overrides match r10. One
already-failing generic-`where` case had reference-output variation and passed
both isolated reference reruns. A distinct candidate was used. The full
retained census has 3016 matches, zero mismatches, 4517 uncovered cases, and
zero tool failures. Ten initially covered `or_else` statement mismatches are
now blocked by the invalid-expression-statement diagnostic obligation. Raw
evidence and the census report are in `build/evidence/r11/`.

Existing fixtures are not extended with new forms; additional forms get new
cases (for example `m3expr_*_wrapped`) so that earlier evidence stays
comparable. For current retained development coverage, see `handoff.md`.
