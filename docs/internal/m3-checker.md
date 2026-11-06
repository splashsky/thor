# Retained-tree checker (M3)

This is the internal design and status document for the retained-tree checker
in `src/semantic`. The semantic contract (`src/semantic/CONTRACT.md`) is
authoritative for every public and package-private seam; this document records
decisions, reference findings, ownership and open work, and does not restate
the contract.

## 1. Purpose and status

- Production `thor check` still uses the previous checker. The retained
  checker (`retained_*.odin`, `collection.odin`) is reachable only through the
  opt-in development entry (`retained_check_program`) and the driver probes
  described in section 5.
- The development entry reports uncovered constructs or diagnostic obligations
  with source locations, and reports completed checks with their findings.
  Completion is not a production compilation; a probe failure or timeout is
  never a valid source rejection.
- The user approved replacing the final barrier with a graph-scoped obligations
  ledger and a completed result when no uncovered construct or outstanding
  obligation remains. This is a planner decision, not a production switch.
- False generic `where` diagnostics retain `Generic_Where_False` until
  reference repetition under worker scheduling is modeled. In repeated
  reference runs, the existing `m3generics_proc_where_count_false` and
  `_wrapped` fixtures emitted either one or two copies with default threading;
  repeated single-thread runs emitted one.
  The diagnostic audit remains a switch requirement; see
  [the diagnostic audit](m3-diagnostic-audit.md).
- The single switch ("m3-switch") happens once retained coverage includes every
  corpus case plus `base:runtime`, `core:fmt` and `examples/demo`, with library
  bodies checked strictly, and the diagnostic audit classifies every reachable
  reference diagnostic site as modeled, ledgered, or not reachable for the
  selected check options. Corpus comparison is not proof of compatibility.
  At the switch the old checker, its regional parser
  entries and the old-checker topic notes in `docs/internal/` are deleted
  together. Until then retained-only corpus cases fail in production
  comparisons; those failures are recorded, never baselined.

## 2. Design rules in force

These are planner decisions. Change them only through the planner.

- **Diagnostic obligations (user approved).** Record each unmodeled reference
  diagnostic obligation at the visited site, including its kind, source span,
  and Thor origin. Unknown or unaudited categories fail closed. Completion
  requires both an empty ledger and no uncovered constructs, and publishes
  warnings as well as errors in reference order. The development probe compares
  completed results exactly; production checking remains on its current path
  until the separately approved switch.
- **Completeness by construction.** Scopes are filled by collection and lookup
  returns what is there, as upstream does. There is no per-use re-proof
  machinery. Sequential local insertion makes a local visible after its
  declaration statement is checked, so `x := x` sees the outer `x`.
- **Deferral.** The only legitimate deferral is a file-level `when` forward
  reference, handled by upstream's ordering (global conditional sources are
  scanned and resolved as a graph, not in source order against a partial
  scope).
- **Recursion without rollback.** Each entity has a resolution state and the
  checker keeps a type path. A Named type is allocated before its base is
  resolved, so legal pointer recursion works and illegal cycles are found on
  the path. Do not roll back artifacts to recover from recursion.
- **Cycle errors.** Cycle reports are separate budgeted errors. Tie order follows
  upstream `error.cpp` sorting. One cycle report is one error value including its
  continuation lines.
- **No syntax-shape gates.** Coverage and diagnostics follow semantic facts.
  Parentheses and other wrappers are transparent unless a reference run proves
  an exception (section 3 lists the proven ones). Every regression pairs a bare
  form with a `_wrapped` form. Existing fixtures are never extended; new forms
  get new cases so earlier evidence stays comparable.
- **One name-lookup entry.** All retained name lookup goes through
  `retained_lookup_checked`.
- **Intrinsics inventory.** decl keeps one `Builtin_Kind`-indexed
  `RETAINED_INTRINSICS` array. The invalid-kind entry holds catalogued
  undispatched names with reserved IDs `0x8000_0000 + index`; their calls fail
  closed. The enumerated array lets the compiler enforce completeness.
- **Exact values.** The exact-value engine (`exact*.odin`) is the only constant
  arithmetic. It keeps scalar components separately (including invalid
  components of complex and quaternion values), folds and converts with
  explicit width, signedness, byte order and division policy, borrows caller
  output buffers, reports `Too_Small` for retry rather than as a source error,
  and emits no diagnostics. The checker never adds another constant arithmetic
  implementation.
- **Types and operands.** Types have allocation-independent identities in a
  graph-scoped artifact with explicit unresolved/resolving/resolved states.
  Named definitions are nominal, aliases transparent, unnamed composites
  structural per the reference rules. Layout comes only from the injected
  `target.Description`; missing target evidence stays uncovered. Operands carry
  the reference addressing mode, a type handle, provenance and, for constants,
  an exact-value handle; untyped kinds persist until conversion. Assignment and
  conversion share one rule engine.

