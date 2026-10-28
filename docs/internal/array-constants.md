# Array constants

Fixed-array literals with explicit constant elements now retain artifact-owned
element IDs and participate in constant declarations and indexing. Positional,
sparse keyed, nested, scalar-converted, and variable-index cases have focused
reference comparisons. Array constants now make the existing `#unroll` array
case pass.

Distinct fixed-array literals now check entries and preserve constant values
through nominal wrappers and aliases. Constant array elements reject assignment;
plain conversion and compound zero-divisor findings remain separate.

Empty nonzero-length literals, aggregate equality and arithmetic, constant structs, slicing, further error cascades,
and compile-time assertion checking
remain open. In particular, assertions inside unrolled bodies are not yet
checked against the reference; a successful simple unroll comparison does not
prove those body diagnostics. Diagnostics for float-to-integer casts and
integer overflow after a constant index still differ in formatting and span. The full frontend corpus still has broader grammar, semantic, and
command-path differences.

Untyped scalar constant assignment wording and division-expression error spans
still differ in some cases.
Distinct array literals and indexing work through a 70-level type chain.
Compile-time assertion evaluation for this case remains open.

Array literals with more than 64 positional or keyed entries are checked;
constant declarations no longer exhaust a fixed scratch buffer on modest
number of elements. Tests cover wide literals and invalid trailing elements.

Invalid array element conversions now preserve the whole-literal constant
diagnostic for file and local declarations; insufficient positional elements
and invalid designator keys retain their separate diagnostic behavior.

Reported array-structure failures now avoid redundant local constant
declaration errors and propagate through nested positional and keyed arrays.

Nil elements now check against scalar and nilable array and slice element
types; nil pointer, slice, map, enum, bit-set and procedure elements can be
retained in array constants. Ordinary and `#no_nil` union policies now reach nil element checking.
Other union tags, bare nested literals and several other composite nil
contexts need further checking.

Bare nested array and slice elements now check against their element goals,
including keyed entries and distinct array types. Other bare-literal contexts
remain separate work.

Bare array and slice literals also check in typed file and local declarations,
identifier assignments, and return positions. Other assignment targets and
call-argument contexts remain separate work.

Bare array and slice call arguments now use known direct procedure parameter
types, including reordered named arguments. Overload selection for bare literals remains open.

Bare literals at unknown named direct-call parameters now report missing type,
while other argument expressions still check, call binding findings are suppressed,
and the declared call result remains available to enclosing expressions.

Parenthesized bare array and slice literals retain their contextual goal in
declarations, assignments, returns, nested elements, and direct calls.

Procedure-group probes show that each bare literal is trialed against candidate
parameter goals. A clean fit can select an overload; tied failures can report
ambiguity, and a sole arity-compatible candidate reports its own literal errors.
Ambiguity and no-match diagnostics retain the written literal as untyped.
Other argument expressions still report independent errors. Parentheses preserve
the literal during this selection. Trial diagnostics and artifact mutations must
remain isolated until selection; generic candidates also need their own trials.

Semantic artifact forks now isolate generic procedure-group inference trials,
including copied constants, metadata, and pooled text. Contextual literal
candidate evaluation and overload ranking still require integration.

Overload probes with a literal and an ordinary argument show that an ordinary
argument can determine the winner even when that winner has an invalid literal.
The selected literal is then checked and reports its own conversion or arity
finding. Independent invalid arguments still report alongside ambiguity.

Additional overload probes show that a literal fit can outrank a difference
between two otherwise successful ordinary numeric conversions. This differs
from cases where one ordinary argument fails conversion, so a single flat
score for literal and ordinary arguments is insufficient.

The semantic group matcher now accepts per-candidate literal outcomes and
ranks them separately from ordinary conversion failures and scores. Driver
trial isolation and selected-candidate rechecking remain to be connected.

The semantic stage now maps expanded positional and named arguments to each
concrete procedure candidate’s parameter goals without evaluating them.
The driver still needs to use these goals during isolated literal trials.

An untyped false argument rejected by an integer parameter now retains the
reference zero-value suggestion, including in selected overload diagnostics.

Generic group inference now runs with an independent driver state as well as
an artifact fork. Literal candidate checking still needs to use this state and
replay the selected candidate, including generic literal inference.

Map literal checking now observes the file-level dynamic-literals feature.
Nonempty maps report the disabled policy while still checking entries; empty
maps remain accepted. Other dynamic literal kinds and their effects remain open.

Distinct struct literals now resolve and check their underlying fields while
retaining the nominal result type. Contextual overload integration remains open.
