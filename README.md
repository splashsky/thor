# Thor

A direct-to-machine-code compiler with behavior compatibility against the
system reference compiler. Correctness comes first, performance second, and
observability third. Diagnostics are designed for people.

Reachability and dead-code elimination are default, first-class design requirements
across normal build modes, with explicit roots and preservation of required effects.

## Workspace

| Directory | Purpose |
| --- | --- |
| `src/` | Compiler components with explicit public contracts |
| `config/` | Toolchain selection, command protocols, dependency policy |
| `tests/corpus/` | Original positive, negative, and runtime programs |
| `tests/tooling/` | Differential runner and repository-policy regression tests |
| `tools/` | Standard-library-only verification tools |
| `docs/` | Architecture, diagnostics, compatibility, contributor guidance |
| `docs/internal/` | Implementation notes and progress |
| `build/` | Ignored local build products |
| `artifacts/` | Ignored differential evidence and reports |

Python 3.11 or newer and the compiler selected in `config/toolchain.json` must
be on PATH. Override the reference executable with `--reference <path>` or the
`THOR_REFERENCE` environment variable. No third-party Python packages are needed.

```sh
python tools/build.py
python tools/check.py
python tools/corpus.py reference
python tools/corpus.py self-test
python tools/corpus.py compare --candidate path/to/compiler
python tools/corpus.py compare --candidate path/to/compiler --single-file --case tag_warning_align
```

`reference` checks the corpus against its independent expected outcomes.
`self-test` exercises both differential paths with the reference executable and
is labeled as harness validation. `compare` requires a distinct candidate binary
and compares compilation and execution. Commands return nonzero on a mismatch,
timeout, tool failure, or invalid configuration. Each run writes a fresh evidence
directory and prints its report path.

Run the required verification commands manually before committing; see the
repository rules and contributing guide for when each command is required.

Read [the repository rules](AGENTS.md), [architecture](docs/architecture.md),
[compatibility contract](docs/compatibility.md), and
[contributing guide](docs/contributing.md) before making changes.