## 3. Reference behaviors

Established with reference `dev-2026-10-nightly:84bc3fc` (SHA-256
`19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`),
Windows/amd64, `-thread-count:1` where ordering matters. Corpus case IDs are
given where a case exists.

### Phases, ordering and budgets

- After a syntax or graph error the checker does not run; held collection findings are not published (`m3compose_parse_suppresses_held`).
- Unpromoted warnings do not stop checking; the checker error can print before an earlier-produced parse warning (`m3compose_warning_before_check`, `m3compose_warning_before_parse_error`).
- Package order: runtime first, then by remaining dependency count and path; an import cycle reports import-path findings and checking continues (`m3compose_import_cycle`).
- Imports are bound graph-wide before conditional and foreign sources are resolved; entity source order is package order, sorted filename, declaration order, byte offset.
- Globals are checked in dependency SCC groups, then file-scope directives, then queued procedure bodies (nested after parent); library bodies are checked.
- Published findings sort by byte offset, line, column, then full path, not by phase or file (`m3compose_files_duplicate`, `m3compose_imported_errors`, `m3compose_global_body`).
- Same-position findings merge: the retained record supplies headline and severity, other continuation text is appended; JSON `error_count` counts merged records including warnings; text mode prints no `N errors` summary.
- Default error limit 36; `-max-error-count` must be positive; the first error exceeding the limit triggers print and exit without being appended (`m3compose_error_limit`).
- Held collection findings keep the first limit errors and all warnings, add all held counts, and exit before checking when over the limit (`m3compose_held_default`, `m3compose_held_limit`).
- Warnings do not consume the budget unless promoted (`m3compose_warning_limit`, `m3compose_warning_promoted_limit`).
- Standalone `-no-rtti` on Windows/amd64 is rejected by target initialization before parsing.
- Nonpositive `-thread-count` warnings precede source findings; after a failed collection option, another collection flag is treated as already set.
- `-internal-ignore-panic` suppresses the compile-time `#panic` finding while the expression stays diverging.
- Unix error-position style renders `path:line:column:` with the same excerpts and notes.

### Syntax accepted or rejected before checking

- `#relative(T)` pointer and slice types are removed: the parser diagnoses the syntax.
- `struct #no_copy` is rejected as an invalid struct tag (syntax error).
- Postfix `a..` is rejected (`Expected ';', got ..`).
- A label may be any expression before `:` in the parser; only the checker requires an identifier (`label_name_group`, `label_name_number`, `label_name_selector`).
- Simple-statement placement inside a foreign block nested in a procedure follows the procedure context, not the foreign flag (`unroll_foreign_procedure`, `unroll_checked_foreign`).
- An imaginary literal whose magnitude lacks exponent digits (`1e+i`, also `j`/`k`) is accepted; its invalid component compares unequal to itself (`m3exact_imaginary`, `m3exact_complex_arithmetic`, `m3compose_imaginary_magnitude`).

### Types

- Using-subtype through an intermediate pointer carrier yields the outer pointer, not the nested field's address (`m3_type_using_subtype_pointer_field`).
- `A :: ^A`, `^^A`, `[]^A`, `[^]^A` report `Invalid type usage 'A'`; `[]A`, `[^]A`, `^[]A`, `^[^]A`, `struct {next: ^A}`, `union {^A}` are accepted.
- Anonymous struct spellings list up to 16 fields; 17 render as `struct {17 fields...}` with struct flags kept.
- A `distinct` wrapper around a SIMD vector is rejected.
- A `using` procedure parameter has the same structural signature identity as an ordinary parameter.

### Declarations, universe and foreign

- A file-scope `when` condition may use a declaration inside a later selected `when` (`m3decl_when_forward_condition`).
- Runtime `@(builtin)` declarations such as `make` are visible without an import, so they belong to the universe (`m3decl_runtime_builtin_visibility`).
- `when true { true :: false }` is contradictory, not a selected branch.
- All 270 catalogued intrinsic procedure names report `Cannot assign built-in procedure`; the nine intrinsic type names check as type aliases.
- An unaliased import from directory `bad-name` is rejected; the aliased form is accepted (`m3decl_invalid_import_name`).
- `foreign import "system:abc.lib"` is accepted on windows_amd64 and rejected on js_wasm32 (invalid library name, undeclared `abc`); `.o` is accepted on both (`m3decl_foreign_implicit_paths`, `m3decl_foreign_implicit_wasm`).
- Missing relative and `system:` libraries do not fail `check`; constant path
  lists and `.o` files are accepted (`m3linkage_foreign_paths` and `_wrapped`);
  invalid attributes, nonconstant paths and duplicate library names are
  rejected. Foreign-import attributes, path-value and forbidden-extension
  findings can coexist with body findings; their published order follows
  source positions (`m3linkage_foreign_order` and `_wrapped`).
