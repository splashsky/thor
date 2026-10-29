# Contributing

Follow `AGENTS.md`. Start changes at the owning component's contract. Keep commits
focused on one behavior or one seam migration. A review should be able to explain
the invariant before inspecting its implementation.

Reachability and dead-code elimination are default, first-class compiler
capabilities. Review each semantic/IR/backend change for roots, dependency edges,
effects, retention reasons, and reference-required checking. Include focused
tests for both removal and mandatory retention when changing liveness behavior.

The tracked pre-commit hook runs repository checks and the reference corpus.
Enable it in additional clones with `git config core.hooksPath .githooks`.
On Unix systems, also run `chmod +x .githooks/pre-commit` if needed.
The hook verifies the working tree; stage the verified files before committing
and do not use partial staging to substitute unverified content.

Run `python tools/check.py`, then `python tools/corpus.py reference`. Run the
candidate comparison for behavior changes and retain the report. Changes to
the runner must include a regression that would fail with the old behavior.
Component test files live inside their package with an `_test` suffix before
the configured source extension. Repository checks discover and execute them
with strict style, vetting, and warnings treated as errors. Test-only dependencies
belong in `test_imports`; do not add them to production allowlists.
Do not weaken independent expectations to accommodate a compiler disagreement.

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
