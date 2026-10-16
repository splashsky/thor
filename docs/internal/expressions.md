# Operator expressions and grammar obligations

Reachability and dead-code elimination are default, first-class compiler
capabilities. Expression syntax retains all operands, conditional branches, and
fallback operands. It does not evaluate or fold them, infer effects, remove syntax,
or skip reference-required diagnostics. Typed roots, dependency edges, effects,
traps, and retention reasons remain explicit requirements before machine emission.

## Implemented boundary

The parser expands a selected normalized token range into identifier/literal,
operator, unary, binary, grouping, implicit-selector, conditional, fallback, and
contextual range nodes. Its iterative precedence parser uses caller-created opaque
scratch with four explicit allocations and no parsing-time allocation or recursion.
The workspace checks size arithmetic, handles silent/reporting allocation failures,
and releases all partial state. Measurement computes exact counts before public
buffers are touched. Preorder publication crosses the existing immutable tree seam;
source spans and normalized/raw token indices retain their original coordinates.

Binary operators associate left and conditional alternatives associate right.
Membership shares additive/bitwise precedence; shifts share multiplicative
precedence. Parenthesized synthetic separators and the newline after unary `!`
follow installed reference observations. Explicit semicolons retain their meaning.
Ranges require explicit enclosing-grammar permission. Operator nodes retain the
written token; conditional written order is not an evaluation order.

Postfix calls, selectors, subscripts, dereferences, inferred assertions, and control
forms now have explicit syntax; see `postfix.md`. Basic type constructors, casts,
and typed assertions are covered in `types.md`; basic aggregate types and composite
literals are covered in `aggregates.md`. Procedure signatures with separately
counted body regions are covered in `procedures.md`; polymorphic signatures and
constraints are covered in `polymorphic-procedures.md`. Type directives
and complex mixed field forms still require
expansion. Encountering those
productions retains the entire selected range with `region_count = 1`, no expression
ID, and no provisional operator diagnostic. Upstream errors remain set. This
handoff cannot authorize compilation; grammar consumers must reduce obligations
to zero before semantic use. A clean operator result also does not prove that
literal spellings or semantic constraints are valid. There is no complete compiler
CLI or candidate compatibility measurement.

The driver composition tests pass authentic raw tokens, selected through syntax
leaf origins, to the separate literal component. Independent caller buffers keep
exact coefficients/exponents and embedded-NUL text alive after source, tree, and
scratch destruction. A grammatically valid `0b2` still produces its value error.
No parser-to-literal dependency or hidden value ownership is introduced. Storing
owned semantic values for a whole compilation remains subsequent work.

Tests cover precedence/associativity, retained source order, missing operands and
separators, recovered storage validity, error propagation, output atomicity,
workspace failure at every allocation, declaration-region origins, 2,000 nested
groups/unary operators, and 512 deterministic mixed-token samples. Corpus additions
exercise observable operator grouping, conditional association, newline rules,
membership, rejected grammar, and conditional/fallback effect preservation.
The operator milestone passed 18 component packages, 74 compiler tests, 23 tooling
tests, and 77 reference cases. Evidence remains under ignored `artifacts/` paths.

Installed reference probes define the fixture expectations. The
[official operator documentation](https://odin-lang.org/docs/overview/#operator-precedence)
and [official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
provide primary grammar context. All tests and implementation are original; no
upstream code or fixtures are vendored. Component messages remain human-first
structured findings, with no CLI presentation compatibility claim or exception.

## Next sequence

Postfix/call/index and named/spread-argument grammar are established in `postfix.md`.
Basic type/cast/typed-assertion grammar is established in `types.md`.
Basic aggregate/composite grammar is established in `aggregates.md`, and procedure
signatures/body obligations in `procedures.md`. Basic statement bodies and expression
lists are covered in `bodies.md`, and conditional headers in `conditionals.md`.
Loop headers are covered in `loops.md`.
Switch headers and case grammar are covered in `switches.md`.
Label attachment and branch provenance are covered in `labels.md`.
Polymorphic signatures and constraints are covered in `polymorphic-procedures.md`.
Record headers and unnamed fields are covered in `record-headers.md`.
Matrix/bit-set/bit-field syntax is covered in `specialized-types.md`.
Aggregate header tags are covered in `aggregate-tags.md`.
Procedure suffix tags are covered in `procedure-tags.md`.
Procedure parameter prefixes are covered in `parameter-prefixes.md`.
Shared signature names and prefix placement are covered in `shared-names.md`.
Local declaration attributes are covered in `local-attributes.md`.
Add type directives, complex mixed fields, and file attributes/directives. Keep grammar
obligations and recovery separate from complete parse success. Establish owned
semantic values and name/type checking before typed IR, default first-class
reachability analysis, and emission under an explicit target/ABI.