- A resolved foreign-import path with a case-insensitive C, C++ or header
  extension is rejected after procedure bodies (`m3linkage_foreign_source` and
  `_wrapped`); an ordinary system library path is accepted
  (`m3linkage_foreign_literal` and `_wrapped`).
- Link names are compared after body checking, grouped by name and in source
  order within each name. Similar foreign signatures are accepted, and
  different parameter counts are rejected at the later procedure naming the
  earlier one (`m3linkage_foreign_equal`, `m3linkage_foreign_different` and
  their `_wrapped` forms). A foreign procedure following an Odin procedure
  with the same link name may coexist with a similar signature; an Odin
  procedure following a foreign procedure is rejected
  (`m3linkage_mixed_foreign_later`, `m3linkage_mixed_odin_later` and their
  `_wrapped` forms). Exported and private procedures participate, excluded
  conditionals do not, and foreign procedures cannot use the reserved name
  `main` (`m3linkage_export_private`, `m3linkage_unique`,
  `m3linkage_foreign_reserved` and their `_wrapped` forms).
- `odin check` does not accept `-sanitize`; `ODIN_SANITIZER_FLAGS` is a named `u32`-backed bit set.
- `intrinsics.is_package_imported` tests parsed package names (not aliases or directories), including the initial and runtime packages but not the virtual intrinsics package.
- In typed multi-declaration cycles, assignment findings can change the visible cycle messages.
- Block constants are collected and resolved before that block's variables are inserted.
- Body `when 1 {}` reports `Non-boolean condition in 'when' statement`; a local declared before `when x {}` is not visible to it (`Undeclared name: x`).
- Body `when` conditions may use block constants and constants selected by earlier conditionals (`m3decl_when_package_constants`, `m3stmt_when_constants`).

### Statements

- A `@(static, rodata)` local rejects assignment to the variable and to an
  index whose immediate base is its unparenthesized name; parenthesizing the
  indexed base changes the reference result (`m3stmt_local_rodata_index` and
  `_wrapped`).
- Invalid thread-local model diagnostics truncate the displayed model at NUL
  (`m3stmt_local_thread_model_nul` and `_wrapped`).
- Ternary `if` and `?:` expressions are nonconstant even with constant
  operands; a ternary `when` takes the selected branch's constantness
  (`m3stmt_local_static_conditional`, `m3stmt_local_static_when_constant`
  and their wrapped variants).
- A repeated `default` is diagnosed at each later case, citing the first.
- A repeated default's primary span covers its entire case clause when it has
  a body, otherwise the `case` token; the first case remains the cited
  location (`m3ledger_duplicate_default`, `m3ledger_duplicate_empty`, and
  their wrapped variants).
- Termination skips checked local constants after a return using their
  associated control and block scopes (`m3ledger_return_constant`,
  `m3ledger_branch_constants`, and their wrapped variants).
- Bit-set membership assignment errors use the unparenthesized left operand;
  map membership retains the written parentheses (`m3ledger_bitset_key` and
  `_wrapped`).
- Deferred-declaration and return-in-defer findings use point spans.
- A blank-name local reports no new declarations with a suggestion and still checks the initializer.
- Missing union type-switch variants are reported before repeated cases; a type switch on `any` needs no exhaustiveness, and `#partial` on it reports and continues.
- A `defer` never inherits its child's divergence; an invalid break across a defer still affects missing-return analysis of the enclosing loop or switch.
- `or_return` in a defer reports the deferred-exit error; a void procedure reports the missing result first; an unnamed multi-result ending in a boolean reports the named-results finding first.
- A second binding in a bit-set range loop reports the binding-limit error.
- `#reverse` on an enum, a map (unordered-map error) and an interval (after checking bounds) are rejected (`control_directive_reverse_enum`, `control_directive_reverse_map`, `control_directive_reverse_range`).
- `#partial` on a non-enum scalar switch reports the tag error before cases; an untagged switch reports at the implicit-boolean span.
- `#unroll` intervals must be constant; the depth limit is 1024 iterations, nested ranges accumulate and report the crossing loop's own count; slices and dynamic arrays need an explicit factor; strings count encoded bytes or code units.
- Statement `using` without enabling reports the disabled-feature diagnostic (`m3stmt_using_disabled`).

### Builtins

- `typeid_of` rejects a typeid-valued expression (`Expected a type for 'typeid_of'`); `type_info_of` accepts it.
- `size_of(&x)` warns before checking the operand; an outer parenthesis suppresses the warning (a proven wrapper exception).
- `type_of` given a type expression-checks it before the type query.
- `offset_of`/`offset_of_by_string` on a `using` bit-field member at a nonzero bit offset aborts the reference in `types.cpp`; that crash is not a rejection oracle.
- `clamp` mismatches name all three types at the call; `min`/`max` report the first adjacent mismatched pair at the left argument; nonordered type operands are reported before arity.
- An invalid first operand to numeric builtins can add a second diagnostic at the call.
- `byte_swap` accepts SIMD integer/boolean vectors of at least two total bytes and rejects floating SIMD elements.
- Illegal atomic load/store and fence orders highlight the name of a bare
  implicit selector, but retain a parenthesized or qualified argument's full
  span (`m3ledger_atomic_order` and `_wrapped`).
