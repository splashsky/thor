# Array constants

Fixed-array literals with explicit constant elements now retain artifact-owned
element IDs and participate in constant declarations and indexing. Positional,
sparse keyed, nested, scalar-converted, and variable-index cases have focused
reference comparisons. Array constants now make the existing `#unroll` array
case pass.

Empty nonzero-length literals, distinct-array literal construction, aggregate
equality and arithmetic, constant structs, slicing, further error cascades,
and compile-time assertion checking
remain open. In particular, assertions inside unrolled bodies are not yet
checked against the reference; a successful simple unroll comparison does not
prove those body diagnostics. Diagnostics for float-to-integer casts and
integer overflow after a constant index still differ in formatting and span. The full frontend corpus still has broader grammar, semantic, and
command-path differences.
