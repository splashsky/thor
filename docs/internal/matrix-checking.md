# Matrix checking

Reference: `odin` dev-2026-10-nightly:84bc3fc, measured on Windows/amd64.
Probes live outside the repo under `/tmp/thorbox` and `/tmp/thorbox2`
(`m_*` files: formation, literals, indexing, operators,
conversions, and deferral shapes).

`matrix[R, C]T` types resolve through the driver's shared type walk,
which evaluates both dimensions with diagnostics, checks the element
domain, and caches the minted type by span so resolution stays pure;
pending dependencies replay through the ordinary undeclared protocol.
Matrix formation reports `SEM035`; indexing reports `SEM012`,
operators report `SEM009`/`SEM010`, and compound assignments report
`SEM016`.

## Formation

- Dimensions must be constant integers: non-constant dimensions
  report `Array count must be a constant integer, got <spelling>`
  (the spelling quoted verbatim: `n`, `f()`, `nil`, `C`), while
  non-integer constants (`2.5`, `"a"`, `true`) report the head alone.
  Whole-valued rationals and constant folds (`6/2`, `1+2`, `2.0`)
  count as integers.
- Negative dimensions report the array shape
  (`Invalid negative array count, -1`); dimensions past the measured
  limit (`268435455`, i.e. max(i32) over eight) report
  (`Array count too large, <digits>`); zero dimensions report the
  row/column shapes (`Invalid matrix row count, expected 1+ rows,
  got 0`, column likewise). Spans are the dimension expressions.
- Element types are limited to integers, floats, and complex
  (`Matrix elements types are limited to integers, floats, and
  complex, got <T>` at the column-dimension span, `T` rendered
  structurally through aliases). Distinct bindings unwrap to their
  base. `bool`, `string`, pointers, `any`, `typeid`, `cstring`, and
  nominal enums reject; `u8`, `rune`-shaped integers, and complex
  element kinds in the reference domain pass construction.
- Shapes past 64 cells report the cap
  (`Matrix types are limited to a maximum of 64 elements, got <R>
  by <C> (<cells> elements)` with folded dimensions) at the whole
  type span, independent of element errors.
- Forward-referenced dimensions defer through the ordinary
  undeclared protocol and check once their dependencies resolve;
  generic `$` shapes and polymorphic elements stay unchecked for
  instantiation, matching the polymorphism-box precedent.
- Checking is transparent to distinct wrappers: operators,
  indexing, assignment, and comparison all see through them, and
  same-shape distinct matrices mix freely with nominal mismatch
  spellings (`'M'` vs `'N'`).

## Indexing

- Single indices check against the row count like array bounds
  and answer a row array (`[cols]elem`); double `m[r, c]`
  indices check each bound against its own dimension and answer
  the element. Negativity and out-of-bounds findings locate at
  the bound expression with the array wordings (`Index '9' is
  out of bounds range 0..<2, got 9`). Cells stay addressable,
  so `m[0, 0] = 9` and `&m[0, 1]` hold.
- Slicing a matrix reports `Cannot slice 'm' of type
  'matrix[2, 2]f32'` at the base expression.

## Operators

- `+`, `-`, `*` take same-shape matrices (resulting in the left
  shape) and untyped numeric scalars that convert toward the
  element type; `*` additionally takes inner-dimension matches
  (`[2, 3]` by `[3, 2]` answers `[2, 2]`). `&`, `|`, `&~` take
  integer matrices alike. Division and remainder never apply
  (`Operator '/' is not allowed with matrix types`). Typed
  outsiders mismatch in the matrix style naming the left
  spelling (`Mismatched types in binary matrix expression 'a'
  for operator '+' : ...`). Unary `+`/`-` take every matrix
  while `~` takes integer matrices only.
- `==`/`!=` take same-shape matrices and convertible untyped
  scalars, answering the boolean type; mismatched shapes report
  the compare mismatch with structural names. Ordered operators
  never apply (`Cannot compare expression. Operator '<' not
  defined between the types ...`).
- Compound assignments (`+=`, `-=`, `*=`, `&=`, ...) take the
  same shapes with compound operator spellings under `SEM016`;
  `/=`/`%=` never apply.

## Conversions and assignment

- Cross-element and cross-shape matrix assignments report the
  assign mismatch naming the written value and rendered goal;
  structurally equal matrices (through distinct bindings)
  convert and assign freely. `transmute` between equal-sized
  matrix and array types holds.
- Failed matrix literals poison and skip the follow-on
  conversion, so a bad element reports only its domain error
  where the reference adds the whole-literal assign mismatch
  too (established poisoned-skip cascade, matching array
  behavior on the Thor side).
- Conversion diagnostics quote the written value and goal
  spellings verbatim while the reference re-renders them with
  spaces (`matrix[2,2]f32` vs `matrix[2, 2]f32`); checking
  agrees, only the quoted spellings differ.

## Other expression shapes (open)

None in this box: matrix literals (flat positional values with
per-entry bounds, whole-literal counts, and constant-integer
designators), indexing, operators, conversions, and assignment
all check, as do type assertions and the contextual composite
literals below. Anything still silent belongs to its owning box
(directives, declarations, polymorphism).

## Neighbor gaps (not this box)

- `rune` has no Thor builtin type yet (`Undeclared name: rune`),
  so rune matrices diverge with it; rune naming belongs to the
  builtins-inventory box. `complex` element kinds likewise wait
  for the complex box (`Complex types do not exist in the type
  table yet`).
- Oversized locals report no stack-overflow warning in Thor yet
  (`Declaration of 'm' may cause a stack overflow ...`), for
  matrices and arrays alike; declaration-site size checks belong
  to the declaration box.
- `len(m)` keeps the directives-box path: matrices render
  structurally now but length queries stay with that box.
- Assertion arguments span the whole assertion in Thor while the
  reference drops the closing paren (1-byte delta at the end
  column); all other assertion spans agree byte-exact.
- Unary `!`/`~` and logical `&&`/`||` misuse spans cover the
  operator in Thor but point at its start in the reference, for
  every operand type (pre-existing span convention, not matrix
  behavior); messages agree.