- Bit-count constants fold with the target width and the reference's negative-magnitude behavior.
- Disabled-RTTI diagnostics come after arity and before argument checking.
- `#panic` messages truncate at NUL; in a named top-level procedure `#panic` and false `#assert` add the signature note.
- `#caller_expression` outside a parameter default is an error and keeps a string value.

### Generics

- Instances render with labels, e.g. `Maybe($T=int)` and `Box($T=Pair($T=int, $U=string))` (`m3generics_record_instance_render`).
- In a record parameter list `T: typeid` is a type parameter but `T: (typeid)` is a constant (`Expected a constant value for this polymorphic type argument`); `(Box)((i32))` equals `Box(i32)` (`m3generics_parenthesized_typeid`).
- In a group, `proc{int}` is a non-procedure entity but `proc{(int)}` is an invalid parentheses expression (`m3generics_group_invalid_members`, `m3generics_group_parenthesized_members`).
- A nested group selected from another package is a non-procedure entity;
  valid sibling overloads remain usable (`m3generics_group_nested_selector`
  and `_wrapped`).
- A parenthesized `identity` assigned to `proc(int) -> int` yields a nil procedure value (`m3generics_procedure_value_identity`).
- Unmatched generic overload signatures preserve parameter parentheses and
  render a parenthesized result as `(: T)`
  (`m3generics_group_return` and `_wrapped`).
- Generic group results retain pointer, multipointer, slice and nested
  parentheses around inferred types in trial and unmatched signatures
  (`m3generics_group_pointer_result` and `_wrapped`).
- Group scores: unconstrained generic −2; `#any_int` distance 10; cross-family constants distance 3; scores sum across arguments (`m3generics_group_any_int`, `m3generics_group_cross_family`).
- Untyped boolean constants score distance 3 for integers, then are rejected after selection; only the selected candidate reports conversions (`m3generics_group_bool_rank_conversion`).
- Common concrete group-parameter types supply hints to positional arguments,
  after arity filtering; implicit enum selectors use that hint
  (`m3generics_group_common_hint`, `m3generics_group_hint_arity`, and their
  wrapped forms). Differing enum parameters leave a selector deferred for
  candidate-specific checking (`m3generics_group_deferred_selector` and
  `_wrapped`).
- Ambiguous calls with sliced arguments list the checked slice type and the
  tied concrete or instantiated signatures in candidate order
  (`m3generics_group_slice_expression_ambiguous`,
  `m3generics_group_slice_expression_poly_ambiguous`, and their wrapped forms).
- On equal scores value-polymorphic beats concrete, then constrained beats unconstrained; the score sort is unstable above eight matches (`m3generics_group_ambiguous_nine`).
- An unknown declaration attribute can precede group membership errors (`m3generics_group_attributed_error`).
- `..$T` accepts a spread slice; individual arguments report an ambiguous polymorphic variadic call (`m3generics_variadic_body`); incompatible elements are rejected (`m3generics_variadic_bound_mismatch`).
- `#any_int` on a polymorphic type parameter is rejected at declaration with `$T` spelling (`m3generics_any_int_polymorphic_header`).
- A nonconstant identifier passed to a value parameter is rejected at the full
  argument; parentheses are retained in its displayed spelling but interior
  whitespace is removed (`m3generics_value_call_nonconstant_wrong_type` and
  `_wrapped`). A value-bound length mismatch is reported at the array argument.
- A named Boolean argument to an integer value parameter reports the same
  conversion error as its positional counterpart (`m3generics_value_named_bool`
  and `_wrapped`).
- An untyped integer passed to a Boolean value parameter reports its exact
  conversion error, including the `false` suggestion for zero
  (`m3generics_value_integer_bool` and `_wrapped`).
- Untyped floating-point arguments use the same zero suggestion and show their
  exact rational value (`m3generics_value_float_bool` and `_wrapped`).
- Untyped strings supplied to integer value parameters report their source
  spelling and exact value (`m3generics_value_string_integer` and `_wrapped`).
- Untyped booleans and strings supplied to floating value parameters, and
  untyped booleans or numbers supplied to string value parameters, report
  exact conversion errors; numeric zero suggests an empty string
  (`m3generics_value_cross_scalar` and `_wrapped`).
- A type supplied to a procedure value parameter is rejected as nonconstant
  (`m3generics_value_type_argument` and `_wrapped`).
- Boolean value parameters bind and reuse instances by their exact value
  (`m3generics_value_bool_binding` and `_wrapped`).
