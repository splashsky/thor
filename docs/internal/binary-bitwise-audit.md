# Binary bitwise operand audit

The scalar binary bitwise slice covers `&`, `|`, `~`, and `&~` over
currently resolved integer, float, boolean, string, enumeration,
bit-set, struct, pointer, and nil operands, including untyped values.
Typed operands compare identity before operator applicability; distinct
scalar bindings retain identity while using the underlying domain.
Untyped conversions precede domain checks, including truncation,
overflow, whole-value conversion, exact constant folding, enum member
suggestions, and bit-set diagnostics. Matrix and fixed-array behavior
continues through its separate element-wise path.

The original regressions added for this slice include 16 typed, 34
untyped, and 17 nominal cases, alongside earlier float cases. The
configured reference and distinct candidate were compared using exact
streams and locations. A bounded 13-by-13 operand matrix for each of
the four operators records its input, both raw process streams, exit
statuses, compiler version and binary digests under the ignored
`build/bitwise-audit/evidence/` directory. Its reproducer is
`build/bitwise-audit/audit.py`; candidate and reference metadata are
recorded in `report.json`. The earlier candidate comparison artifacts
are retained under `artifacts/corpus/`.

The matrix is evidence for the selected compiler, host, target, and
flags, not proof of full language compatibility. `rawptr` and `b32`
were separately probed and remain blocked on their existing builtin
type-resolution work; cross-target, runtime, library integration,
additional widths and other operand forms require their own evidence.
