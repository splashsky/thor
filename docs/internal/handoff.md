# Session handoff

Read this first when resuming. It is the entry point to the internal notes:
`progress.md` (state, milestones, integration evidence), `m3-checker.md`
(M3 design rules, component ownership and queues), `frontend-todos.md`
(path to parity). The agent brief (workflow, verification, cleanup and finish
protocol for component agents) is kept outside Git in
`build/handoff/agent-brief.md`; read it next.

## Goal and working model

The goal is 1:1 observable parity with the recorded reference compiler:
diagnostics (text, severity, location, order), exit status, and runtime
stdout/stderr of built programs. Order: correctness, then simplicity, then
measured performance. `AGENTS.md` and the karpathy guidelines are binding.

- The planner session plans, delegates, verifies, integrates and commits; it
  does not write large implementation changes itself.
- Implementation runs as one background agent per component
  (gpt-6.1-terra, reasoning xhigh), each in its own worktree and branch
  `m3/<component>`, committing small steps.
- Adversarial review (gpt-6.1-sol) runs once per milestone or at a natural
  checkpoint. Findings are advice: confirm each with a reproducer, reference
  run, failing test or cited rule; record rejected findings with evidence.
- Contract changes in semantic, driver, target, platform, syntax, parser,
  lexer, literal, diagnostic and thor are pre-approved for the change a task
  needs. Allowlist changes in `config/architecture.json` and new packages need
  the user's approval. Stop and ask when upstream behavior is ambiguous.
- No attribution trailers in commits. No skips, xfails, baseline updates or
  weakened comparisons. Reference crashes under memory pressure (exit codes
  0x80000003, 0xC0000005, 0xC000012D, 0xC0000142, 0xC0000409) are rerun in
  isolation; crashes, timeouts and allocation failures in Thor are bugs.

## State at handoff

- Milestones M1 and M2 are closed; M3 (retained-tree checker) is in progress.
  Main carries integrations g through ab; the last row of the integration table
  in `progress.md` is the current baseline.
- Production `thor check` still uses the old checker, so production compare
  counts move little until the single switch. Retained progress is measured
  with `tools/retained_coverage.py --intrinsics-profile 11` (the reference
  library defines both `Atomic_Memory_Order` and `Fast_Math_Flag`).
- All `base:runtime` declarations resolve; the normal empty-main graph probe
  stops in Bodies at `random_generator_chacha8.odin:145:3`, an
  `Assignment_Statement`. Its profile-`11` body census has one stop, at
  `retained_compound_uncovered:8`, and no diagnostic bodies. It has not reached
  foreign imports, link names, entry checking or completeness. The census
  reports individual first stops, not complete body checking.
- The full profile-`11`, four-job census reported 660 covered matches, no
  mismatches, 6,657 non-failure uncovered cases and 15 tool failures
  (the runner's 6,672 uncovered total includes those failures). Each failed
  case was rerun alone twice: four matched and eleven were uncovered, all
  without tool failure. The resulting isolated-reconciled counts are 664
  matches, no mismatches and 6,668 uncovered, versus 664 matches in the last
  full census of about 6,866 cases. Original and rerun evidence is in r9.
  The original full run's top first-stop groups (owner / construct: cases) are:

  | Owner | Construct | Cases |
  | --- | --- | ---: |
  | stmt_or_expr | Assignment_Statement | 4483 |
  | decl_or_expr | Identifier_Expression | 354 |
  | decl_or_expr | Value_Declaration | 259 |
  | decl_or_expr | Procedure_Expression | 256 |
  | unattributed_resolution | Unary_Expression | 224 |
  | unattributed_resolution | Parameter_Declaration | 187 |
  | unattributed_resolution | Composite_Expression | 159 |
  | unattributed_resolution | Polymorphic_Type | 92 |
  | decl_or_expr | Call_Expression | 92 |
  | unattributed_resolution | Binary_Expression | 82 |
  | decl | Foreign_Block_Declaration | 56 |
  | stmt_or_expr | Procedure_Expression | 42 |
  | unattributed_resolution | Parenthesized_Expression | 40 |
  | unattributed_resolution | Literal_Expression | 40 |
  | unattributed_resolution | Procedure_Group | 37 |
- `core:fmt` and `examples/demo` both stop in Resolution at
  `core/sys/windows/ole32.odin:31:18` (`Unary_Expression`).

## Next steps

1. Continue the `base:runtime` stop chain, then `core:fmt` and `examples/demo`;
   rerun the census after each batch.
2. Continue cross-owner queue items: cyclic `when` choice trials,
   foreign-block `when` ordering and conditional rejection diagnostics
   (compose with decl's collector);
   constant struct-composite field initializers; optional-ok multi-declarations;
   dynamic/global-context feature effects; full vet; instrumentation hook
   retention; foreign import path lists and mixed link-name collisions.
3. Drive retained coverage to the switch criteria: every corpus case plus
   `base:runtime`, `core:fmt` and `examples/demo`, library bodies checked
   strictly, no tool failures or timeouts.
4. m3-switch: production adopts the retained checker; delete the old checker,
   its regional parser entries, and the old-checker topic notes in this
   directory in the same change. Then run the sol milestone review and report
   M3: scope, result, evidence, confirmed and rejected findings, commit range,
   remaining distance to parity.
5. Known bugs to schedule: a driver-test crash, leading-NUL import path
   parity, and retained probe memory (about 444 MiB peak commit for small
   programs). Recheck `core:fmt`/`examples/demo` probe time once the runtime
   chain passes; earlier timeouts no longer reproduce before the first stop.
6. M4: `build` through typed IR, direct machine-code emission and the linker
   (about 184 run-mode corpus cases).

## Integration procedure

1. Create a temporary worktree and branch `m3/int` at `main`; replay the
   selected component branches onto it in order, running `python tools/check.py`
   after each. Keep every corpus manifest entry from both sides, verify
   manifest ids and fixture paths, and verify the absence of trailers.
2. Drop a branch whose tests fail instead of patching around it, and send it
   back to its owner with the failing test.
3. In the worktree: `python tools/check.py`; build a fresh, distinct candidate;
   run `python tools/corpus.py reference --jobs 5` and
   `python tools/corpus.py compare --candidate <exe> --jobs 5`.
4. Compare per case against the previous accepted reports in `build/evidence/`;
   rerun every reference failure and regression in isolation twice. Accept
   only with zero regressions.
5. Fast-forward `main`, replace `build/evidence/` with the two accepted
   reports (the corpus runner keeps only its latest run), add the row to the
   integration table in `progress.md`, commit
   "Record integration <x> retained checker evidence", and remove the worktree
   and every integrated branch.
