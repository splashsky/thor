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
  Main carries integrations g through ad; the last row of the integration table
  in `progress.md` is the current baseline.
- Production `thor check` still uses the old checker, so production compare
  counts move little until the single switch. Retained progress is measured
  with `tools/retained_coverage.py --intrinsics-profile 11` (the reference
  library defines both `Atomic_Memory_Order` and `Fast_Math_Flag`).
- The user-approved graph-scoped diagnostic-obligation ledger and completed
  development results are in force. Completion requires no uncovered
  constructs or outstanding obligations; it is not the production switch.
  The diagnostic inventory and audit are incomplete and gate that switch.
- All `base:runtime` declarations resolve; the profile-`11` empty-main body
  census has zero stops and zero diagnostic bodies, and its normal graph probe
  reports a completed check with no findings. A body census reports individual
  first stops, not proof of complete body checking.
- The full profile-`11`, four-job census has 3,016 covered matches, zero
  mismatches, 4,517 uncovered cases and zero tool failures across 7,533 cases.
  Ten initial covered mismatches from invalid `or_else` expression statements
  are now blocked by the general `Invalid_Expression_Statement` obligation.
  The four r10 probe failures no longer fail as tools. Raw records, the first
  failing census, and the final ranked report are in `build/evidence/r11/`.
- A program importing `core:fmt` reaches Bodies; its body census has 799 stops
  and two diagnostic bodies. `examples/demo` stops in Resolution at
  `core/math/big/api.odin:156:12` (`Procedure_Group`).

## Next steps

1. Classify the diagnostic inventory and resolve ledger obligations, including
   invalid expression-statement recovery. Continue `core:fmt` bodies and
   `examples/demo` resolution; rerun the census after each batch.
2. Continue cross-owner queue items: cyclic `when` choice trials,
   foreign-block `when` ordering and conditional rejection diagnostics
   (compose with decl's collector);
   constant struct-composite field initializers; optional-ok multi-declarations;
   dynamic/global-context feature effects; full vet; instrumentation hook
   retention; foreign import path lists and mixed link-name collisions.
3. Drive retained coverage to the switch criteria: every corpus case plus
   `base:runtime`, `core:fmt` and `examples/demo`, library bodies checked
   strictly, no tool failures or timeouts, and every reachable diagnostic site
   classified as modeled, ledgered, or unreachable for the selected options.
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
