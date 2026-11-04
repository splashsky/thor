# Session handoff

Read this first when resuming. It is the entry point to the internal notes:
`progress.md` (state, milestones, integration evidence), `m3-checker.md`
(M3 design rules, component ownership and queues), `frontend-todos.md`
(path to parity). Machine-local state (absolute paths, worktree tips, agent
ids, integration helper scripts and the agent brief) is kept outside Git in
`build/handoff/`; read `build/handoff/local-state.md` next.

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
  Main carries integrations g through s; the last row of the integration table
  in `progress.md` is the current baseline (3518/5978, zero regressions).
- Production `thor check` still uses the old checker, so production compare
  counts move little until the single switch. Retained progress is measured
  with `tools/retained_coverage.py`.
- Component branches have unintegrated work (see `build/handoff/local-state.md`):
  - stmt contains the deletion of the per-lookup lexical proof (sequential local
    insertion); integrate it first.
  - builtins is blocked until each new builtin kind has a scope binding
    (`retained_dispatched_builtins_have_scope_bindings` fails otherwise): it
    appends its own intrinsic-table rows, then decl collapses the two tables.
  - compose must rebase without the deleted package-proof machinery before it
    can be integrated; the probe test is its usual conflict site.
  - core and expr worktrees had uncommitted changes; inspect before continuing.

## Next steps

1. Relaunch the component agents with the brief in `build/handoff/` and the
   queues in `m3-checker.md`. Each first inspects its worktree, then rebases.
2. Integrate in batches (procedure below); stmt first, then core, generics,
   expr, compose, builtins once their prerequisites land.
3. Drive retained coverage to the switch criteria: every corpus case plus
   `base:runtime`, `core:fmt` and `examples/demo`, library bodies checked
   strictly, no tool failures or timeouts.
4. m3-switch: production adopts the retained checker; delete the old checker,
   its regional parser entries, and the old-checker topic notes in this
   directory in the same change. Then run the sol milestone review and report
   M3: scope, result, evidence, confirmed and rejected findings, commit range,
   remaining distance to parity.
5. Known bugs to schedule: a driver-test crash, a builtins test run that timed
   out, an 826 MiB allocation failure in the decl census, a 120 s timeout when
   composing `core:fmt`/`examples/demo`, graph-load performance, and
   leading-NUL import path parity.
6. M4: `build` through typed IR, direct machine-code emission and the linker
   (about 184 run-mode corpus cases).

## Integration procedure

1. Create a temporary worktree and branch `m3/int` at `main`; rebase copies of
   the selected component tips onto it with the integration helper, which also
   merges corpus manifest conflicts and verifies manifest ids and the absence
   of trailers. Resolve other conflicts by hand; stage sequentially.
2. Drop a branch whose tests fail instead of patching around it, and send it
   back to its owner with the failing test.
3. In the worktree: `python tools/check.py`; build a fresh, distinct candidate;
   run `python tools/corpus.py reference --jobs 5` and
   `python tools/corpus.py compare --candidate <exe> --jobs 5`.
4. Compare against the previous report with the regression helper; rerun
   every reference failure in isolation twice. Accept only with zero
   regressions.
5. Fast-forward `main`, copy both run directories to `artifacts/corpus`, add
   the row to the integration table in `progress.md`, commit
   "Record integration <x> retained checker evidence", remove the worktree and
   branch, and tell the agents to rebase.
