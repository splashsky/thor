# Contributing

Follow `AGENTS.md`. Start changes at the owning component's contract. Keep commits
focused on one behavior or one seam migration. A review should be able to explain
the invariant before inspecting its implementation.

Reachability and dead-code elimination are default, first-class compiler
capabilities. Review each semantic/IR/backend change for roots, dependency edges,
effects, retention reasons, and reference-required checking. Include focused
tests for both removal and mandatory retention when changing liveness behavior.

Run `python tools/check.py` manually for every change. Run
`python tools/corpus.py reference` when changing fixtures or protocols, and run
the distinct-candidate comparison for language behavior changes; retain the
report. Verify the content being committed. Changes to
the runner must include a regression that would fail with the old behavior.
Component test files live inside their package with an `_test` suffix before
the configured source extension. Repository checks discover and execute them
with strict style, vetting, and warnings treated as errors. Test-only dependencies
belong in `test_imports`; do not add them to production allowlists.
Do not weaken independent expectations to accommodate a compiler disagreement.

For quick feedback, run the affected component's focused tests and select nearby
corpus cases with repeated `--case <id>` options. `--single-file` is useful for
explicitly selected file-mode probes, but does not replace package-mode checks.
After the final edit, run the required full checks manually once rather than
repeating them during each focused iteration.

Corpus commands accept `--jobs <count>` to run independent cases concurrently;
the CLI defaults to one. For example, `--jobs 4` uses four workers. Each case
retains its own inputs and process records, and reports remain in manifest order.
Reduce the count if resource contention causes timeouts; timeouts remain failures.

Add fixtures in a named package directory and register them in the manifest.
Keep each program small and deterministic. Use exact expected streams and exit
codes. For negative cases, specify a fragment unique to the intended diagnostic.
Record provenance for any imported fixture; the repository does not assume an
upstream project's license grants unrestricted fixture redistribution.

Configure executable paths locally with CLI overrides or environment variables.
Edit protocol argument arrays in `config/toolchain.json` for a different CLI;
arguments are passed without a shell. A standalone `{flags}` entry expands the
case's explicit flags. Other placeholders are `{source}` and `{output}`.
`python tools/build.py` builds the candidate with the configured source suffix
as build metadata; `candidate_build.source_suffix_flag` supplies its command
argument and `{source_suffix}` placeholder.

Do not commit artifacts, generated compiler output, personal paths, or environment
secrets. Implementation notes, milestone lists, and progress belong exclusively
in `docs/internal/`.
