# Path to parity

The goal is observable 1:1 behavior with the configured upstream compiler for
the selected target, libraries, flags, and environment. This includes errors,
warnings, CLI, package loading, compile-time evaluation, generated programs,
and runtime behavior. The corpus is evidence, not proof of complete parity.
There is no LOC or test-count target: remove work only when its responsibility
and evidence are preserved.

## First: simplify the frontend

1. Establish a fresh, distinct-candidate package-mode baseline and retain raw
   results. Use focused single-file comparisons for diagnosis, not as a package
   compatibility claim. Record compiler versions and binary digests.
2. Prototype retaining complete parsed syntax for the checker, instead of
   discharging and reparsing regions. Make the driver coordinate packages and
   stages rather than own most semantic rules. Compare the prototype against
   existing syntax, diagnostics, and semantic tests before replacing a path.
3. Consolidate checking around shared representations of scopes, symbols, types,
   operands, constants, and diagnostics. Replace shape-specific recovery only
   when the general rule preserves the reference's checking and diagnostic order.
   Avoid adding duplicate passes, per-case APIs, or mandatory machinery without
   an observable correctness or ownership need.
4. Migrate incrementally. For every replacement, preserve the old behavior and
   tests until the new path is verified, then remove the superseded code and
   obsolete contracts together. Do not silently accept unexamined input.

## Complete the compiler

- M3 removes the regional parser entries after the general checker consumes the
  retained whole-file tree.
- M3 must preserve the reference's invalid exact-value components inside
  imaginary constants. The acceptance and use probes are retained in
  `build/m2fix-number-probe/imag-use.json`; the reference exact-value
  construction is recorded in `build/m2fix-number-probe/reference-exact-value.cpp`.
- M3 must also resolve reference-accepted deeply nested pointer types without
  issuing the checker's spurious type-as-expression finding. The generated
  inputs and results are in `build/m2fix-1/nesting/results.json`.
- Support package discovery, imports, build configuration, libraries and the
  reference's checking and error recovery across files.
- Complete expressions, declarations, calls, procedures, control flow, generics,
  directives, builtins, foreign interfaces, reflection and target-dependent rules.
  Consult the retained per-topic notes for observed edge cases and open audits.
- Carry checked semantics into typed IR, direct machine-code emission, objects
  and linking. Implement default reachability/DCE without discarding required
  checks, initialization, effects, traps, exports, reflection or escaped addresses.
- Exercise real packages and runtime programs, as well as minimized positive,
  negative and diagnostic cases. Test targets and configurations explicitly;
  retain seeds and minimized regressions for generated cases.

## Verification

Run the repository checks for changes, reference corpus checks for fixture or
protocol changes, and distinct-candidate comparisons for behavior changes, as
specified in `AGENTS.md`. Keep exact stream and exit comparisons, independent
expected outcomes, intended-rejection checks, and raw evidence. A smaller test
suite is acceptable only if it preserves coverage of the removed tests' distinct
behaviors and failure modes.

The previous detailed milestone checklist is in Git history; topic notes remain
available for reference evidence. Do not duplicate that history in the active plan.