- Nonconstant Boolean value arguments use the same constant-required
  diagnostic as integer value arguments (`m3generics_value_bool_nonconstant`
  and `_wrapped`).
- Same-typed nonconstant floating, string, complex, quaternion and raw-pointer
  arguments use the constant-required diagnostic; type operands supplied to
  floating or string parameters do likewise
  (`m3generics_value_nonconstant_scalar` and `_wrapped`).
- Boolean value bindings are available to procedure `where` conditions and
  retain their type and value in false-condition details
  (`m3generics_value_bool_where` and `_wrapped`).
- `$T/[]$E` keeps the distinct type for `T`; a distinct slice does not match a plain slice pattern (`m3generics_syntax_specialized_slice`).
- False `where` reports type and exact constant spelling; a wrapped caller's location is its opening parenthesis (`m3generics_value_where_false`).
- Repeated false procedure `where` conditions merge in output, but each
  instance consumes an error-budget slot (`m3generics_proc_where_repeated_budget`
  and `_wrapped`).
- A nonboolean procedure `where` condition reports at the condition and at the
  full caller expression (`m3generics_proc_where_nonboolean` and `_wrapped`).
- Record `where` runs after binding and before fields, with the record keyword as caller location; multiple failures merge into one finding and duplicate instances are suppressed (`m3generics_record_where_false`, `m3generics_record_where_order`).
- A nonboolean record `where` condition reports at the condition and at the
  record keyword (`m3generics_record_where_nonboolean` and `_wrapped`).
- Value-layout self-cycles report at the record keyword; checking several cycles together can change later messages (`m3generics_cycle_bare`, `m3generics_cycle_order`).
- Record arity mismatch is reported before parameter binding; more findings can follow (`m3generics_record_arity_few`).
- An undeclared `$` result name nested under pointer, multipointer or slice
  prefixes reports at the name (`m3generics_return_nested_pointer`,
  `m3generics_return_nested_multi_pointer`, `m3generics_return_nested_slice`
  and their `_wrapped` forms).
- A `$` result name reports an undeclared-polymorphic error even when it
  repeats a parameter name, including the previous declaration location
  (`m3generics_return_redeclared_name` and `_wrapped`).
- A type passed to a record value parameter produces assignment and
  nonconstant findings at the same position; both consume error-budget slots
  even though the same-position rendering retains the first
  (`m3generics_record_value_type_argument_budget` and `_wrapped`).
- A value passed to a record type parameter reports the parameter name and
  argument spelling at the argument (`m3generics_record_type_value_argument_budget`
  and `_wrapped`).

## 4. Components and ownership

Files are owned by prefix. Unprefixed retained files are assigned below by
default; take ownership questions to the planner rather than editing another
component's files. Agents append short dated notes to their own subsection;
do not add evidence logs, counts or per-commit narration.

### core: types, operands, exact values, specialization

- Files: `retained_type*`, `retained_basic*`, `retained_typeid*`,
  `retained_field_tag*`, `retained_soa_pointer*`, `retained_operand.odin`,
  `retained_model.odin`, `retained_constant.odin`, `exact*.odin`.
- Covers the type vocabulary (basic, pointer, slice, dynamic, map, struct with
  layout tags and field tags, union, enum, bit set, bit field, matrix, SIMD,
  SOA, tuples, procedure signatures including diverging and optional-result
  flags), target-explicit layout, structural identity, assignment/conversion
  relations, using-promotion and subtype paths, diagnostic type rendering, and
  the exact-value engine.
- Queue: general specialization arity/argument diagnostics per upstream
  `check_polymorphic_record_type`; distinct/named-type spellings; bound the
  big-number scratch buffer.
- Notes:

### decl: collection, universe, declaration resolution, foreign and attributes

- Files: `retained_decl_*`, `retained_universe*`, `retained_entity_*`,
  `retained_import*`, `retained_procedure_handle*`, `retained_proc_convention*`,
  `retained_reference_scope_names_test.odin`, `collection.odin`.
- Covers pending collection of package/file declarations, imports (including
  attributed and virtual builtin imports), file-level and foreign-block `when`
  selection, universe and intrinsics installation from injected target, policy
  and metadata facts (unknown facts stay unbound), constant/enum/variable
  declaration resolution with cycle reports, foreign imports, blocks, members
  and their attributes, and procedure signature preparation.
- Known gaps: identity metadata (`ODIN_VERSION_HASH`, vendor, build-project
  name, microarchitecture, compile timestamp) is not supplied by the
  development probe; graph-wide link-name validation is incomplete.
- Queue: `@(builtin)` runtime entities; kernel32 foreign import names;
  forward `when`; the allocation failure
  (826 MiB peak) seen in the census on `shared_name_later_const_runtime`.
