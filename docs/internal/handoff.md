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
  Main carries integrations g through w; the last row of the integration table
  in `progress.md` is the current baseline. The `m3/cross` branch remains
  open; there are no open component worktrees.
- Production `thor check` still uses the old checker, so production compare
  counts move little until the single switch. Retained progress is measured
  with `tools/retained_coverage.py --intrinsics-profile 11` (the reference
  library defines both `Atomic_Memory_Order` and `Fast_Math_Flag`).
- Nearly every retained case first stops while checking `base:runtime`, so
  component fixes rarely move coverage until that chain is walked. All
  `base:runtime` declarations now resolve; the empty program's next stop is in
  a procedure body (`core.odin:751`, `return nil`), which is also the dominant
  census first stop. Walking the chain is done by one agent with a cross-owner
  exception, one commit per stop.

## Next steps

1. Continue the `base:runtime` stop chain, then `core:fmt` and
   `examples/demo`. Re-run the full census after each batch.
2. Return `m3/cross` to its owner before resubmitting it: after the runtime
   replay, `driver.retained_program_imported_group_aliases` expected a
   body-stage stop in file 2 but reached completeness in file 1, for both bare
   and wrapped forms. Its other changes cover non-nilable `or_else`, record
   `where` failure merging and atomic fences. Further cross-owner queue items
   are cyclic `when` choice trials, foreign-block `when` ordering and
   conditional rejection diagnostics (compose with decl's collector).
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
