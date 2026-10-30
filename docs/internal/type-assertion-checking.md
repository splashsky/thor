# Type assertion checking

Reference: `odin` dev-2026-10-nightly:84bc3fc, measured on Windows/amd64.
Probes live outside the repo under `/tmp/thorbox2` (`a_*` files:
typed, inferred, constant, nil, pointer, distinct, multi-value,
and forward-reference shapes).

`v.(T)` answers the asserted type with a boolean second result
for multi-value positions (`x, ok := v.(T)` fans out; single
positions, including all call arguments, take the asserted
value). `v.?` answers the single variant directly. All findings
locate at the base operand span and report `SEM036`, except
type-argument problems, which locate at the argument.

## Typed assertions

- Union bases answer the asserted type when some variant equals
  it (aliases compare transparently); anything else reports
  `Cannot type assert 'u' to 'f32' as it is not a variant of
  that union`, naming the base spelling and the written
  destination. `any` bases answer every asserted type.
- One pointer level dereferences automatically (`pu.(int)`
  holds); deeper pointers report the domain shape naming the
  full type (`got ^^U`). Distinct unions and variants compare
  through their bindings (`d.(int)` holds, `u.(I)` holds for
  `I :: int`).
- Non-union, non-`any` bases report `Type assertions can only
  operate on unions and 'any', got <T>` with the nominal
  rendering (`got int`, `got D`, `got matrix[2, 2]f32`).
- Constant bases report `A type assertion cannot be applied to
  a constant expression: '(5)'` quoting the written base;
  `nil` bases report the untyped-expression shape quoting
  `'nil'`; type names as bases report `'S' is not an
  expression but a type`.
- Undeclared destinations report the invalid-type variant shape
  at the base first, then `Undeclared name: nosuch` at the
  argument. Forward references defer through the ordinary
  protocol. Literal destinations report the base shape plus
  `'5' is not a type` at the argument, while identifiers naming
  values report the base shape plus `'x' used as a type when
  not a type`.

## Inferred assertions

- `v.?` on a single-variant union answers the variant;
  multi-variant unions report `Type assertions with .? can only
  operate on unions with 1 variant, got 2`, and non-unions
  report `Type assertions with .? can only operate on unions,
  got <T>` (including `any`).

## Neighbor gaps (not this box)

- Assertion arguments span the whole assertion in Thor while the
  reference drops the closing paren (1-byte delta at the end
  column); all other assertion spans agree byte-exact. Recorded
  here, not hidden: corpus pins the byte-exact cases and omits
  the argument-span case.