- Notes:
  - 2026-11-05: Active literal foreign imports with proven resolved paths
    pass post-body attribute and value checking; rejected extensions and
    path lists without per-entry resolution facts remain uncovered.
  - 2026-11-05: Unique graph-wide link names and foreign declarations with
    proven similar signatures pass the link-name gate; mixed names, other
    duplicate types and the reserved non-runtime procedure name remain
    uncovered. An Odin procedure in the runtime package may use `main`.

### builtins: builtin-call checking

- Files: `retained_builtin_*`.
- Covers dispatch by resolved builtin ID (never by spelling) for length,
  size and offset queries, numeric and complex/quaternion helpers,
  `min`/`max`/`clamp`, SIMD families, byte swap and bit counts, atomics,
  memory intrinsics, type predicates and queries, reflection with
  runtime-helper retention edges, `#panic`/`#assert`, and intrinsic effect
  classification. Unrepresented domains fail closed.
- Target: windows_amd64 only (`src/target` has no arm64).
- Queue: polymorphic-record introspection; explicit-order atomics; constant
  intrinsics; name the fixed-point runtime dependencies; record the timed-out
  test run as a bug.
- Notes:
  - 2026-11-04: A source-package test command timed out without output;
    its cause remains unconfirmed.

### stmt: statements, procedure bodies, lexical scopes

- Files: `retained_stmt_*`, `retained_statement.odin`, `retained_body*`,
  `retained_procedure_scope*`.
- Covers procedure bodies with parameter/result binding, blocks, locals and
  local constants, assignments, returns (including tuple expansion), `if`,
  loops, range loops, `#unroll`, value/enum/type switches with exhaustiveness,
  labels and branches, `defer`, body `when`, statement and parameter `using`,
  `or_return` statements, and termination/missing-return analysis.
- Queue: improve statement-owned retained first stops.
- Notes:
  - 2026-11-04: Sequential scopes replace the lexical proof; body `when`
    conditions are checked during collection and again at statement order.

### expr: expressions, selectors, calls

- Files: `retained_expr_*`, `retained_expression.odin`.
- Covers identifiers, literals, unary/binary operators, casts, composites,
  index/slice, selectors (struct, union, package, enum, SIMD, quaternion,
  promoted, implicit), ordinary calls with named/default/variadic arguments,
  conditional and `or_else` forms, directives, procedure literals and assembly
  use as a call argument.
- Queue: classify uncovered identifiers/selectors by procedure:line and owner
  and fix them; implicit selectors; `or_return`. Inline assembly is parked: it
  needs parser accessors for instruction operands (upstream `parse_asm_*`).
- Notes:

### generics: polymorphic procedures and records, instantiation

- Files: `retained_generic_*`.
- Covers deduction (type and value parameters, array/matrix/SIMD/map patterns,
  specializations), instance keys and reuse, `where` for procedures and
  records, record instantiation with recursion, procedure groups with
  reference scoring and diagnostics, and instance body checking.
- Queue: name the remaining linear scans; nested groups; value-parameter
  mismatches; polymorphic return deduction; `where` clauses.
- Notes:
  - 2026-11-05: Positional nonvariadic group calls with proven common hints
    check arguments once in the caller and reuse their operands in trials and
    selected calls. Deferred contextual operands and unproven hints fail closed.
  - 2026-11-04: Generic declaration lookup uses a checker-owned index; forks
    own their indexes and rollback invalidates entries before ID reuse.
    Group selection scans all memberships and re-scans preceding memberships
    for each selected member; no-match reporting scans memberships again.
    Concrete trials scan all symbols twice per candidate. Group signature
    validation, pairwise distinctness, self-cycle checking and instance-signature
    rendering also scan symbols by scope; lookup scans scopes and names.
    Template, header and candidate lookup scan declaration-file contexts.
    Instance-key reuse scans instances for an owner; record instance naming,
    state, completion, rendering and syntax matching scan instances by type.
    Generic parameter bindings and local header/deduction lists also scan.
  - 2026-11-05: Imported group replay accepts already resolved procedure
    declarations, and whole-graph resolution accepts the resulting group.
    A constant alias of an imported group still stops in declaration resolution.
    Indexing artifact membership or scopes requires mutation, fork and rollback
    correctness across their owners.

### compose: whole-graph composition, probes, coverage, cycle ordering

- Files: `retained_graph*`, `retained_check.odin`, `retained_diagnostic*`,
  `src/driver/graph_retained_*_test.odin`, `src/driver/graph_coverage_test.odin`,
  `src/thor/retained_options_probe_test.odin`, `tools/retained_coverage.py`.
- Covers `retained_check_program` (stages: collection, imports, `when`,
  resolution, directives, bodies), the diagnostic sink (budget separate from
  sorting and merging), option/policy/metadata transport from the probes, and
  complete early-exit comparison for source, graph and argument rejections.
