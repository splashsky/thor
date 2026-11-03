# Checker oracle observations

Reference: `dev-2026-10-nightly:84bc3fc`, SHA-256
`19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`.
The following measurements are local to this compiler, Windows, its library
root, and the specified flags. Raw sources, status codes, and JSON streams are
under `build\m3oracle-evidence\`.

- In 20 runs each with default threads and with `-thread-count:1`, four
  same-line body errors in separate files produced identical streams
  (`multi_parallel`, `multi_single`). A program with errors in a user package
  and two files of an imported package was also stable across both sets of
  20 (`packages_parallel`, `packages_single`). Imported-package errors were
  reported alongside user-package errors, not grouped by package.
- Output order in the probes follows source byte offset across files, not
  filename, package, or line alone. At equal offsets, further position fields
  and path break ties. Warnings and errors participate in the same position
  order (`warning`). The upstream `error.cpp` comparator uses `token_pos_cmp`;
  `tokenizer.cpp` compares offset, line, column, then path.
- In the sequential 50-body probe the default limit retained 36 errors
  (`budget_default`), while `-max-error-count:3` retained three (`budget_3`).
  They were the last source bodies, sorted after collection, not the first
  source positions. This is a property of that probe, not a general guarantee
  of traversal order. The default-thread budget probe yielded 19 distinct
  streams in 20 runs; its single-thread counterpart yielded one
  (`budget_parallel`, `budget_single`). Use the sequential result as the
  oracle when a case exhibits this variation. The two-error budget probe
  retained three warnings in addition to two errors (`warning_budget`).
  Promotion changes both severity and the outcome (`warning_budget_promoted`).
- A syntax error in one file suppressed a checker error in another (`phase`).
  The ordering/warning/phase probes use `-no-entry-point -json-errors`; the
  sequential probes additionally use `-thread-count:1`. The warning probe
  does not promote warnings.

## Package rules sampled

The `m3_*` cases use the configured package-check flags except where entry
checking or unpromoted warnings require otherwise; rejected cases request JSON.
The installed cases and `build\m3oracle-evidence\probes\` retain the inputs
and individual observations.

- File-private names are visible within their file; sibling files do not see
  them and may independently declare the same name. Selected file-level
  `when` declarations participate in the package scope.
- An import name is file-local. An import can shadow a package declaration
  of the same name in its own file while a sibling file sees the declaration.
  Package-private members report not exported; file-private members report
  not declared. `using import` is rejected by parsing. Cyclic local imports
  are rejected even when declaration values themselves need not cycle.
- A `main` procedure may be in any file of the initial package; its required
  type is `proc()`. Mutual value-containing structures fail, while pointer
  and slice indirection permit recursive structures. Initializers follow
  cross-file dependencies, as checked by an executable case.
- Procedure-group members can come from other files or imported packages.
  Foreign import names are file-local, while foreign declarations contribute
  to package scope. `#config` defaults and command-line overrides affect
  package-level assertions and `when` selections; `#defined` inside a body
  does not treat the config key alone as a declared identifier.

The reference source was inspected read-only at commit
`84bc3fc2100b0f7880a3af37f71bccdcda41c6f9`; executions, not upstream
implementation, determine these observations.
