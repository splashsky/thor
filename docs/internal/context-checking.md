# Implicit `context` and capture rules

Reference: `dev-2026-10-nightly:84bc3fc`, measured on Windows/amd64.
Thor CLI is file-mode only.

## Measured rule

Every procedure with the default or `odin` calling convention
carries an implicit `context` value of hidden nominal type
`Context` (eight runtime fields: `allocator`,
`temp_allocator`, `assertion_failure_proc`, `logger`,
`random_generator`, `user_ptr`, `user_index`, `_internal`).
Every other convention (`contextless`, `c`, `cdecl`, `stdcall`,
`fastcall`, `sysv`, `win64`, `system`, `naked`, `none`) carries
none. Nested procedure literals see their own convention: a
non-contextless literal inside a `contextless` outer procedure
still has `context`, and vice versa. `Context` is not a visible
name (uses as a type name report undeclared); the value cannot be
declared, shadowed, or addressed.

- Value, assignment-target, and callee positions answer the
  `Context` operand in procedures carrying one. Selectors,
  calls, conversions, comparisons, arithmetic, indexing,
  dereferencing, `size_of`, returns, and field assignment all
  flow through the shared entries and keep their ordinary
  findings (non-procedure callee, field conversion toward the
  opaque field type, taken address at the operator point).
- File scope reports `'context' is only allowed within
  procedures` at the name in every position, including plain
  type annotations and struct fields.
- Procedures without one report `'context' has not been
  defined within this scope` at the name in every position.
- Type positions in procedures carrying one report
  `'context' is not a type` at the name (plain annotations,
  parameter/result types, pointer/slice/map constructors,
  nested procedure types).
- Signature defaults evaluate with the declared procedure's
  own `context` (a `contextless` default reports the
  not-defined shape at the use).
- Nested literals never capture outer variables: uses of outer
  locals report undeclared while the inner `context` resolves.

## Shapes (all reference-measured)

- `x := context` concludes with the `Context` value;
  `context = context` assigns cleanly; `context = 1` converts
  the untyped value toward `Context`.
- `x: context` (also `proc(x: context)`, `-> context`,
  `^context`, `map[string]context`) reports not-a-type;
  `&context` takes the pointer-address shape at the operator
  point; `context()` the non-procedure shape.
- A conversion-failed runtime default (e.g.
  `proc(c: int = context)`) additionally reports the parameter
  missing at an argument-less call; failed untyped-constant
  defaults do not.

## Implementation

`Check_State` carries the procedure depth, the innermost
availability (stripped convention `""`/`odin`), and the minted
hidden `Context` struct (cached per compilation in a hidden
scope with hidden nominal field types, `user_index` as `int`).
Body and signature-default walks push and restore both around
nested walks like the optional-exit depths. `check_ident`,
assignment targets, and the generic callee entry intercept the
`context` spelling before lookup; type reporters
(`check_proc_report_undeclared`, `body_resolve_type`,
`body_local_type`, file declarations) dispatch the three
shapes. `SEM025` throughout (the use family), replacing the
undeclared shape. No semantic changes: selectors and calls use
existing machinery.

## Deltas (owning boxes)

- Selection and index domains render the nominal `Context`
  goal through the shared `'the operand type'` fallback that
  every nominal composite keeps today
  (`'context' of type 'the operand type' has no field 'foo'`);
  nominal-domain rendering stays with the selection/index box.
- `rawptr` is not a Thor builtin type, so `context` flowing
  into a `rawptr` goal reports the invalid-type tail after the
  pre-existing `rawptr` finding; `rawptr` vocabulary stays
  with the type-identity box.
- Untyped defaults (`proc(c := context)`, same failure as
  `proc(c := 1)`), non-constant selector defaults
  (`proc(c: int = context.user_index)`, same failure as
  `g.x`), and the failed-runtime-default missing-at-call
  cascade stay with the signatures/calls boxes.
- Struct/union/bit-field member `context` stays silent with
  every other bad member type (aggregate member checking
  owns member-type diagnostics).
- Declaration-name wordings for `context`
  (`context := 1`, file `context :: 1`, `proc(context: int)`)
  stay with the syntax box (identical shapes fail
  identically for every other bad name today).