- Last recorded first stops: `base:runtime` stops in resolution at
  `type_of(ODIN_DEFAULT_CALLING_CONVENTION)` (`core.odin:67`) with both
  intrinsics profiles attested, and at `intrinsics.Fast_Math_Flag`
  (`core.odin:37`) without; `core:fmt` and `examples/demo` exceed 120 s.
- Queue: rebase dropping uses of deleted machinery (`unverified_package_scope`,
  `conditional_sources_complete`, `package_bindings_proven`,
  `retained_package_bindings_enumerated`, and the probe census field
  `plain_bindings_proven`); keep both probe inputs (apply target feature
  overrides before the intrinsics profile); profile the fmt/demo 120 s timeout
  and `graph_load`; full census; bedrock; `Name` and `Checking_Options` stops.
- Notes:
  - 2026-11-06: Some `Procedure_Expression` body stops are recorded
    diagnostics, not unimplemented procedure-expression handlers. Completed
    bodies publish their ordered findings; earlier-stage recovery and the
    diagnostic audit remain separate obligations.
  - 2026-11-05: Three profile-`11` `-o:speed` samples with the recorded
    reference gave median graph-load/check times of 1.300/0.594 s for
    `core:fmt` and 1.482/0.662 s for `examples/demo`. Both stopped uncovered
    at `Field_Declaration` in `core/sys/windows/types.odin`; these are not
    complete-check timings. Reference checks for both inputs succeeded.
  - 2026-11-04: Namespace `when` sources now resolve matching declaration
    placeholders on demand, including nested and cross-file dependencies.
    Cyclic-choice trials, foreign-block source ordering, and complete
    conditional diagnostics remain separate obligations.
  - 2026-11-04: With Windows/amd64, reference
    `dev-2026-10-nightly:84bc3fc` (SHA-256
    `19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`)
    and an `-o:speed` probe (`52ac31fe98649dc82dd3c756423c5d77ed2e803e40615a4f9809e346ffd7c139`),
    three samples each with default checking options and intrinsics profile
    `11` for
    `base:runtime`, `core:fmt` and `examples/demo` stopped uncovered rather
    than timing out. Median graph-load/check times were 0.036/0.087 s,
    0.625/0.393 s and 0.769/0.487 s respectively. The fmt/demo first stop
    was `Field_Declaration` in `core/sys/windows/types.odin`; the runtime
    stop was `Type_Info_Integer` (`Value_Declaration`) in
    `base/runtime/core.odin:101`. Graph loading
    dominated the measured fmt/demo phases, but these early stops do not
    reproduce or explain the reported full-check timeout.
  - 2026-11-04: The full profile-`11`, two-job census had 664 covered
    matches, 5,327 uncovered, no mismatches and no tool failures. The
    top first stops were:

    | First stop | Owner | Cases |
    |---|---|---:|
    | `Value_Declaration` | decl / expr | 5,002 |
    | `Field_Declaration` | core / decl | 208 |
    | `Foreign_Block_Declaration` | decl | 29 |
    | `Identifier_Expression` | decl / expr | 19 |
    | `Name` | compose | 17 |
    | `Attribute_Entry` | unattributed resolution | 12 |
    | `Asm_Body_Region` | compose | 10 |
    | `When_Statement` | decl / expr | 9 |
    | `Asm_Group` | compose | 4 |
    | `Value_Declaration` | decl | 3 |
    | `Foreign_Value_Declaration` | decl | 3 |
    | `Import_Declaration` | compose | 2 |
    | `Attributed_Declaration` | decl | 2 |
    | `Name` | decl / expr | 2 |
    | `Expression_Statement` | decl / expr | 2 |

    There were no `Checking_Options` stops. Name diagnostics still require
    the later graph obligations and their reference emission order to be
    established before they can be published.
  - 2026-11-04: After replaying resolved type names, the profile-`11`,
    two-job census had 664 matches and 5,331 uncovered of 5,995 cases, with
    no tool failures. Empty main advances from `Type_Info_Integer` to the
    uninitialized `type_table` at `base/runtime/core.odin:284` (decl).
    A procedure-group replay sample stops at its first member identifier
    before producing a group operand (generics / expr).
  - 2026-11-04: On the same post-replay `-o:speed` probe and reference
    profile, median peak commit across three runs fell from 667.57 to
    444.48 MiB for `shared_name_later_const_runtime` and from 138.84 to
    118.07 MiB for empty main. A 29-case name/diagnostic subset retained
    byte-identical probe records, with no tool failures.
  - 2026-11-04: After selected-type registration, the profile-`11` census
    had 664 matches and 5,333 uncovered of 5,997 cases, with no tool
    failures. All 5,995 cases shared with the preceding census retained
    the same verdicts and first stops.

## 5. How to measure

All runs record the reference version and binary digest. Outputs go under
`build/` and stay out of Git.

### Probe executables

