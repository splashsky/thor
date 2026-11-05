# Behavior compatibility

The selected system Odin compiler is the executable oracle. Compatibility is
relative to its measured binary/version, host, selected target, libraries,
flags, and process environment. It is not a claim about every historical or
future release. Upstream documentation provides context:
[language overview](https://odin-lang.org/docs/overview/),
[test runner](https://odin-lang.org/docs/testing/).

The goal is 1:1 observable behavior: lexical and syntactic acceptance, static
semantics, compile-time evaluation, diagnostics, data layout, ABI, runtime
behavior, package resolution, CLI behavior, and target-specific code generation.
Executable byte identity and equal compilation time are not semantic requirements.
Undefined or environment-dependent behavior must be isolated and documented,
never silently used as a portable oracle.

When parse-phase output depends on the reference's parallel scheduling, the
compatibility oracle is its sequential `-thread-count:1` output. Corpus cases
whose parallel output varies pin that flag explicitly.

A reference crash or assertion is not an oracle or a valid corpus rejection;
fuzz evidence records it separately, and the candidate must exit normally with
diagnostics rather than crash.

To read the reference's algorithms, use a local, Git-ignored clone at
`upstream/odin`, checked out at the commit named in the reference's version
output (`git clone --filter=blob:none https://github.com/odin-lang/Odin.git
upstream/odin`, then `git -C upstream/odin checkout --detach <commit>`). Verify
that `git -C upstream/odin rev-parse HEAD` matches that commit before you rely on
it. The clone explains behavior only; reference runs remain the oracle, and no
upstream code, comments, or fixtures may be copied into this repository.

## Corpus protocol

`tests/corpus/manifest.json` contains explicit IDs, categories, package paths,
mode (`check` or `run`), compiler exit code, compiler flags, and runtime input /
arguments / expected byte streams / exit code. Negative cases include a required
diagnostic fragment to confirm the intended failure. Fixtures are original work.
An optional `library_root` selects a fixture-local `ODIN_ROOT` for both compilers.
Cases may also specify `diagnostic_position` with byte `offset` and one-based
`line`/`column`. These cases explicitly request structured compiler errors;
the intended diagnostic must carry the expected coordinates. Successful programs
can assert warnings the same way. Optional `diagnostic_severity` (`error`,
`warning`, or `info`) requires a position and binds severity, message fragment,
and coordinates to the same structured diagnostic. Compilation exit remains an
independent expectation, so a promoted warning cannot satisfy a successful case.
This does not
replace full stream comparison or change its normalization policy.
There are no expected failures or silent skips. Adding targets requires explicit
target metadata and fixtures; the initial corpus uses the compiler's host target.

The runner validates the entire manifest before invoking tools. It copies each
package into an isolated workspace once, then compiles the same immutable source
with both tools into separate output directories. Runtime programs run from the
same source directory with the same stdin, arguments, and environment. Inputs
are deterministic, single-process, and do not access external state.
An optional `source_directory` sets the copied package directory's single safe
name, allowing path-encoding cases; it defaults to `source` and cannot collide
with the reference or candidate output directories. Both compilers receive the
same path, and the usual source-path diagnostic normalization applies.

The reference must satisfy independently authored expectations. A matching
candidate cannot excuse a broken reference fixture. Both compilers' statuses,
stdout, and stderr are compared; runtime statuses and streams are byte-exact.
Compiler streams normalize only the run's source/output directory paths, including
slash variants. No line-ending, whitespace, color, timing, or message filtering
is applied. Raw streams are retained in base64 alongside normalized comparisons.
Different diagnostic styles fail comparison visibly.

For focused frontend investigation, `--single-file` explicitly selects the
configured file-check protocol instead of the package protocol. It requires
one or more explicit `--case` IDs or a `--case-list` UTF-8 file containing one
ID per line. A case list can be combined with `--case`; duplicate IDs collapse,
and the manifest order determines execution order. Empty, malformed, or unknown
IDs fail before compilation. Case-list reports retain the exact file bytes,
their SHA-256, and the complete selected IDs, including if execution later fails.
Each selected case must be check-only with exactly
one top-level source file; invalid selections fail rather than being skipped.
Each compiler receives that same file, with its own configured file-mode
arguments and the case's flags. The working directory and source digest still
cover the complete fixture directory. Reports identify `source_mode` as
`single-file`; this mode is not evidence of package-mode compatibility. The
same independent expectations, exact stream comparison, distinct-candidate
requirement, and raw evidence apply. File-mode expectations may differ from
package mode and are not silently adjusted.

Source byte fixtures use a binary Git attribute when actual CR/CRLF bytes are the
subject of the test. Their source suffix remains configured normally; the attribute
preserves test bytes across checkouts instead of normalizing them.
Every other file under `tests/corpus/cases` must contain LF bytes rather than CR
bytes. `tools/check.py` enforces this policy using `git check-attr` to recognize
binary exceptions.

Timeouts, missing tools/artifacts, unexpected exceptions, and compiler crashes
are failures. Negative compiler exits are explicit (normally 1), so a crash is
not treated as rejection. A successful build without an executable is a failure.
`compare` rejects a candidate with the same binary digest as the reference.
`self-test` intentionally uses the same tool twice and labels reports accordingly.

Each run has a unique artifact directory with JSON process records and a report.
Each completed case writes its own result immediately; the summary report is
written at the start and when the run finishes or fails. Inspect the case records
for progress during a run or after an interruption.
Before creating a run directory, the runner retains only the most recently
modified run directory. Once the final report is saved, it removes the others,
including when execution raised an error. If writing the report fails, previous
evidence is retained. An interrupted or forcibly killed run may leave both the
previous and current directories until the next invocation. Unowned files are
ignored, and redirected run directories are refused. Copy evidence outside
`artifacts/corpus` before the next run if it must be archived; this is a
run-count policy, not a byte limit. An operating-system lock rejects overlapping
corpus invocations and is released on process exit. `--jobs` still permits
concurrent cases within one invocation. Cleanup failures are reported as errors.
Records include raw byte streams, statuses, duration, cwd, complete argv, input
digest, invoked and resolved compiler paths, real binary SHA-256, measured version, platform, machine, and
environment digest. The full inherited environment is not stored because it can
contain credentials. Explicit nonsecret overrides are recorded. Reports identify
the manifest and toolchain configuration by digest. Keep evidence local and
review it before sharing. No report is an automatically accepted baseline.

## Coverage growth

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Test retained effects and removed pure
work independently. Cover entry/export roots, foreign callbacks, initialization,
finalization, reflection, address escapes, recursion, cycles, traps, and conditional
compilation. Match the reference's checking behavior for unreachable declarations;
neither eagerly checking everything nor skipping all dead declarations is a safe
substitute. Linker collection alone does not establish this capability.

Grow the corpus with minimized regressions across syntax, typing, generics,
polymorphism, context, allocators, calling conventions, foreign interfaces,
standard-library interaction, reflection, bounds checks, traps, package loading,
linkage, and CLI behavior. Add target matrices and randomized differential tests
with recorded seeds as their protocols become explicit. Keep ABI/layout fixtures
separate from portable semantics. See internal notes for implementation progress.