- Graph probe: the `src/driver` test executable built with
  `-define:THOR_M3_COVERAGE=true`. Its opt-in test
  `driver.graph_retained_development` reads:
  - required: `THOR_M3_ROOT` (library root), `THOR_M3_INPUT`,
    `THOR_M3_SUFFIX`, `THOR_M3_OS`, `THOR_M3_ARCH`;
  - optional: `THOR_M3_OUTPUT`, `THOR_M3_OPTIONS`, `THOR_M3_ERROR_LIMIT`,
    `THOR_M3_JSON_ERRORS`, `THOR_M3_STRING_OPTIONS`,
    `THOR_M3_ERROR_POS_STYLE`, `THOR_M3_PANIC_POLICY`,
    `THOR_M3_INTRINSICS_PROFILE`, `THOR_M3_TARGET_FEATURES`,
    `THOR_M3_BASE_FEATURES`.
  - `THOR_M3_BODY_CENSUS` optionally supplies a second output path together
    with `THOR_M3_OUTPUT`, enabling independent body-stop observations.
  With `THOR_M3_OUTPUT` it calls `retained_check_program` and writes one binary
  record: the first uncovered event or obligation, a graph/tool failure, a
  completed check, or an early source/graph rejection for comparison. Without
  it, it runs the per-package census and fails loudly with its report.
- `THOR_M3_INTRINSICS_PROFILE` is two characters: the atomic-memory-order enum
  bit, then the fast-math type bit. Set a bit only after verifying the
  selected reference has that exact profile. Target feature overrides are
  applied before constructing this profile.
- `THOR_M3_BASE_FEATURES` is `1` followed by the comma-separated, unsigned
  enabled features of an explicitly selected microarchitecture. Its provider
  must attest the selected reference and environment; omission uses the
  recorded default profile.
- `driver.graph_declaration_coverage` (same define, the five required
  variables) is the older collection census; without the define it checks a
  synthetic graph.
- Group benchmark: add `-define:THOR_M3_GROUP_BENCH=true` and set
  `THOR_M3_BENCH_OUTPUT` to a project-local path.
- Arguments probe: the `src/thor` test executable built with the same define;
  `retained_options_development` reads newline-separated flags from
  `THOR_M3_CLI_FLAGS` and runs only the command's argument handling.

### `tools/retained_coverage.py`

```
python tools/retained_coverage.py --probe <graph-probe> [--arguments-probe <arguments-probe>]
    [--reference <odin>] --library-root <root> --target-os windows --target-arch amd64
    [--case-list <file>] --output build/<dir> [--jobs 1-4] [--intrinsics-profile 00|01|10|11]
```

- Runs every manifest case (or the case list) through the probe with the
  configured per-case compile timeout. `--output` must be inside `build/`.
  `--intrinsics-profile` sets and records the attestation; without it any
  inherited value is removed.
- Writes `report.json` (manifest, probe and reference digests, target, cases),
  `cases.jsonl` and per-case `records/`.
- Statuses: `covered_match` and `covered_mismatch` (a completed check or early
  source, graph or argument rejection, compared exactly on exit status and
  both streams after documented path normalization), and `uncovered` (first
  stop: construct, obligation, stage and source).
- `Probe_Failure`, `Graph_Failure` and `Reference_Failure` are tool failures,
  counted separately; the tool exits nonzero when any occur.
- Covered mismatches are listed with their case IDs and differences in the
  report and summary, and also make the tool exit nonzero.
- When a completed candidate differs from the reference and the reference
  also violates the case's independent expectations, the result records both
  `covered_mismatch` and a `Reference_Failure` tool-failure flag. A reference
  crash or timeout remains a tool failure, not a valid rejection.
- The summary prints status counts, uncovered constructs, and the first-stop
  table `uncovered_by_owner` (top 15 owner/construct pairs, tool failures
  excluded). Diagnostic obligations appear by kind with their source span and
  Thor recording origin. Unsupported checking options appear as
  `Checking_Options`.
- The record `owner` field is only an instrumentation default: `builtins` for
  a resolved builtin, `decl` for a collection-stage stop, otherwise `compose`.
  It does not say which component must fix the stop.

For a single graph, run the body census instead of the corpus:

```
python tools\retained_coverage.py --probe build\body-census-probe.exe --library-root <root> --target-os windows --target-arch amd64 --intrinsics-profile 11 --output build\body-census --body-census <input>
```

Build the graph probe with `odin test src\driver -keep-executable
-out:build\body-census-probe.exe -o:speed -define:THOR_M3_COVERAGE=true
-define:ODIN_TEST_NAMES=driver.graph_retained_development`, supplying the
required probe environment for its initial run. The tool groups stops by the
first Thor reporting procedure and line, then by construct kind, with counts
and up to five source examples per group. It separately counts bodies with
diagnostics; `--census-timeout` sets the positive timeout in seconds (default
300). It fails rather than reporting an empty body worklist if an earlier
stage stops. The census is an observation of each body's first stop, not
proof that the remaining body checks or the program succeed.
