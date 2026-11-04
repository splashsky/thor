# Retained-tree checker design

## Exact values

The package-private `Exact_Value` stores scalar components separately, including
invalid components inside complex and quaternion values. `exact_number` consumes
a decoded `literal.Number`, a flag indicating a written decimal point, a caller
output buffer, and a scratch allocator. Decimal limits apply to the net
exponent after subtracting the number of fractional digits. A valid literal
can require an output buffer much larger than its spelling; retry `Too_Small`
with a larger buffer rather than treating it as a source error.
`exact_imaginary` constructs an axis
from an already-decoded scalar, including an invalid scalar. `exact_compare`
compares values without retaining them. `exact_bool`, `exact_string`, and
`exact_rune` construct values from decoded inputs. Strings borrow decoded text;
numeric text borrows the output buffer;
it must remain live and must not overlap inputs to operations. Scratch allocations
are released before return. These procedures do not emit diagnostics.
`exact_convert` with `Exact_Type{kind = .String16}` converts a `.String` to
UTF-16 or retains an existing `.String16`. The result borrows `out`, using two
little-endian bytes per code unit; invalid UTF-8 produces the reference's null,
empty UTF-16 value. Empty conversions and empty concatenations retain the null
identity, while an empty slice of a nonempty value does not. This distinction
affects ordered comparisons but not equality. `exact_string16_len` counts code
units, `exact_string16_index` returns one `u16`, and
`exact_string16_index_value` writes that unit as an exact integer into caller
output, including surrogate units. `exact_string16_slice` returns a borrowed
code-unit range, including unpaired surrogates. Indices must
be in range; invalid kinds or ranges return `Invalid_Value`. `exact_compare`
orders UTF-16 values as the selected reference's little-endian byte comparison;
`exact_binary(.Add, ...)` concatenates them into caller output. Conversion and
concatenation return `Too_Small` when output cannot hold the resulting bytes.
`exact_unary` and `exact_binary` fold scalar and boolean operations; their
integer options carry the operand width in bytes, signedness, and the selected
division-by-zero policy. A zero width denotes an untyped integer. Results may
borrow an operand, static text, or the output buffer, so the caller retains
both operands and output until the result is consumed. Negative shifts,
shifts above 1024, zero divisors under the trap policy, invalid operations,
and insufficient output capacity are reported separately through `Error`.
Numeric `+`, `-`, `*`, and `/` also fold complex and Hamilton quaternion
values. Complex division handles the reference's zero components without
applying the scalar integer-division policy.
`exact_convert` takes an explicit kind, size in bytes, signedness, and byte
order. It checks integer ranges up to 128 bits, preserves the reference's
separate scalar and aggregate float-rounding paths, and reports truncation,
overflow, invalid values, and invalid descriptions. Byte order does not change
the mathematical value. The caller retains the original value and output while
using the converted result.
`exact_format` writes diagnostic spellings into caller output, including quoted
strings and complex components. The caller supplies the string display limit;
the reference minimum is 36 bytes. Opaque compound and procedure spellings are
rendered by the syntax-owning caller.

## Design

The checker will reuse and extend the semantic artifact and its `Type_ID`,
`Symbol_ID`, and `Scope_ID` handles. The existing per-package artifact's
append-only, earlier-reference restrictions cannot represent a graph with
mutually recursive named types, imports, and declarations resolved on demand.
The graph checker needs a graph-scoped owner and explicit unresolved/resolving/
resolved states; earlier-reference validation must not be mistaken for cycle
detection. Existing published-artifact consumers keep their current guarantees
until the handoff is changed with them.

## Types and operands

Types have identities independent of allocation addresses. Struct `#align`
identity can depend on target layout, so the first explicitly aligned retained
struct binds its artifact to the injected layout; incompatible subsequent
layout inputs fail closed.
In the pinned reference, `#relative(T)`
pointer and slice types are removed: the parser diagnoses the syntax instead
of producing an accepted relative type.
Basic kinds retain their actual identities, including untyped kinds and endian
variants. Named definitions have entity identity; aliases are transparent.
Unnamed composite identity follows the reference's component, field, tag, and
policy rules, including the structural comparison of unnamed aggregates. Named
types must be reservable before their bases are resolved so legal pointer
recursion works, while invalid declaration and inline-type cycles are diagnosed.
Declaration RHS shape classification is separate from general type resolution:
explicit `distinct` and direct struct, union, enum, procedure and bit-field
definitions are nominal; other forms are alias candidates.
Retained structs model `#packed` and `#raw_union` independently, including
their combined layout and field offsets. `#align` overrides aggregate alignment
without changing field placement, and compares equal to a default-aligned
struct when their effective alignment matches on the selected target.
`#all_or_none` participates in identity; `#simple` is validated but does not.
Struct and short-array `using` fields preserve the promotion path and identity flag;
`retained_lookup_field` returns the selected symbol, path, byte offset and
pointer-crossing flag to selector and builtin checking. Decoded field tags are
artifact-owned, participate in structural identity, and are copied into SOA
generated fields. Other field and layout tags remain separate work.
Pointer-to-struct subtype selection can retain a target-specific byte adjustment,
field-symbol path and final pointer-load policy in the artifact. It covers
by-value `using` chains and an identical destination pointer as their final
field. It follows the reference's first depth-first match, fails closed for
intermediate pointer carriers and cycles, and revalidates the path when read.
On the pinned reference and target, the
`m3_type_using_subtype_pointer_field` runtime case also demonstrates that an
intermediate pointer carrier produces the outer pointer rather than the
nested field's address. Do not infer the lowering of that case from the
direct terminal-pointer rule.
Expression acceptance still needs
to retain the selected conversion with the checked call or assignment;
procedure-parameter compatibility has a separate zero-offset rule.
`retained_procedure_assignment_on_target` covers that rule for proven
by-value paths without broadening the layout-free assignment predicate.
Procedure identity includes its signature and relevant convention and flags.
The `-> !` result marks a diverging signature rather than an ordinary no-result
procedure; it participates in identity and assignment. A type predicate exposes
that property, but only the caller proving an invocation may infer control flow.
Both optional-result tags share a procedure identity flag; the allocator-error
form validates its second result against the injected runtime declaration.
Calls with that flag remain uncovered until optional operands can be promoted.
Final variadic parameters retain their element as a slice plus explicit
variadic and C-vararg flags; call checking consumes `procedure_variadic`.
Foreign syntax provenance supplies the C default, while the foreign-block
attribute overrides only the explicitly identified declared procedure.
The full vocabulary also includes dynamic and enumerated arrays, tuples,
bit fields, SIMD, SOA, matrices, and polymorphic types. Layout and alignment
queries consume the driver-supplied `target.Description` and its basic layout
table. Composite layout belongs to semantic checking; queries cannot infer
target policy from the host or silently guess it.
Composite map keys use the retained comparability rule and must have a proven
nonzero extent on that supplied target; missing evidence remains uncovered.

Retained enum construction owns member names and canonical exact integers in
the artifact. Named wrappers provide nominal member types; anonymous enum
identity compares its integer base, ordered members and values, and the raw
indices of its extrema, including blank entries in index counting. Completed
enum members can be copied into checker-owned exact values for expression
checking. Enum-element bit sets preserve the element and optional backing
type, with widths computed from the member bounds and supplied target. Integer
and rune range bit sets retain their element type, inclusive bounds and backing.
Enumerated arrays retain their enum index type, inclusive named-value extent
and sparse flag; ordinary forms require a contiguous enumeration. The
type-expression resolver builds anonymous enums and their bit sets. A named
declaration can pass its reserved wrapper and exact enum node; the resolver
binds and retargets members only after all fields succeed, so a failed attempt
leaves the wrapper reusable. Declaration-side support and its restrictions
are described in the declaration checkpoint below.
Anonymous unions compare their ordered variant types and nil policy; distinct
procedure variants with the same underlying signature are duplicates. Named
wrappers remain nominal. Layout uses the target's variant alignment and tag
policy, including the tagless single-pointer representation. Explicit `#align`
overrides the aggregate alignment and participates in effective identity.
`#no_nil` requires two or more variants; `#shared_nil` requires nilable variants.
Bit fields retain their integer or integer-array backing, ordered field types,
names, widths and bit offsets; structural identity and extent follow those
values. Construction binds the artifact to the supplied target layout and
checks capacity, field widths and endian varieties. Retained syntax resolution
checks general type expressions and widths in order with earlier fields shadowing
outer names. Anonymous enums are valid bit-field member types when their backing
and widths satisfy the ordinary scalar rules. Direct and `using`-promoted
selections return the containing bit-field's byte offset separately from the
member's bit offset and width.
Matrices retain their element, dimensions and row/column-major identity.
Dimension expressions are checked in order and the fixed matrix is constructed
only when both are positive and their product is at most 64. Supported element
types are typed integers, floats and complex numbers. Layout is unpadded and
uses the explicitly supplied target's SIMD alignment cap.
SIMD vectors retain their typed element and power-of-two count separately
from ordinary arrays; element and count determine identity. Their size is
the product of those values, and alignment is the next power of two of that
size capped by the explicitly supplied target's SIMD alignment.
Fixed, slice and dynamic SOA records retain their original struct or short-array
element, form and count; their synthesized field storage determines extent.
SOA identity remains separate from an ordinary struct of the same fields.
SOA pointers retain their pointee identity and use the explicit target layout.
The retained Type_Info representation query selects the runtime variant
declaration identity and target-explicit size and alignment for proven types.
It does not establish runtime declaration initialization or produce RTTI data.
Fixed-capacity dynamic arrays retain their element and capacity and model
their inline storage and length using target data.
Unpacked result-value tuples are artifact-owned ordered type lists with optional
element names, queried by count and index; structural identity compares
ordered element types, and target-explicit layout provides their extent.
Procedure results return a tuple when there are multiple values, a plain type
for one, and zero for none. Constant-parameter and packed tuples need separate
representation.
Retained ordinary procedure signatures compare their selected convention and
ordered parameter and result types, independent of names and without a fixed
signature length. Resolution enters the signature scope incrementally so
earlier parameter names shadow enclosing type names in later annotations.
The separate unique-tuple comparison for generic procedure reuse also compares
parameter and result names recursively through represented composite types.
It requires proven complete variable-only tuple contents; converted constant
arguments remain a separate specialization-key obligation.
Diagnostic type rendering retains all parameter and result types in order,
including signatures longer than the previous fixed member buffer. Union
diagnostic spellings likewise retain every variant in declaration order.
Procedure-group candidate signatures have no fixed parameter or result limit.
Reference diagnostics spell all 16 fields of an anonymous struct, abbreviate
17 as `struct {17 fields...}`, and retain struct flags in the abbreviation.
Bare and parenthesized operands use the same type spelling.
Contiguous value-type constructor chains render iteratively, so deeply nested
arrays, pointers, slices, enumerated-array elements and map values no longer
exhaust the diagnostic depth guard. Branching key and index paths remain guarded.
Typed assignment proves a recursive procedure signature from either its
named wrapper or its underlying procedure handle when the cycle passes through
a reserved named type. Anonymous cycles remain uncovered. Declaration
resolution must still establish the binding and cycle legality before using
that proof.

An operand distinguishes invalid, type, builtin, constant, value, variable,
procedure group, and other reference addressing modes as required by checking.
It carries a type handle, source provenance and, for constants, an exact-value
handle. Untyped values preserve their kind until conversion. The exact-value
engine owns arithmetic and conversion; the checker must not introduce another
constant arithmetic implementation.
Typed assignment decisions and conversion relations share one rule engine;
variant selection can remain uncovered even when assignability itself is proven.

## Scopes, entities, and collection

One universe scope is the parent of each package scope, which is the parent of
its file scopes. Procedure and block scopes nest under the originating file.
Files retain imports and file-private declarations; package visibility and
`using` exposure must follow the reference rather than treating imports as
ordinary package members. Entities carry kind, owning file and scope, source
location, visibility, declaration handle, type/value, and resolution state.
The universe supplies types, constants, and builtin procedure entities.
The checker preserves lookup across procedure boundaries and private access,
and reports duplicate names without using successful lookup as proof that no
collision occurred.

Collect ordinary declarations and deferred imports before resolving file-level
`when` sources. Conditions can depend on later declarations, and only the
selected branch contributes entities. Foreign blocks and imports retain their
file context and attributes. Declaration resolution re-enters the declaring
file's context, records dependencies, and distinguishes an in-progress
declaration cycle from legal recursive type references. Diagnostics follow the
reference's phase, position, and ordering rules.

The retained collector identifies direct, parenthesized, and call-policy-wrapped
package procedure literals per declaration name, including in selected `when` branches, and
registers their symbols for declaration replay. Registration does not establish
signature, body, attribute, context, or effect correctness; procedure resolution
remains uncovered until those obligations are checked.
The reserved-entry precheck handles collected constants and variables in the
explicit initial package, including file-private members and no-entry-point
builds. A separate signature seam checks resolved package/file-scope
procedures named `main`, using explicitly supplied runtime and bedrock policy.
It covers ordinary signatures with basic parameter/result types and fails
closed for unsupported rendering or local procedures. These seams are not
yet composed into a whole-graph retained check.

## Ownership and composition

The driver loads the graph, then supplies immutable source snapshots, complete
file syntax trees, ordered packages, and resolved import edges to semantic
checking. The current graph retains a parsed tree only for the first root file;
the development checker requests retention for every selected file without
changing the production diagnostic path. Syntax node IDs are paired with their
tree/file and borrowed only for the check; no pointer into driver or syntax
storage is retained in semantic output. Semantic storage, copied names,
resolution states, exact values, and diagnostics have explicit owners and
allocation failures remain tool failures. Cross-package references use
graph-scoped handles. A published result can outlive the borrowed inputs only
if it contains no borrowed storage.

Expression, statement, builtin-call, and generic checking will consume the same
scope, entity, type, and operand model, preserving their own checking and
diagnostic timing. The retained input borrows `Check_Options` from the driver;
its checks apply definitions, custom attributes, vet and style settings, entry
policy, and the selected integer-division mode where relevant. The development entry is non-default and must report an
uncovered construct as a tool failure, with a count and source location; it
must never authorize successful compilation. Production retains the existing
checker until the replacement and its consumers are verified together.

The collection coverage probe is an opt-in mode of a driver test; its
default mode checks a synthetic graph. Set
`THOR_M3_ROOT`, `THOR_M3_INPUT`, `THOR_M3_SUFFIX`, `THOR_M3_OS`, and
`THOR_M3_ARCH` in the environment and
run the selected `driver.graph_declaration_coverage` test with
`-define:THOR_M3_COVERAGE=true`. It retains the whole selected graph, reports
collection diagnostics, resolved import bindings, literal initializers evaluated with the exact
engine, and the first uncovered item per file, and fails loudly: it is not a
complete checker and cannot authorize compilation.

The probe also reports collection events by kind and a separate dispatch
inventory over every expression and statement node in the selected files,
including inactive branches. The inventory is not a semantic traversal or
proof that a construct must be checked. Builtin counts include only calls
actually dispatched with a resolved builtin ID; an unresolved callee is not
classified by spelling. Counts of zero therefore do not imply builtin coverage.

The separate opt-in `driver.graph_retained_development` test uses the same
environment and define. With `THOR_M3_OUTPUT`, it calls the whole-program entry
and writes the first uncovered event as a binary record; graph findings and
tool failures have separate statuses. A proven parse-phase rejection can instead
carry the rendered diagnostics for comparison. Without that variable, it also
runs the older census described below. Neither mode authorizes a successful
compilation. See Composition for the whole-program entry and corpus measurement.
The optional `THOR_M3_INTRINSICS_PROFILE` is a two-character binary attestation:
the first bit is the atomic-memory-order enum and the second is the fast-math
type profile. Set a bit only after verifying that the selected reference has
the exact profile in the semantic contract. Unknown profiles are omitted.
`tools\retained_coverage.py --intrinsics-profile` passes and records the same
attestation alongside the selected reference fingerprint; without the option
it ignores any inherited value.

Its per-package census reports uncovered events actually observed during pending
declaration collection by syntax kind, first source location and
declaration-collection ownership.
It also inventories every retained syntax node by package and kind, with a
possible owner and first location. These `syntax-only` counts include inactive
branches and structural nodes; their owner labels are classifications, not
proof that a particular handler was entered. Direct `when` collection and
declaration-resolution calls have separate per-package attempted and checked
counts. A checked `when` means branch collection returned without a finding;
it does not assert that the containing package has complete scope or that
later checking will succeed. Unreached stages have no attempts.
It also counts collected, registered procedure symbols from direct file-level
unconditional value declarations, excluding foreign declarations and
declarations inside attribute wrappers. The opt-in census independently
attempts signature preparation for each such symbol, but only for empty
parameter/result lists; it records prepared pairs separately from uncovered
signature attempts by kind and first location. A prepared pair associates a
real source declaration with an artifact-owned signature and a tree-local body
node; it does not resolve that declaration or check the body. Probe diagnostics
and uncovered reports are isolated, and failures publish no associations.
Separately, it counts syntactically present procedure bodies, file-attributed
imports and nested imports as potential blockers. Body and nested-import counts
include inactive `when` branches; these counts do not represent attempted
checks or active declarations. A file-attributed import is not classified as
a nested import, and its attributes remain unchecked. The public statement-owned
procedure-body entry checks a restricted zero-parameter, void subset using the
real declaration and reports other bodies uncovered; it does not publish
lowering evidence. During the pending scan the census calls it only when the
signature is scope-independent and the body contains only empty statements or
bare returns, so an incomplete name environment cannot contaminate later
probes, even if the body entry learns additional statements. All other bodies
are counted as deferred, not checked. Zero
events in a stage not reached are not evidence of coverage. The
`pending_collection_complete` flag distinguishes a whole-graph pending scan
from a partial failure; it is not a scope-completeness proof. The walk
orders the loaded import graph with the runtime first, then by remaining unique
dependencies and path, matching the reference's package-order rule for that
graph; each package report includes its one-based walk rank. This does not
establish that the graph or global checking order is complete. The pinned
reference sorts published diagnostics by source byte offset, line,
column and then path, merging same-position errors; it schedules collection and
body work separately and dependency-orders imports. Its 36-error default
terminates on the next ordinary error; collection can hold findings and releases
at most that many errors before checking the limit. Merely truncating a sink is
not equivalent.
Global declarations are checked in dependency-graph groups, with file
directives and queued procedure bodies in later stages; an unconditional
package-by-package source walk is not their checking order.
For the opt-in census only, collection events whose pending bindings are
already enumerated are retained as uncovered but do not prevent probing earlier
global stages. These include file-scope expression statements, supported
foreign blocks and explicitly named foreign libraries. Foreign library,
attribute and member checking obligations remain uncovered. Expressions introduce no declarations and
the reference checks them later. Other uncovered collection items still stop
the probe. Deferral itself does not check the directives or authorize compilation.
If the earlier stages complete, the census subsequently dispatches direct
file-scope directive calls through the expression checker, after global
declaration resolution. It reports attempted and successfully checked
directives separately and stops at the first uncovered construct or diagnostic.
Only direct file items are visited; unsupported directives in selected `when`
branches still stop collection. This does not establish reference diagnostic
ordering, and the probe never authorizes compilation.
An observed semantic or builtin uncovered kind with exactly one event can also
be attributed to the package of its recorded span. Multiple events of the same
kind remain global totals because the report retains only their first span.

A scope-completeness proof must be tied to the exact selected graph, target,
options, snapshots, artifact and scope hierarchy, and must cease to be usable
after any relevant binding or graph mutation. It must account for every selected
file, active conditional and foreign declaration, import and its visibility,
`using` injection and other generated bindings, as well as duplicate-name
validation. Universe lookup additionally requires the corresponding reference
universe binding to have been installed; a complete package alone is not a
complete universe. A procedure lookup additionally requires its parameter,
result and nested lexical scopes, including shadowing, to be established.
Unselected branches can only be excluded after their selection is justified,
not by resolving a name against the current partial scope. The pending scan
deliberately defers imports and conditional branches and the present universe
is a subset, so it cannot produce that proof. No current graph producer or
consumer supplies complete universe evidence: the scope-independent signature and body restrictions
remain in force, and no census count authorizes compilation.

The former package-binding enumeration and completeness checks have been
removed from the program path. Scope-dependent checks remain conservative
until the selected graph, active declarations, universe and lexical scopes
are established by construction.

On the subsequent construction redesign, reference cases
`m3decl_when_forward_condition` and `m3decl_runtime_builtin_visibility` both
pass with the pinned compiler. The former resolves a file-scope `when`
condition declared inside a later selected `when`; selecting conditionals in
source order against an incomplete package scope is insufficient. The latter
uses the implicit runtime `make` binding without an import. Runtime
`@(builtin)` declarations therefore also belong in the completed universe;
the compiler-initialized type, builtin-procedure and constant inventory alone
is not an exhaustive unqualified name set. The production candidate comparison
for these two cases passed 0/2: it reports a tool failure for the forward
condition and an incorrect undeclared-name diagnostic for `make`. Neither
case establishes candidate parity.

After removal of the post-collection lookup guard, the whole-program probe
resolves known package, file and universe bindings. Conditional selection
continues to guard potentially shadowed names while collection is incomplete;
cyclic and other unsupported selections remain uncovered. Scope completeness
is a constructor obligation; general identifier and type misses still remain
uncovered until their consumers compose complete lexical and universe scopes.

The pinned reference independently reported “Cannot assign built-in
procedure” for all 270 catalogued intrinsic procedure names, with no
undeclared-name findings (`build\m3decl-namecheck\reference.log`). Its nine
intrinsic type names also checked as type aliases. One semantic inventory test
compares the constructed universe and intrinsic scopes, including both bedrock
profiles, against the saved reference-name fixtures. Name presence does not
establish a builtin's checked operation or an unknown type's representation.

On Windows/amd64, using the reference `dev-2026-10-nightly:84bc3fc` with
SHA-256 `19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`,
the whole-program first stops are:

| Selection | First stop |
| --- | --- |
| `base:runtime`, no intrinsic-profile attestation | Resolution, `Selector_Expression`, `core.odin:37`, `intrinsics.Fast_Math_Flag` |
| `base:runtime`, attested atomic and fast-math profiles | Resolution, `Call_Expression`, `core.odin:67`, `type_of(ODIN_DEFAULT_CALLING_CONVENTION)` |
| `core:fmt` and `examples/demo`, either profile setting | Each exceeded 120 seconds; no first stop recorded |

With the attested profiles, the 200-case, two-worker corpus sample at
`build\m3decl-lookup2-200\report.json` produced 22 matches, 163 uncovered
call expressions, 3 uncovered checking options, 2 uncovered names, 1
assembly-body region, 1 foreign block and 8 probe timeouts. These are first
stops, not per-node coverage. `shared_name_later_const_runtime`, previously
observed failing allocation under memory pressure, timed out both in this run
and in a separate single-worker reproduction; neither result is a valid source
rejection. The configured production candidate matched none of four focused
comparisons (`artifacts\corpus\20261104T150421Z-c78280f2\report.json`): it
still reports `make` undeclared, the forward-conditional case fails in its
pipeline, and the two intrinsic cases cannot evaluate the requested checking
options.

After integration r, the same explicitly attested runtime probe still first
stops at `type_of(ODIN_DEFAULT_CALLING_CONVENTION)`. The unmodified
post-inventory probe timed out for both `core:fmt` and demo after 120 seconds.
The 200-case, two-worker census in `build\m3decl-inventory-200\report.json`
recorded 22 matches; first stops were 161 runtime call expressions, three
checking options, two names, one assembly body and one foreign block. Ten
probes timed out; they are tool failures, not rejections. In particular,
`shared_name_later_const_runtime` imports `core:fmt` and still timed out.

The foreign pending queues now size from foreign syntax occurrences instead of
the caller's all-node declaration capacity. With the same windows/amd64 runtime
probe and default policy, one serial measurement of process peak working set
reported 152.5 MiB before and 145.9 MiB after this change; times were 1.797 and
2.000 seconds, respectively. These samples do not establish that the earlier
allocation failure is fixed or that performance generally improves.
The same 200-case sample after queue sizing
(`build\m3decl-sized-200\report.json`) had 22 matches, 163 runtime calls,
three checking options, two names, one assembly body, one foreign block and
eight 30-second tool timeouts. `shared_name_later_const_runtime` again timed
out. This evidence does not establish a fix for its earlier allocation failure.
The intrinsic-name installation also avoids scanning every previously collected
symbol for each catalog entry. Three alternating runtime probes during the
two-worker census had medians of 2.844 seconds before and 2.422 seconds after,
with identical first-stop records. These noisy samples are not a general
performance conclusion.

The final two-worker 200-case census (`build\m3decl-final-200\report.json`)
again reported 22 matches, 163 runtime calls, three checking options, two
names, one assembly body, one foreign block and eight 30-second tool timeouts.
The final fmt and demo probes each exceeded 120 seconds. An isolated
`shared_name_later_const_runtime` probe also exceeded 120 seconds, reaching
826.1 MiB peak working set and about 835 MiB private memory
(`build\m3decl-isolated-memory.json`). Fifteen-second serial samples peaked at
885.8 MiB before foreign queue sizing and 824.9 MiB afterwards
(`build\m3decl-shared-memory-comparison.json`). Two such graphs can still put
the machine under substantial pressure; the original allocation failure is
not reproduced or conclusively fixed.

The catalog binds the selected-reference intrinsic names, but pending dispatch
IDs from the separate builtin branch are not in this branch's `Builtin_Kind`.
Their names currently resolve to reserved IDs and their calls fail closed. The
dispatch-binding test requires the corresponding actual IDs once those
append-only enum entries land. General identifier and type miss diagnostics
also still require their expression/type owners to compose the completed
package and lexical scopes.

The selected sanitizer mask is injected explicitly into the named,
`u32`-backed `ODIN_SANITIZER_FLAGS` bit set. The default corpus assertion
passed the pinned reference. Address on Windows and memory and thread on
Linux were additionally verified by reference object builds of that fixture,
because `odin check` does not accept `-sanitize`. The graph probe supplies the
verified unsanitized default. This is only one part of the universe inventory.

After policy flag injection, the runtime, fmt and demo graphs all reach `When`
and stop at the same `Binary_Expression` in `base/runtime/internal.odin:1199:6`
(`.Address in ODIN_SANITIZER_FLAGS`). Pending collection is complete and direct
imports are 16/16, 236/236 and 274/274 respectively. The observed uncovered
collection-event totals are 18, 127 and 134; these do not prove checking or
scope completeness. Raw streams are in `build\m3-decl-policy-*.stderr`.

The later selected-reference universe inputs cover build identity strings,
the platform subtarget, error-position style, optimization mode,
minimum-OS integer, compile timestamp and target f16 capability. Inputs that
are not known remain unbound. The reference corpus assertions passed for the
default values and the Unix error-position option. Direct reference object
builds also checked every optimization mode, the Darwin minimum OS value,
three nondefault platform subtargets, and the f16 values for Darwin/amd64 and
JS/wasm32. Android subtarget selection could not be built without the Android
NDK; its enum member ordinal was nevertheless checked by the reference
assertions. Local raw identity output and object-build evidence are under
`build\m3-decl-*`.

The census after these inputs, rebased on `a19a6c86`, still stops at the same
runtime `Binary_Expression`; the expression-side general membership change is
not in that baseline. Runtime, fmt and demo respectively collected 742, 13222
and 13948 declarations and bound all 16, 236 and 274 direct imports. Deferred
collection obligations by package and syntax kind were:

| Package | Region | Expression statement | Attributed declaration |
|---|---:|---:|---:|
| `base:runtime` | 6 | 5 | 5 |
| `base:sanitizer` | 0 | 0 | 2 |
| `core:os` | 0 | 3 | 1 |
| `core:math` | 0 | 0 | 1 |
| `core:math/big` (demo only) | 0 | 6 | 1 |
| `core:unicode/utf8` | 0 | 0 | 1 |
| `core:unicode/utf16` | 0 | 0 | 1 |
| `core:sync` | 2 | 0 | 2 |
| `core:sys/windows` | 36 | 2 | 60 |

These are unchecked event counts, not proof that those constructs are valid.
Full graph-specific streams are under `build\m3-decl-optimization-*.stderr`.
The universe is still incomplete: Windows subsystem and default calling
convention constants, the exhaustive basic/builtin inventory and a real graph
producer of universe and import evidence remain necessary before the full
package completeness proof can authorize an absence diagnostic. Foreign-block
library, attribute, calling-convention and member checks also remain separate
obligations; pending collection is not such a check.

The census does record a narrower, ephemeral proof of **source binding
enumeration** for a plain package. Immediately after its own pending scan,
with its freshly constructed artifact and no external mutator, it examines
every selected file and accepts only package clauses, empty items and direct
unattributed value declarations. It verifies every nonblank name against the
collected symbol's spelling, span and package scope; missing/incomplete files,
file tags, `when`, imports, foreign blocks, `using` and other items prevent the
proof. The report's `plain_bindings_proven` is only a historical census
observation, not a reusable capability. Even when true, it neither proves
unique names nor handles universe or lexical scopes, so a sibling declaration
may shadow a universe type and name-sensitive signatures stay blocked. Any
change to the graph, selected files, snapshots, artifact or scope bindings
invalidates the observation; a fresh stage-owned scan is required. The proof
assumes the graph loader's selected file list is complete and the artifact has
only the bindings created by this probe's construction and pending collection.

On the Windows/amd64 selected graphs, using reference
`dev-2026-10-nightly:84bc3fc` (SHA-256
`19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`),
the complete pending-collection census produced:

| Input graph | Packages | Selected files | Collected declarations | Stop | Observed uncovered |
|---|---:|---:|---:|---|---:|
| `base:runtime` | 2 | 31 | 703 | Collection | 18 |
| `core:fmt` | 27 | 203 | 13174 | Imports | 130 |
| `examples/demo` | 30 | 219 | 13900 | Imports | 137 |

No package in any of these graphs met the restricted plain-binding proof.
The syntax-only inventory, which is not an attempted or checked count, grouped
by possible owner is:

| Possible owner | runtime | fmt | demo |
|---|---:|---:|---:|
| syntax structure | 43190 | 301287 | 342741 |
| declaration | 1214 | 15825 | 16619 |
| declaration or expression | 549 | 4423 | 4935 |
| declaration or statement | 1126 | 3199 | 4907 |
| expression | 23324 | 160612 | 186496 |
| expression or builtin | 3480 | 14894 | 18035 |
| statement | 5479 | 32434 | 38872 |
| type | 1878 | 11100 | 12384 |

These are partial probes: none reached `when` selection, declaration resolution,
directive checking or body checking. Where no nested import is present, the
census independently bound graph-linked imports before stopping: 1 in runtime,
175 in fmt, and 200 in demo. This does not check import attributes or include
unlinked virtual imports. The runtime package contributed six uncovered
`Region`, five `Expression_Statement`, and five `Attributed_Declaration`
collection events in each graph; their first locations are `core.odin:729:1`,
`core.odin:315:1`, and `core.odin:965:1` respectively. Its 471 syntactic
procedure bodies are potential blockers, not observed failed body checks. The
fmt and demo root packages contributed no pending-collection events and
respectively have 112 and 97 syntactic procedure bodies. The fmt and demo
graphs respectively contain three and four file-attributed imports, and no
nested imports; this earlier probe stopped at the first file-attributed import without
claiming its attributes were checked.
The direct file-level source-procedure owner counts are 164 in runtime, 74 in
fmt, and 37 in demo; bodies in inactive branches and nested literals do not
gain owners merely from the syntactic inventory. Across all packages, the
scope-independent signature attempts/prepared/blocked counts are 168/0/168 for
runtime, 1463/2/1461 for fmt, and 1902/40/1862 for demo. In the runtime
package the 164 blocked events comprise 64 `Value_Declaration` and 100
`Procedure_Type`; fmt's 74 are `Procedure_Type`, and demo has 36 prepared and
one blocked `Procedure_Type`. These are separate partial observations, not
successful global resolution or whole-program checks.
The restricted real-body attempts/checked/deferred counts across all packages
are 0/0/0 for runtime, 0/0/2 for fmt, and 0/0/40 for demo. The deferred bodies
are in `core:os` for fmt, and `core:os`, `core:thread`, and the demo package
for demo.
Per-package counts, first locations and raw output are retained under the local
`build\m3-decl-binding-census-*` artifacts; the JSON summary includes each
package's construct kinds and possible owners.
Checking signatures that use names requires a stage-owned completeness or
exclusion proof for conditional, foreign, import, using, generated, universe,
and lexical bindings, with explicit invalidation. Existing lookups only prove
absence from the current partial artifact. No unknown-name diagnostic or
checked-body claim follows from these probes.
The census used the test runner with memory tracking disabled; the focused
driver tests separately passed with vet, strict style, and warnings as errors.

After distinguishing uncovered pending bindings from later checking
obligations and honoring file-private tags, the same census reached the
following stages (raw streams in `build\m3-decl-pending-census-*`):

| Input graph | Stop | Bound imports | Remaining observed collection events |
|---|---|---:|---:|
| `base:runtime` | `When` | 16 | 18 |
| `core:fmt` | `Imports` | 175 | 130 |
| `examples/demo` | `Imports` | 200 | 137 |

Runtime's remaining events are the same six foreign regions, five file
expressions and five attributed foreign declarations, plus two attributed
foreign declarations in `base:sanitizer`. These events remain unchecked; the
pending binding scan alone can advance to `when`. The first runtime condition
is at `base/runtime/core.odin:288:1`. Both other graphs stop at the attributed
import in `core/unicode/utf8/utf8.odin:4:12`; they also include an uncovered
foreign `when` and empty item in `core/sys/windows/user32.odin`. No census
result proves complete scope or authorizes a diagnostic.

After census-only binding of attributed imports, the same runtime graph still
stops at its first `when`. The fmt and demo graphs now reach the binding-incomplete
foreign import at `core/sys/windows/bluetooth.odin:4:1`. Their collection-event
totals are 129 and 136 respectively; 175 and 200 graph-linked imports have
been bound, and virtual imports have not yet been reached. The streams are
in `build\m3-decl-attributed-census-*`. `@(require)` attributes and other
import checks remain independent obligations.
The attributed-import corpus case passed the reference and the focused
retained-driver tests passed. A distinct candidate built from this branch
failed the comparison because its production checker rejected the case;
raw evidence is in `artifacts\corpus\20261104T050835Z-f654d8ff`. The reference
reported `dev-2026-10-nightly:84bc3fc` with SHA-256
`19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`.

The reference rejects an unaliased import from `bad-name` and accepts the same
directory with an explicit alias. Graph collection now fails closed for
unaliased directory names outside the proven ASCII identifier subset; Unicode
names also remain uncovered rather than being misclassified. The reference
regression is `m3decl_invalid_import_name`. It passed the reference and the
focused graph tests; a distinct candidate comparison failed because the
production checker did not emit the required structured diagnostic. Raw
evidence is in `artifacts\corpus\20261104T051813Z-df26bf6d`.

The fmt/demo foreign-import blocker cannot be resolved by taking a basename
from the raw literal. With a single `foreign import "system:abc.lib"` and a
`foreign abc` block, the reference accepts `-target:windows_amd64` but rejects
`-target:js_wasm32` with an invalid library name and undeclared `abc`. Replacing
`.lib` by `.o` is accepted on both targets. Both probes use an explicit
contextless foreign procedure so the calling-convention check is not confused
with naming. Reference input and raw exit/stream records are under
`build\m3-decl-foreign-repro\target_*`. For example:

```odin
package main
foreign import "system:abc.lib"
foreign abc { f :: proc "contextless" () --- }
main :: proc() {}
```

Save that input as `build\m3-decl-foreign-repro\target_lib.odin`, then run:

```
odin check build\m3-decl-foreign-repro\target_lib.odin -file -target:windows_amd64 -thread-count:1
odin check build\m3-decl-foreign-repro\target_lib.odin -file -target:js_wasm32 -thread-count:1
```

The retained collection entry has neither an authoritative resolved foreign
path nor target-specific path policy. A complete fix needs that provenance
injected by the owning graph/target adapter and supplied consistently to
collection, conditional branch selection and source-binding enumeration. No
raw-path guess or target-host inference is used; implicit foreign names remain
uncovered. Scope-dependent `when` still needs the reference's graph-wide
conditional declaration dependencies before it can establish absent names.

The semantic collection seam now accepts caller-proven resolved foreign paths
and uses their final component for implicit library names; source-binding
enumeration consumes the same facts. Missing paths, invalid names, multi-path
syntax and non-ASCII names remain uncovered. The reference corpus cases
`m3decl_foreign_implicit_paths` and `m3decl_foreign_implicit_wasm` passed;
focused driver tests and `tools\check.py` passed. A distinct old-driver
candidate rejected the target flags instead of matching either case; raw
comparisons are `artifacts\corpus\20261104T053133Z-7078ba56` and
`artifacts\corpus\20261104T053140Z-0cee85a4`.

Additional reference probes found missing relative and `system:` libraries
do not fail check mode. Relative paths, collection paths, escaped strings and
backticks were exercised across Windows, Linux and WebAssembly; case streams
are recorded in `build\m3-decl-path-probe\results.json`. A WebAssembly
`system:` path with a slash may still have a valid basename; a non-`.o`
`system:` basename without a slash does not. These results constrain the
driver's target-aware path producer; they do not prove the library exists.

The graph probe now produces those facts for the validated target, resolving
ordinary relative and configured collection paths through the platform
canonicalization capability and preserving `system:`'s special resolution.
After binding nine additional implicit foreign libraries, fmt and demo both
reach the foreign-block `when` at `core/sys/windows/user32.odin:210:2`;
runtime still reaches its first file-level `when`. Counts and raw streams are
in `build\m3-decl-path-*.stderr`. Attributes, libraries, conditional bodies,
and their declarations remain independent checking obligations.

Foreign block collection and source-binding enumeration ignore empty
statements without suppressing adjacent members. The reference case
`m3decl_foreign_attributed_empty` confirms combined block and member
attributes, a multiline conditional and an empty separator. Focused driver
tests and `tools\check.py` passed. A fresh distinct old-driver candidate
failed the comparison; raw evidence is
`artifacts\corpus\20261104T054434Z-86504e43`.

Global `when` evaluation now checks expressions normally and guards actual
lookups against shadowing declarations in all attested selected package
sources. Initially only universe entities satisfied this guard; it does not
establish general package/file or lexical scope completeness. Config keys are
data rather than lookups, and bare and parenthesized forms share the same
checking path. Reference cases `m3decl_when_universe_binding` and
`m3decl_when_shadow_cycle`, focused tests and `tools\check.py` passed. A
distinct old-driver candidate failed both comparisons; raw evidence is
`artifacts\corpus\20261104T060057Z-1bf1d3d9`.

The pending conditional collector now returns selected expression statements as
explicit, source-ordered obligations; they are not checked or discarded.
Reference case `m3decl_when_pending_statements`, focused tests and
`tools\check.py` passed. A concurrent build/check run exhausted compiler virtual
memory; the serial rerun passed. The distinct old-driver candidate failed the
comparison, recorded in `artifacts\corpus\20261104T060850Z-ddbe28d2`.

Universe initialization can now consume an explicitly known bedrock mode; an
unknown mode installs no binding. Reference cases `m3decl_bedrock_default`
and `m3decl_bedrock_flag`, focused tests and `tools\check.py` passed. A
distinct old-driver candidate failed both comparisons; raw evidence is
`artifacts\corpus\20261104T061929Z-f23e6a80`.

The conditional lookup guard also accepts registered unconditional constants
when their transitive lookups satisfy the same source evidence. Each condition
has its own cache epoch; previously resolved declarations fail closed instead
of supplying unauthenticated dependencies. Bare and parenthesized forms share
the rule. Reference case `m3decl_when_package_constants`, focused retained
tests and `tools\check.py` passed. The old-driver candidate failed comparison,
recorded in `artifacts\corpus\20261104T063139Z-b0cd8192`. Runtime proceeds
past `ODIN_CODEPAGE_MAGIC` and next stops at the missing universe entity
`ODIN_DEFAULT_TO_NIL_ALLOCATOR`; fmt and demo still stop at the foreign-block
`when`. Streams are under `build\m3-decl-constant-*.stderr`.

The pending collector defers namespace `when` items inside foreign blocks,
and the same branch selector collects their active foreign members with the
enclosing visibility. The graph probe schedules direct foreign-block conditions
in source order alongside file-level conditions. Reference case
`m3decl_foreign_when` and focused retained tests passed; the old-driver
comparison failed in `artifacts\corpus\20261104T064118Z-bb26065c`.
Runtime still stops at the missing allocator universe entity. Fmt and demo
advance to imports, stopping at virtual `base:builtin` in `core/c/c.odin:4:8`
after binding 190/236 and 215/274 direct imports respectively. Streams are
under `build\m3-decl-foreign-when-*.stderr`. None of these observations
authorize name diagnostics or discard deferred foreign checks.

Allocator-selection universe constants now require separately injected known
nil and panic modes; unknown modes create no bindings. The development probe
selects the reference's default invocation (both false). The three flag cases
and bare/wrapped conditional tests passed against the reference and retained
test entry; `tools\check.py` passed. The old-driver candidate failed all three
comparisons (`artifacts\corpus\20261104T065831Z-e96856a3`), including two flag
invocations that it does not accept.

After injecting those default modes, runtime collection and imports remain
complete, and conditional selection advances to `MAP_ENABLED` at
`core_builtin.odin:616`. That declaration was already evaluated by an earlier
`when`; the guarded cache now invalidates and re-evaluates diagnostic-free
prior guarded results under the current epoch rather than trusting stale
dependencies. New tests cover repeated bare/wrapped conditions, newly shadowed
dependencies, and avoiding diagnostic replay. The reference case passed;
the old-driver candidate failed comparison
(`artifacts\corpus\20261104T070251Z-c3260712`).

The graph probe now binds virtual builtin imports to a shared package scope;
its missing members remain uncovered and this scope does not satisfy the
package-completeness proof. The reference import fixture and focused graph test
passed, including a check that a missing represented member produces no
undeclared-name diagnostic. The old-driver candidate failed comparison
(`artifacts\corpus\20261104T070926Z-f167427a`).

`ODIN_BUILD_MODE` can be initialized from an explicit selected output mode;
unknown mode remains unbound. The reference enumerator values and executable
mode passed the corpus cases, and an object-mode reference build passed the
same config-sensitive reproducer. Focused retained tests and `tools\check.py`
passed. The old-driver candidate failed both comparisons
(`artifacts\corpus\20261104T072312Z-8855b9b6`).

The graph can inject proven atomic-enum layout and target metadata into its
intrinsics scope, creating one nominal `Atomic_Memory_Order` entity and its
members. Unknown reference layout leaves the entity unavailable. The reference
enum case and retained tests passed; the old-driver candidate failed comparison
(`artifacts\corpus\20261104T072758Z-adfb3304`). This is not an intrinsics or
universe completeness proof.

Universe initialization accepts individually supplied policy booleans. The
development probe explicitly supplies the reference check-mode defaults;
omitted facts remain unbound. Default, enabled and foreign-error cases passed
against the reference, as did focused retained tests; the old-driver candidate
failed all three comparisons (`artifacts\corpus\20261104T073104Z-ddbaae43`).

The package-private `retained_resolve_type(input, report)` entry resolves a
type-expression node using the input's file scope and returns a `Type_ID`.
It currently resolves already-bound type names through pointer, multi-pointer,
slice, dynamic array, map, named-field struct with packing/raw-union/alignment tags,
union nil policies,
ordinary procedure signature, supported matrix forms, anonymous enum,
enum-element bit set, supported bit-field syntax, type-region and
parenthesized wrappers. Fixed arrays use the retained expression checker for
the count before resolving the element and reuse checker-owned exact values.
Invalid and currently unsupported count forms report uncovered. Dynamic
arrays compare by element identity and their extent comes from target integer
and pointer sizes. Legacy publication rejects them before older consumers
interpret them.
Anonymous structs compare ordered field names, types, decoded field tags and
`using` flags; other prefixes and duplicate names remain uncovered. Map keys are covered only
when their resolved basic, pointer or procedure type is known nonzero-sized
and comparable; other keys are uncovered. Key and value resolution precede
key validation. Missing, unresolved, or non-type
bindings and other syntax report the first uncovered node through the supplied
report and return `Uncovered_Construct`. It constructs composites in the
checker artifact and borrows the tree, snapshot, scope and scratch allocator
for the call. Constructed types remain artifact-owned even if a later
construction fails.

The retained checker constructs typed basics with `retained_typed_basic` and
untyped basics with `retained_untyped_basic`; `retained_basic_info` reads their
identity through transparent aliases. `byte` uses the `u8` identity; `rune`,
boolean widths, endian variants and each untyped kind remain distinct. Typed
layout uses the supplied target's basic table. Untyped kinds have no extent.
Legacy publication rejects retained basics, so they cannot reach an older
lowering consumer before the checker handoff changes.

## Declaration checkpoint

`retained_initialize_universe` installs basic type names, `true`, `false`,
`nil`, and unqualified builtin procedure entities. Identifier checking can
call `retained_universe_operand` after `lookup_name`, assigning provenance at
the use site. `Builtin_Kind` maps these procedure entities to stable IDs;
`expand_values` and `expand_to_tuple` identify the same builtin.
Target OS, architecture and byte-order strings and named enum constants come
from the validated description; the no-entry-point boolean comes from checker
options. The enum type names are not unqualified universe bindings.
Other build metadata constants require their own explicit inputs.
`retained_initialize_intrinsics` installs selected intrinsic-package builtin
entities and `retained_intrinsics_operand` resolves their stable IDs by symbol.
Initialization alone does not establish complete intrinsics coverage.
The SIMD comparison, reduction, bitwise-XOR and shift entities have distinct
IDs; dispatch behavior is described in the builtin checkpoint.
Explicitly named foreign libraries are collected into their declaring file,
or the package when an `export` attribute is present. Whole-program checking
does not yet schedule their path and attribute checks.
Unattributed foreign blocks containing only direct variables and procedure
literals collect package bindings, but still report the block uncovered until
library resolution, attribute validation, and declaration checking are complete.
Constant `tag` attributes accept covered constant string expressions and
diagnose missing or non-string constant values; uncovered and nonconstant
expressions remain uncovered.
`retained_check_procedure_feature_attributes` checks direct file-root procedures
with only literal target-feature attributes. It validates feature names
globally and, with an explicit default-target proof, reports an unmet required
feature as disabled rather than a declaration error. Strict mode turns enabled
features into requirements. Mixed attributes, named expressions, unknown
target flags and feature overrides remain uncovered. Its checker-owned exact
handles must be consumed by the artifact-copying procedure-feature seam; they
do not establish signature, body, call or compilation correctness.

### Scope construction checkpoint

The unconditional program `Bindings` gate and the duplicate public
package-binding enumeration and completeness APIs have been removed. Stage
wire values after the removed gate remain unchanged. The retained program
still uses conservative scope lookup and conditional guards: selected
conditionals, runtime-provided builtin declarations and every universe value
are not yet established. No undeclared-name proof has been published.

On `windows/amd64` with reference `dev-2026-10-nightly:84bc3fc`
(SHA-256 `19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`),
the stable-stage probe reaches:

| Input | First stage | Construct | Source |
|---|---|---|---|
| `base:runtime` | Resolution | `Name` | `base/runtime/core.odin` bytes 25628–25636 (`kernel32`) |
| `core:fmt` | When | `Selector_Expression` | `core/bytes/bytes.odin` bytes 219–248 (`intrinsics.has_target_feature`) |
| `examples/demo` | When | `Selector_Expression` | `core/bytes/bytes.odin` bytes 219–248 (`intrinsics.has_target_feature`) |

These are uncovered events, not successful checks. With complete synthetic
metadata the compiler-initialized unqualified profile is tested against its
declared inventory, and each dispatched builtin ID is tested for a universe
or intrinsic-package binding. Neither test establishes that all reference
intrinsics or runtime-injected `@(builtin)` declarations are installed.
The retained coverage sample at `build\m3decl-stable-200\report.json`
used 200 manifest-spaced cases and two jobs. It recorded 22 covered matches,
164 runtime `Name` first stops at `kernel32`, two corpus-file `Name` stops,
three `Checking_Options`, and one `Asm_Body_Region`. Eight additional cases
had tool failures: seven 30-second timeouts and one allocation failure. The
run exited nonzero; those failures are not valid source rejections.
The semantic metadata has fields for these values, but the retained-program
producer does not yet supply all selected-invocation values. Identity metadata
provides compiler version and library root but has no reference-version hash,
vendor, build-project name, microarchitecture, compile timestamp or minimum
OS version. The producer also leaves some optimization, subtarget, subsystem,
separate-module, Valgrind and LLVM-f16 policy facts unknown. Their values must
be injected rather than inferred from the host or fabricated.

### Post-integration-p declaration checkpoint

The retained checker now installs the synthetic `ODIN_DEFAULT_CALLING_CONVENTION`
enum, `intrinsics.is_package_imported`, and the seven count/reverse bit
intrinsics. A guarded package `when` lookup can use a particular proven
universe or declaration binding without proving that the entire package scope
is complete; missing and imported bindings still fail closed. File imports
accept empty attribute groups and retain a sole `@(require)` use fact.
The virtual builtin package supplies initialized universe type aliases only,
not a complete builtin package. The full development-probe profile explicitly
attests default executable, non-bedrock, non-test, no-CRT-disabled and empty
sanitizer settings; unknown profile information remains unknown.
Post-p commits: `16390167`, `6686568c`, `fda4b596`, `7b26f661`,
`d15e8a48`, `524e405b`, `2b984f93`, `ed6ba156`, `3a396d5b`, `151b3977`.

On `windows/amd64` with reference `dev-2026-10-nightly:84bc3fc`
(SHA-256 `19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`),
the latest graph first stops are:

| Input | Stage | Construct | Source |
|---|---|---|---|
| `base:runtime` | Bindings | `File` | `base/runtime/core.odin`, bytes 0–25738 |
| `core:fmt` | When | `Selector_Expression` | `core/bytes/bytes.odin`, bytes 219–248 (`intrinsics.has_target_feature`) |
| `examples/demo` | When | `Selector_Expression` | `core/bytes/bytes.odin`, bytes 219–248 (`intrinsics.has_target_feature`) |

These are uncovered events, not successful semantic checks. Runtime reaching
Bindings establishes that collection, import setup, and file-level `when`
selection passed the earlier stops; it does not establish that foreign imports
or blocks were checked. At that checkpoint, the whole-program driver could not
supply complete universe/package scope evidence; lexical scopes required
separate statement evidence.

The complete earlier corpus census `build\m3decl-p-bit-census\report.json`
had 5,670 cases: 626 covered matches, 5,044 uncovered, and no tool failures.
Its largest first stops were 4,747 `Identifier_Expression` at runtime's
`ODIN_OS` and 212 `Attributed_Declaration`; it predates the `when`, import and
metadata changes and is not their coverage result. The subsequent full census
was stopped after 249 records under shared memory pressure, including five
30-second probe timeouts; it is incomplete. Its partial first stops were 229
runtime `File` at Bindings, nine unsupported `Checking_Options`, one
`Asm_Body_Region`, one `Asm_Group`, four covered matches, and five tool
failures. Raw records are in `build\m3decl-sanitizer-full\cases.jsonl`. A
12-case sample in `build\m3decl-sanitizer-sample\report.json` independently
had twelve runtime `File` first stops and no tool failures.

`python tools\check.py` passed with these changes. Focused reference corpus
checks passed for the target enums and defaults, sanitizer, universe `when`
cases, bit intrinsics, attributed imports and builtin type aliases. Distinct
production-candidate comparisons failed; they do not prove compatibility of
the production path. Raw corpus reports are retained under `artifacts\corpus`.

### Earlier graph census

The pinned reference is `dev-2026-10-nightly:84bc3fc`, SHA-256
`19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`.
With its Windows/amd64 libraries and the verified fast-math intrinsic profile,
the graph census after conditional import lookup produced these observations:

| Graph | Packages | Files | Declarations | Direct imports | `when` attempts | Resolved | Stop |
|---|---:|---:|---:|---:|---:|---:|---|
| `base:runtime` | 2 | 31 | 746 | 16 | 20 | 2 | Resolution |
| `core:fmt` | 27 | 203 | 13237 | 236 | 27 | 0 | When |
| `examples/demo` | 30 | 219 | 13963 | 274 | 27 | 0 | When |

All three completed pending binding collection and direct import binding.
These are not full semantic checks. Runtime stops at `core.odin:67:31`,
`ODIN_DEFAULT_CALLING_CONVENTION`, on an uncovered `Identifier_Expression`.
Fmt and demo stop at `core/sys/windows/user32.odin:210:8` on an uncovered
`Selector_Expression` for `intrinsics.is_package_imported`. The latter
requires both an authenticated import lookup and a builtin producer with
selected-graph evidence. The conditional import guard proves the former; the
At that checkpoint, the builtin was not yet implemented.

The deferred collection events by package and construct kind are unchanged:

| Package | Kind | runtime | fmt | demo |
|---|---|---:|---:|---:|
| `base:runtime` | `Region` | 6 | 6 | 6 |
| `base:runtime` | `Expression_Statement` | 5 | 5 | 5 |
| `base:runtime` | `Attributed_Declaration` | 5 | 5 | 5 |
| `base:sanitizer` | `Attributed_Declaration` | 2 | 2 | 2 |
| `core:os` | `Expression_Statement` | 0 | 3 | 3 |
| `core:os` | `Attributed_Declaration` | 0 | 1 | 1 |
| `core:math` | `Attributed_Declaration` | 0 | 1 | 1 |
| `core:math/big` | `Expression_Statement` | 0 | 0 | 6 |
| `core:math/big` | `Attributed_Declaration` | 0 | 0 | 1 |
| `core:unicode/utf8` | `Attributed_Declaration` | 0 | 1 | 1 |
| `core:unicode/utf16` | `Attributed_Declaration` | 0 | 1 | 1 |
| `core:sync` | `Region` | 0 | 2 | 2 |
| `core:sync` | `Attributed_Declaration` | 0 | 2 | 2 |
| `core:sys/windows` | `Region` | 0 | 36 | 36 |
| `core:sys/windows` | `Expression_Statement` | 0 | 2 | 2 |
| `core:sys/windows` | `Attributed_Declaration` | 0 | 60 | 60 |

Totals are 18, 127 and 134; these are uncovered checking obligations, not
proof that foreign libraries, attributes, directives or bodies were checked.
Raw output is retained under `build\m3-decl-import-when-*.log`. The opt-in
coverage tests exit nonzero when they report these uncovered obligations.

### Universe evidence still missing

The selected-reference name inventory contains 126 unqualified names in the
non-bedrock profile and 120 in bedrock. It is not a completeness attestation.
The unresolved or unproved entries and obligations are:

- `ODIN_VENDOR`, `ODIN_VERSION`, `ODIN_ROOT`, `ODIN_BUILD_PROJECT_NAME`,
  `ODIN_MICROARCH_STRING`, `ODIN_VERSION_HASH`: the semantic initializer can
  copy individually supplied metadata, but the development graph invocation
  does not supply these values.
- `ODIN_COMPILE_TIMESTAMP`: semantic accepts a supplied timestamp in signed
  Unix nanoseconds, but the development graph invocation does not supply it.
- Every remaining inventory entry: its producer must attest the selected
  reference profile, all values, complete binding coverage and unchanged state
  before setting `universe_complete`. The static inventory alone does not
  establish those facts. The universe proof therefore remains unavailable.

The semantic program entry can receive explicit metadata, while the development
probe supplies only its attested policy and target facts. It does not guess
identity or timestamp. The pinned Windows/amd64 graph probe also explicitly
attests the reference fast-math intrinsic types; this does not attest complete
intrinsics coverage.

### Assigned foreign and attribute baseline

Integration m's distinct-candidate comparison
`artifacts\corpus\20261104T083651Z-837fc4f4` reported
46/61 `foreign_error`, 42/42 `foreign_local`, 27/27 `foreign_bodies`,
20/20 `foreign_declarations`, 15/20 `file_attributes`, and 14/37
`attribute_error` failures. The groups below describe the implicated source
rules, not proven root causes: most candidates returned generic pipeline
failures, so individual causes require reference evidence and composition.
The list comprises all 164 failing IDs in those six categories.

- Library scope, resolution and entity kind: `foreign_library_alias_private_nonliteral_reject`,
  `foreign_library_alias_unknown_used_reject`, `foreign_library_alias_attribute_reject`,
  `foreign_library_alias_forward_use_reject`, `foreign_library_body_value_reject`,
  `foreign_library_type_use_reject`, `foreign_library_alias_use_reject`,
  `foreign_library_builtin_type_use_reject`, `foreign_block_self_value_library_reject`,
  `foreign_block_selected_value_library_reject`, `foreign_block_conditional_value_library_reject`,
  `foreign_block_library_value_use_reject`, `foreign_block_value_library_reject`,
  `foreign_block_missing_library_type_reject`, `foreign_block_builtin_library_reject`,
  `foreign_block_later_foreign_value_library_reject`, `foreign_forward_library_bad_type_reject`,
  `foreign_forward_duplicate_library_reject`.
- Local library scope and resolution: `local_library_alias_nonliteral_private_reject`,
  `local_library_alias_attributed_forward_reject`, `local_library_alias_private_attribute_reject`,
  `local_library_alias_when_duplicate_reject`, `local_library_alias_inactive_shadow_reject`,
  `local_library_alias_duplicate_after_value_reject`, `local_library_alias_shadows_outer_value_reject`,
  `local_foreign_library_alias_use_reject`, `local_foreign_library_alias_forward_use_reject`,
  `local_foreign_library_alias_header_clean`, `local_foreign_library_alias_forward_file_reject`,
  `local_foreign_library_alias_file_cycle_reject`, `local_foreign_library_alias_nested_shadow_reject`,
  `local_foreign_library_alias_unused_clean`, `foreign_library_local_shadow_clean`,
  `local_foreign_block_shadow_library_reject`, `local_foreign_block_forward_constant_library_reject`.
- Grouped foreign names and member types: `foreign_grouped_variable_later_type_collision_reject`,
  `foreign_grouped_variable_selected_duplicate_reject`, `foreign_grouped_variable_self_pointer_reject`,
  `foreign_grouped_variable_type_reject`, `foreign_grouped_variable_duplicate_reject`,
  `foreign_parameter_shadow_reject`, `foreign_library_alias_header_clean`,
  `foreign_library_alias_unused_clean`, `foreign_forward_library_clean`,
  `foreign_grouped_variables_forward_clean`, `foreign_grouped_variables_anonymous_type_clean`,
  `foreign_grouped_variables_clean`.
- Local members and attributes: `local_foreign_grouped_variables_clean`,
  `local_foreign_grouped_variable_type_reject`, `local_foreign_grouped_variable_duplicate_reject`,
  `local_foreign_grouped_variable_attribute_reject`, `local_foreign_variable_thread_local_reject`,
  `local_foreign_variable_static_clean`, `local_foreign_variable_private_reject`,
  `local_foreign_variable_attribute_type_reject`, `local_foreign_variable_attribute_reject`,
  `local_foreign_parameter_shadow_reject`.
- Local types, bounds, signatures and defaults: `local_foreign_failed_parameter_type_reject`,
  `local_foreign_forward_type_bound_reject`, `local_foreign_bound_zero_reject`,
  `local_foreign_bound_unused_reject`, `local_foreign_bound_remainder_reject`,
  `local_foreign_signature_bound_reject`, `local_foreign_two_signature_bounds_reject`,
  `local_foreign_bound_missing_reject`, `local_foreign_missing_type_reject`,
  `local_foreign_missing_pointer_type_reject`, `local_foreign_missing_types_reject`,
  `local_foreign_default_missing_reject`, `local_foreign_default_by_ptr_clean`,
  `local_foreign_default_clean`, `local_foreign_default_bool_reject`.
- Foreign `when` and bodies: `foreign_body_local_nested_bindings`,
  `foreign_body_when_chain`, `foreign_body_when_do`, `foreign_body_when_else_do_separated`,
  `foreign_body_when_inactive_call`, `foreign_body_when_inactive_constant`,
  `foreign_body_when_inactive_initializer`, `foreign_body_when_inactive_body`,
  `foreign_body_when_do_call`, `foreign_body_when_do_type`, `foreign_body_inactive_signature`,
  `foreign_body_local_when_if`, `foreign_body_local_when_return`, `foreign_body_local_when_call`,
  `foreign_body_inactive_break`, `foreign_body_inactive_continue`, `foreign_body_inactive_fallthrough`,
  `foreign_body_active_call`, `foreign_body_scope_runtime`, `foreign_body_selection_runtime`,
  `foreign_local_block_call_clean`.
- Foreign block selection, attributes and runtime: `foreign_empty_block`,
  `foreign_anonymous`, `foreign_blank_block`, `foreign_block_newline`, `foreign_body_when`,
  `foreign_unused_inactive`, `foreign_foreign_attribute`, `foreign_foreign_linkname`,
  `foreign_unused_link_runtime`, `foreign_anonymous_runtime`, `foreign_local_runtime`.
- Foreign imports and paths: `foreign_import_single`, `foreign_import_alias_missing`,
  `foreign_import_list`, `foreign_import_constant`, `foreign_import_final_newline`,
  `foreign_import_expr`, `foreign_import_raw`, `foreign_inactive_import`, `foreign_when_path`,
  `foreign_import_number`, `foreign_import_conditional`, `foreign_unused_path_check`,
  `foreign_import_empty_list_path`.
- Foreign member declarations and signatures: `foreign_body_constant`, `foreign_body_type`,
  `foreign_body_initializer`, `foreign_unused_signature`, `foreign_body_procedure_body`.
- Foreign declaration and block attributes: `foreign_linkage_internal`,
  `foreign_linkage_invalid`, `foreign_linkage_empty`, `foreign_linkage_variable_invalid`,
  `foreign_export_procedure`, `foreign_link_name_empty`, `foreign_init_signature`,
  `foreign_init_convention`, `foreign_require_results_void`, `foreign_disabled_value`,
  `foreign_thread_local_model`, `foreign_static_variable`, `foreign_cold_variable`.
- File attributes and effects: `file_attribute_custom_constraints`, `file_attribute_foreign`,
  `file_attribute_custom_configured`, `file_attribute_custom_const`, `file_attribute_custom_nonconstant`,
  `file_attribute_custom_final_newline`, `file_attribute_custom_trailing`, `file_attribute_custom_nested`,
  `file_attribute_custom_unknown_value`, `file_attribute_chain_runtime`, `file_attribute_import`,
  `file_attribute_init_runtime`, `file_attribute_metadata_runtime`,
  `file_attribute_unused_initializer_runtime`, `attribute_group_where_entries`.
- Declaration and procedure attributes: `m3decl_proc_feature_values`, `m3decl_proc_feature_nul`,
  `m3decl_proc_invalid_features`, `m3decl_proc_conflicting_features`, `m3decl_constant_attributes`,
  `m3decl_constant_tag_expression_nonstring`, `m3decl_constant_tag_missing`,
  `m3decl_constant_tag_nonstring`, `typed_procedure_alias_attribute_reject`, `attribute_private`,
  `attribute_name_value`, `attribute_called_generic`, `attribute_name_type`, `attribute_static_threadlocal`.

The new `retained_check_foreign_import_values` checks the value types of
brace-list expressions and reports covered non-string constants at their
source locations. It does not resolve or validate foreign paths, check import
attributes, validate library or member declarations, or authorize program
acceptance. Other source rules above remain independent obligations.

The full reference run passed 5312/5312 cases:
`artifacts\corpus\20261104T091605Z-bec03787`. Focused retained semantic and
driver tests and `python tools\check.py` passed. Distinct production-candidate
comparisons failed for the new retained-only cases: foreign list values 0/1
(`artifacts\corpus\20261104T084903Z-ee9d09ce`), private `when` dependencies
0/2 (`artifacts\corpus\20261104T090136Z-6d55e50d`), fast-math types 0/2
(`artifacts\corpus\20261104T090834Z-e1df1627`), and imported `when` selector
0/1 (`artifacts\corpus\20261104T091533Z-cceeb088`). These failures are not
retained-checker successes and must not be hidden as baselines.

After integration o, checked foreign procedures and variables retain their
resolved types, library identity, link names, result-use requirements,
thread-local model and supported deferred-procedure facts. Unsupported member
obligations remain uncovered without hiding independently checked neighbors.
The inventory for empty blocks and conditionals no longer depends on the
number of declarations. Package-import intrinsic lookup now reaches the
inventory-based builtin dispatcher; unknown inventory remains uncovered.
The reference passed the foreign-member and link-name cases 5/5
(`artifacts\corpus\20261104T112853Z-02365622`) and the independent-member and
library cases 2/2 (`artifacts\corpus\20261104T113702Z-68ff948c`). The distinct
production candidate passed 0/9 selected retained cases
(`artifacts\corpus\20261104T113352Z-a55fb2ce`).

The two-file link-name cases show that `check` accepts sufficiently similar
signatures but rejects different parameter counts, locating the later
procedure and identifying the earlier source. The selected reference's
`check_link_name_uses` runs after body checking
(`upstream\odin\src\checker.cpp`, around line 7995) and compares link names in
source order (`upstream\odin\src\check_decl.cpp`, around lines 1278–1342).
The retained checker has not yet implemented graph-wide link-name validation,
including non-foreign entities and the reference's ABI-similarity rules; block
registration is not a proof of unique or compatible link identities.

The final retained whole-program probe first stops for `base:runtime`,
`core:fmt` and `examples\demo` at `Foreign_Import_Declaration` in
`base\runtime\core.odin`, bytes 25533–25578, rather than at its earlier foreign
block. This is a collection-stage first stop, not proof that imports, later
foreign members, scope completeness or bodies have been checked.

Recognized foreign imports can now be inventoried with their collected binding
and selected-branch provenance, while legacy collectors continue to report the
checking obligation as uncovered. Whole-program checking remains conservative:
it stops before name diagnostics for a single-path import without authentic
early resolution evidence, even in a conditional branch. The adapter now
supplies supported explicit-name literal paths too; deprecated collection
spellings remain unproved because their parser warning is not transported.
Nonempty path lists have no early resolution obligation and remain pending for
later checking. Reference probes
confirm that a nonexistent relative library passes `check`, constant expression
lists and the represented attributes are accepted, and invalid attributes,
nonconstant paths, and duplicate library names are rejected (5/5,
`artifacts\corpus\20261104T114743Z-f7c0e113`). This is not yet a checked import.
The retained path-value checker now handles single literals and reports proven
nonconstant variable/value operands with representable source spellings,
including parenthesized names. The reference passed those two cases 2/2
(`artifacts\corpus\20261104T120158Z-0f88c7d4`); the distinct production
candidate passed 0/2 (`artifacts\corpus\20261104T120327Z-1504071b`).
The separate retained import-attribute checker validates represented constant
values and retains export, require, duplicate policy, priority and trimmed
linker flags. It leaves unsupported attribute expressions, unknown attributes
and unrepresented priority values uncovered. Four focused cases passed on the
reference (`artifacts\corpus\20261104T120717Z-1d199d15`); the distinct
production candidate passed 0/4 (`artifacts\corpus\20261104T120829Z-9b843a7c`).
The whole-program path checker does not yet invoke this seam or validate
deferred link paths.

## Builtin checkpoint

Runtime `sqrt` now preserves represented scalar and SIMD float types, including
distinct elements, when their byte order matches the explicit target. Scalar
constant folding and unproved or invalid operands remain uncovered. Both
reference cases passed (`artifacts\corpus\20261104T130940Z-85d6e96a`); focused
tests and `python tools\check.py` passed. A distinct production candidate passed
0/2 (`artifacts\corpus\20261104T130954Z-1966fa36`). The appended ID needs its
intrinsics-scope binding.

`simd_reduce_min` and `simd_reduce_max` preserve represented integer and float
element identities. Both reference cases passed
(`artifacts\corpus\20261104T130302Z-0e14385c`); focused tests and
`python tools\check.py` passed. The distinct production candidate passed 0/2
(`artifacts\corpus\20261104T130347Z-22941dc8`). The two appended IDs need
intrinsics-scope bindings; other SIMD domains and diagnostics remain uncovered.

`type_is_float`, `type_is_numeric`, `type_is_ordered`,
`type_is_ordered_numeric`, and `type_is_enum` now classify represented types,
including numeric arrays and complete enum bases. Both reference cases passed
(`artifacts\corpus\20261104T125740Z-217bbea7`); focused tests passed.
`python tools\check.py` passed on retry after its first driver test process
crashed (`build\numeric-type-query-check.log`). The distinct candidate passed
0/2 (`artifacts\corpus\20261104T125918Z-70d5b854`). The five appended IDs
need intrinsics-scope bindings.

`type_is_comparable` now uses the proven retained comparability rules.
Reference passed both corpus forms (`artifacts\corpus\20261104T125346Z-ab71e691`);
focused tests and `python tools\check.py` passed. A freshly built distinct
production candidate passed 0/2 (`artifacts\corpus\20261104T125523Z-f752eb64`).
The appended ID needs its intrinsics-scope binding.

An independent selected-graph selector census counted unresolved
`intrinsics.name` selectors: runtime 473 across 44 names, fmt 775 across 158,
and demo 851 across 160. It visits all selected syntax nodes before import
binding, including inactive branches and non-call selectors; it therefore
counts already-implemented handlers as well as missing ones, and is not a
reachability or coverage measure. Names and counts are retained in
`build\builtin-selector-census.json`; raw streams are
`build\builtin-selector-{runtime,fmt,demo}.log`. Large existing handlers include
`unaligned_store` 129/133/134 and `simd_add` 89/90/90. Currently unbound
families include `type_is_comparable` 0/14/14, `type_is_float` 0/13/14,
`type_is_numeric` 0/13/15, `simd_indices` 6/8/8, `simd_select` 6/7/7,
`simd_reduce_min` 6/7/7, and `sqrt` 6/11/11.
Subtracting names present in the current dispatch leaves 33/164/194 syntactic
selectors across 15/114/116 names, respectively. These still include non-call
members such as `Fast_Math_Flag`, so they are not uncovered builtin-call
counts. The largest remaining names include `simd_indices` 6/8/8,
`simd_select` 6/7/7, `type_map_info` 3/4/4, `type_map_cell_info` 3/3/3,
`read_cycle_counter` 1/6/6, and `atomic_sub` 0/1/11. Dispatch presence does
not prove support for any particular operand.

Runtime reflection of a dynamic `typeid` can now resolve a collected
`__type_info_of` helper declaration through the checked runtime scope before
recording its support edge. Bare and parenthesized cases, including specialized
generic reflection, passed reference (`artifacts\corpus\20261104T124947Z-3334fd65`);
focused retained tests and `python tools\check.py` passed. A freshly built
distinct production candidate passed 0/2
(`artifacts\corpus\20261104T125131Z-1971b821`).

`min`, `max`, and `clamp` accept values of complete integer-backed enums:
constant arguments select exact operands and same-type runtime values preserve
the enum identity. Bare and parenthesized cases passed reference
(`artifacts\corpus\20261104T124627Z-603dbc0c`); focused retained tests and
`python tools\check.py` passed. A freshly built distinct production candidate
passed 0/2 (`artifacts\corpus\20261104T124750Z-5ec87d78`).

Runtime `clamp` reports the reference's three type names at the call for
proved basic typed mismatches. Bare and parenthesized cases passed reference
(`artifacts\corpus\20261104T123314Z-586292b1`); focused retained tests and
`python tools\check.py` passed. A freshly built distinct production candidate
passed 0/2 (`artifacts\corpus\20261104T123353Z-83016ef0`).

Runtime `min` and `max` with only represented basic typed arguments report the
first adjacent mismatched pair at the left argument. The cases passed reference
(`artifacts\corpus\20261104T123115Z-31439357`); focused retained tests and
`python tools\check.py` passed. A freshly built distinct production candidate
passed 0/2 (`artifacts\corpus\20261104T123200Z-e56fa1d6`). Mismatches involving
untyped arguments remain uncovered until conversion diagnostics are proved.

Single string type arguments to `min` and `max` report the reference invalid
type diagnostic after checking type-form arity. Bare and parenthesized
reference cases passed (`artifacts\corpus\20261104T122823Z-b5b10b4b`);
focused retained tests and `python tools\check.py` passed. A freshly built
distinct production candidate passed 0/2
(`artifacts\corpus\20261104T122919Z-2b44a4d4`).

`min` and `max` report nonordered basic type operands before checking type-form
arity. Bare and parenthesized reference cases passed
(`artifacts\corpus\20261104T122601Z-3a095b60`); focused retained tests and
`python tools\check.py` passed. A freshly built distinct production candidate
passed 0/2 (`artifacts\corpus\20261104T122655Z-be7e09a1`).

Runtime `min`, `max`, and `clamp` accept represented string domains and convert
untyped string constants to their single proved typed domain. Both bare and
parenthesized corpus cases passed the reference
(`artifacts\corpus\20261104T122206Z-c919c5f8`); focused retained tests and
`python tools\check.py` passed. A freshly built distinct production candidate
passed 0/2 (`artifacts\corpus\20261104T122316Z-3b7f0d86`).

Runtime-package procedure scopes now permit `type_info_of` and `typeid_of`
through the same checked runtime binding as other packages; the package
scope itself remains uncovered. Reference passed 2/2
(`artifacts\corpus\20261104T121841Z-78a8ce26`); the distinct production
candidate passed 0/2 (`artifacts\corpus\20261104T122029Z-2ff1b0de`).
Focused driver tests and `python tools\check.py` passed.

Atomic order checks defer type-valued and unsupported operands rather than
misreporting them as nonconstant values; invalid recovery is accepted only
when the expression itself recorded an error. Reference passed the type-valued
fixture 1/1 (`artifacts\corpus\20261104T120030Z-0542b058`); the distinct
production candidate passed 0/1 (`artifacts\corpus\20261104T120152Z-5d6f416a`).
Focused tests and `python tools\check.py` passed.

Byte swap reports the reference's SIMD floating-element diagnostic and retains
value-type recovery. Reference passed 1/1
(`artifacts\corpus\20261104T115725Z-d976a222`); the distinct production
candidate passed 0/1 (`artifacts\corpus\20261104T115856Z-3fda2f61`).
Focused tests and `python tools\check.py` passed.

Byte swap now accepts represented SIMD integer/boolean vectors with at least
two total target bytes, including byte-sized lanes. Reference passed 1/1
(`artifacts\corpus\20261104T115538Z-a49fdfe3`); the distinct production
candidate passed 0/1 (`artifacts\corpus\20261104T115659Z-28b277ae`).
Focused tests and `python tools\check.py` passed.

Floating scalar and SIMD bit-count operands now report their reference
integer-like type diagnostic with checked value recovery. Reference passed
2/2 (`artifacts\corpus\20261104T115141Z-9203bd60`); the distinct production
candidate passed 0/2 (`artifacts\corpus\20261104T115428Z-22728665`).
Focused semantic tests and `python tools\check.py` passed.

Bit counts and reverse bits now preserve represented SIMD integer/boolean
vector types. Reference passed 1/1
(`artifacts\corpus\20261104T114945Z-20563f47`), while the distinct production
candidate passed 0/1 (`artifacts\corpus\20261104T115056Z-91acb687`);
`python tools\check.py` passed.

Scalar bit-count and reverse-bit typing is retained for integer/boolean
operands; count constants fold using the selected target width and the
reference's negative-magnitude behavior. The regression passed reference
(1/1, `artifacts\corpus\20261104T114806Z-ef237f02`), and the distinct
production candidate passed 0/1 (`artifacts\corpus\20261104T114755Z-653283f0`).
Focused semantic tests and `python tools\check.py` passed. Selector lookup
still requires the declaration owner to bind the seven appended IDs.

Checked operands now retain direct intrinsic-operation classifications for
atomic operations, memory copies and zeroing, unaligned accesses, and
trap/unreachable. Unknown is not purity and nested effects are not aggregated;
future IR and reachability consumers must preserve evaluation independently.
Focused tests include diagnostic recovery and transparent wrapping;
`python tools\check.py` passed.

Nonconstant and wrong-type atomic orders now emit the reference diagnostic
with the checked type and the appropriate compare-exchange ordering role.
The two cases passed reference checking (2/2,
`artifacts\corpus\20261104T113908Z-6c096865`); a freshly built distinct
production candidate passed 0/2 (`artifacts\corpus\20261104T114145Z-4e4bda2c`).
Focused retained tests cover both ordering roles, wrapped spans, missing
metadata, and missing diagnostic sinks; repository checks passed.

Out-of-range constant atomic orders now emit the reference value diagnostic
and return an invalid recovery operand. Bare and wrapped reference cases
passed 2/2 (`artifacts\corpus\20261104T113608Z-fb358d62`); the distinct
production candidate passed 0/2 (`artifacts\corpus\20261104T113709Z-e60ad37e`).

Invalid compare-exchange memory-order pairings now report the reference
message at the success-order expression and retain the optional-ok recovery
operand. The 36-pair parsed test verifies diagnostics and recovery. Bare and
wrapped reference cases passed 2/2 (`artifacts\corpus\20261104T113300Z-f22884bb`);
the distinct production candidate passed 0/2
(`artifacts\corpus\20261104T113358Z-61f3f4f9`).

`atomic_compare_exchange_weak_explicit` now checks represented operands and
nominal constant success/failure orders, verifies the allowed pairing and
comparable pointee, and returns the optional-ok pointee type. Non-comparability
and individual order diagnostics remain uncovered. A focused parsed
test exercises all 36 order pairs. Reference cases passed 3/3
(`artifacts\corpus\20261104T112324Z-da5338a0`); the distinct production
candidate passed 0/3 (`artifacts\corpus\20261104T112341Z-a59e9b74`).

`atomic_exchange_explicit` now checks represented pointer and replacement
operands, and accepts a constant of the verified nominal intrinsic
`Atomic_Memory_Order` type with value 0 through 5. Missing identity and
unrepresented assignment or order diagnostics remain uncovered. Its
read-modify-write must remain an effect. Reference cases passed 4/4
(`artifacts\corpus\20261104T111548Z-ff9db13c`); the distinct production
candidate passed 0/4 (`artifacts\corpus\20261104T111640Z-b65c3388`).

Reflection now uses checked lookup in the injected runtime package and can
resolve its registered `Type_Info` declaration before forming the result.
Unproved package lookup remains uncovered; a synthetic runtime declaration
test checks resolution and both result types. Reference cases passed 2/2
(`artifacts\corpus\20261104T110852Z-f074deef`).

`#caller_expression()` now returns a string-typed value outside parameter
defaults; a single non-identifier argument records the reference diagnostic.
Identifier and parameter-default resolution remain uncovered. Reference cases
passed 4/4 (`artifacts\corpus\20261104T110254Z-a9b039a4`).

`#reverse` applied to a checked enum type reports its reference diagnostic,
then remains uncovered for subsequent checks. The listed
`control_directive_reverse_enum` and two minimal cases passed 3/3 on the
reference (`artifacts\corpus\20261104T105846Z-84f8640e`).

`#reverse` on a checked map reports the unordered-map error and remains
uncovered for body checking. The listed `control_directive_reverse_map` and
two minimal cases passed 3/3 on the reference
(`artifacts\corpus\20261104T105502Z-cad8d7ae`).

`#reverse` on a checked interval reports the reference loop diagnostic after
checking its bounds, then remains uncovered for body checking. The listed
`control_directive_reverse_range` and two minimal cases passed 3/3 on the
reference (`artifacts\corpus\20261104T105117Z-6271e154`).

Standalone `#caller_expression` outside a parameter declaration reports the
reference error and retains its string-typed value. Default-parameter contexts
remain uncovered. Reference cases passed 2/2
(`artifacts\corpus\20261104T104752Z-f618686e`).

Outside a proven procedure, a false constant `#assert` now reports the
reference message and returns the constant boolean when its argument spellings
are representable on one line. Authenticated named top-level procedures add the
reference signature note; other procedure contexts and unrepresentable
spellings remain uncovered. Procedure cases passed 2/2 on the reference
(`artifacts\corpus\20261104T104406Z-72874196`), and the independent body
checker still cannot prove package-scope bindings such as `false`. Earlier
package-scope reference cases passed 2/2
(`artifacts\corpus\20261104T102959Z-e858684a`); the old production candidate
passed 0/2 (`artifacts\corpus\20261104T103028Z-2b5358be`).

`#partial` switches with represented explicit non-enum scalar tags now report
the reference tag error before checking cases. Untagged switches report it at
the implicit-boolean synthetic span when representable on one ASCII source
line; enum and type switches remain uncovered. Explicit and implicit tag cases
each passed 2/2 on the reference (`artifacts\corpus\20261104T102326Z-50501885`,
`artifacts\corpus\20261104T102712Z-c2351e94`).
`#reverse` over represented fixed-array range loops now delegates the range
checker with scoped checking policies. Whole-procedure lexical and termination
wrapper proof is still required. Bare and wrapped reference cases passed 2/2.
Ordinary array, slice and struct `#partial` composites now preserve the
underlying runtime-value checks; enumerated arrays remain uncovered. The
bare and wrapped reference cases passed 2/2; the distinct old-driver candidate
passed 0/2 (`artifacts\corpus\20261104T101016Z-6893404e`).

The integration-m retained-program probe over 88 `unroll_loops` and
`unroll_error` cases reports 60 `Foreign_Block_Declaration` and 28 graph
diagnostic blockers, with zero tool failures
(`build\unroll-coverage-before`). These are whole-graph observations, not
evidence that the loop bodies were checked.
After these unroll changes, the final retained-program probe over all 116
`unroll_loops` and `unroll_error` cases reports 88
`Foreign_Block_Declaration` and 28 graph-diagnostic blockers, with zero tool
failures (`build\unroll-coverage-final`). Direct no-output development censuses
over the earlier 106 cases reported 78 `When` blockers and 28 graph failures
(`build\unroll-direct-census`); the 10 later dynamic/string cases all stopped
at `When` (`build\unroll-direct-census-final`). These independent censuses
also stop before checking the loop bodies and are not semantic coverage.
The unroll range entry now applies the shared constant range checker before
remaining uncovered. Its invalid interval fixtures passed 2/2 on the reference
(`artifacts\corpus\20261104T091339Z-e03d4642`); the old production candidate
passed 0/2 (`artifacts\corpus\20261104T091404Z-8e8debc1`).
Represented nonconstant range endpoints now report the reference's interval
constant requirement after endpoint type checking. Their reference cases passed
2/2 (`artifacts\corpus\20261104T091614Z-50bef065`); the old candidate passed
0/2 (`artifacts\corpus\20261104T091642Z-edce9d3b`).
Non-nested integer intervals also report the proven 1024-iteration depth
boundary. The reference cases passed 2/2
(`artifacts\corpus\20261104T091939Z-4475bced`); the old candidate passed 0/2
(`artifacts\corpus\20261104T092002Z-7c26ec47`).
Standalone integer intervals below that boundary now check their body once in
a loop scope with immutable value/index bindings. Bare and wrapped reference
cases passed 2/2 (`artifacts\corpus\20261104T092256Z-abe6a037`); the old
production candidate passed 0/2 (`artifacts\corpus\20261104T092339Z-744d4f58`).
Scoped nested integer ranges now accumulate depth and report the crossing
loop's own count at the 1024 boundary. Nested reference cases passed 4/4
(`artifacts\corpus\20261104T092911Z-082083b6`); the old production candidate
passed 0/4 (`artifacts\corpus\20261104T092911Z-4978125c`). Nested direct
entry without the enclosing check remains uncovered.
Fixed-array unrolls now check element/index bindings using the explicit factor
or static array length for depth. Array reference cases passed 4/4
(`artifacts\corpus\20261104T093156Z-6fe5fef9`); the old production candidate
passed 0/4 (`artifacts\corpus\20261104T093159Z-01ee6180`). Full procedure
checking of array parameters remains gated by signature coverage.
Slices with a valid explicit unroll amount now use that amount as the depth.
Slice reference cases passed 2/2 (`artifacts\corpus\20261104T093443Z-9015cb96`);
the old production candidate passed 0/2
(`artifacts\corpus\20261104T093443Z-729b7b7f`). Slices without an amount
remain uncovered.
Dynamic and fixed-capacity dynamic arrays also use a required explicit factor.
Their reference cases passed 2/2 (`artifacts\corpus\20261104T094507Z-5feba540`);
the old production candidate passed 0/2
(`artifacts\corpus\20261104T094837Z-035420ea`).
Nonempty constant UTF-8/UTF-16 strings use encoded byte/code-unit depth and
rune bindings. UTF-8 cases passed 4/4 on the reference
(`artifacts\corpus\20261104T095135Z-71830e8b`), UTF-16 cases passed 4/4
(`artifacts\corpus\20261104T095207Z-b0078707`), and the old production
candidate passed 0/8 (`artifacts\corpus\20261104T095321Z-35e1f899`).
UTF-16 parsed-source checking remains blocked by incomplete universe lookup;
the represented operand path is directly tested.
`intrinsics.is_package_imported` now consumes an explicitly attested complete
selected-package-name inventory; missing evidence remains uncovered. Reference
cases passed 4/4 (`artifacts\corpus\20261104T093949Z-21fcbcdf`); the old
production candidate passed 0/4 (`artifacts\corpus\20261104T094030Z-58b09b53`).
The reference checks parsed package names, not aliases or directory names; its
map contains initial and runtime packages but not the virtual intrinsics
package. DECL owns its intrinsic binding and the driver owns inventory proof.

After rebasing onto integration m, the independent dispatch inventory reported
24 uncovered builtin events in runtime and 101 in fmt: respectively
`type_info_of` 16/89, `typeid_of` 6/9, `min` 1/1, and `max` 1/2.
The inventory uses incomplete scopes and does not inject runtime identity; it
does not measure whole-program behavior. Raw streams are in
`build\builtin-runtime-m3-inventory.log` and `build\builtin-fmt-m3-inventory.log`.
The post-unroll inventory has the same counts and limitations; its raw streams
are `build\builtin-runtime-final-inventory.log` and
`build\builtin-fmt-final-inventory.log`.
After integration n and the directive work, the same probe again reports 24 and
101 uncovered dispatch events with the same per-ID breakdown; raw streams are
`build\builtin-runtime-directive-inventory.log` and
`build\builtin-fmt-directive-inventory.log`. The probe intentionally fails
while reporting incomplete collection.
The reference was `dev-2026-10-nightly:84bc3fc`, SHA-256
`19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`.

The retained checker now reports represented `#panic` arity and nonconstant
string-argument findings, preserving first-operand warning and error-budget
order. Constant-string panics with attested ignore policy return a diverging
no-value operand. With normal reporting and proven package/file context,
single-line byte strings produce their reference diagnostic, including NUL
truncation. Authenticated named top-level procedures add the reference
signature note; the surrounding statement remains uncovered after a reported
panic. The procedure cases passed 2/2 on the reference
(`artifacts\corpus\20261104T102141Z-67cc39a8`). Other procedure-context and
multiline reporting remain uncovered.
These reporting cases passed 4/4 on the reference
(`artifacts\corpus\20261104T101753Z-226e87c0`). Ignored-panic and
unreachable-statement reference cases passed 4/4
(`artifacts\corpus\20261104T101507Z-1dddb886`). Reference argument and ordering
cases passed 6/6 (`artifacts\corpus\20261104T090644Z-7d32995a`); a distinct
production candidate passed 0/6 (`artifacts\corpus\20261104T090645Z-23599164`).
These retained checks do not establish production pipeline parity.

The builtin dispatcher covers `len`, `cap`, `size_of`, and `align_of` for
the domains described by the semantic contract. Constant array lengths,
UTF-8 and UTF-16 string lengths, and target-dependent extents are stored as
checker-owned exact integers. Runtime lengths and capacities retain the
reference's contextual `int`/`uint` behavior. Arity diagnostics name the
written callee, so builtin aliases are not replaced with the canonical name.
Lengths and capacities of SIMD vectors and fixed SOA forms, sparse or ordinary
enumerated-array lengths, and fixed-capacity dynamic-array capacities fold to
constants. Fixed-capacity dynamic-array and SOA-slice lengths and dynamic SOA
lengths and capacities are runtime values.
Lengths and capacities of complete nonempty enum types count named members and
compute the inclusive exact value range, respectively.
Library-source frequency sampling for `base:runtime` and `core:fmt` found
234 `len`, 163 `size_of`, 30 `align_of`, and 14 `cap` calls. After builtin
call routing was integrated, the `core:fmt` graph probe visited 27 packages
and 203 files and reported 669 uncovered builtin dispatches across 16 IDs.
The largest counts were `imag` 138, `real` 134, `max` 97,
`type_info_of` 78, `min` 55, `jmag` 48, `kmag` 48, and `abs` 32.
The probe checks syntax nodes independently with incomplete declaration
context; these counts do not measure total call frequency or coverage.
After adding the scalar numeric handlers on a branch based on `c2245ae6`,
the same probe reported 131 uncovered builtin dispatches across 11 IDs. The largest counts
were `type_info_of` 78, `max` 13, `typeid_of` 9, and `clamp`,
`quaternion`, and `unreachable` 7 each. The same context limitations apply.

Runtime C-string lengths retain the appropriate procedure-typed runtime helper;
an absent, unresolved, or non-procedure helper fails closed.
`size_of` applied directly to address-of records its warning before the
operand check; an outer parenthesis suppresses that reference warning.
Checked addressable variables produce pointer values, while bit-field members
and other unrepresented addressability cases fail closed. `raw_data` handles the represented slice, dynamic-array,
typed-string, and pointer-to-array/matrix domains without defaulting untyped
strings. Pointer domains include enumerated arrays, SIMD vectors, and
fixed-capacity dynamic arrays. `type_of` preserves proven typed identities,
including complete enums, recursive named types and procedure signatures, and
reports untyped basic values. Passing a type directly triggers expression
checking before the type query in the reference; this remains uncovered. Other builtin IDs and
unrepresented domains continue to fail closed. The production driver still
uses the previous checker.

`real`, `imag`, `jmag`, and `kmag` now extract numeric constant components and
return the appropriate floating type for represented runtime complex and
quaternion values. Diagnostics for named invalid domains and non-value forms
remain uncovered.
`min` and `max` select exact constants, including mixed typed constants and
ties, and convert untyped runtime arguments to a consistent typed numeric
domain. Type-limit queries,
including represented integer, floating and complete enum types, preserve the
queried type and use the selected target. Mixed typed domains, conversion
diagnostics and runtime strings remain uncovered.
`clamp` reuses covered ordered-value checking, with its own fixed arity and
constant selection order, including reversed bounds.
`swizzle` covers fixed arrays and SIMD vectors with constant integer indices,
array result hints, addressing modes, and SIMD result-length diagnostics.
Other operand domains remain uncovered.
`offset_of` covers direct and non-pointer-promoted struct fields for its
type-and-field and value-selector forms; missing/indirect field diagnostics
and other operand domains remain uncovered.
`offset_of_by_string` covers direct and non-pointer-promoted ordinary struct
fields with a non-empty constant string and diagnoses represented nonconstant
or non-string field arguments; other forms fail closed.
Both offset queries cover a promoted bit-field member at bit offset zero and
fail closed for nonzero bit offsets. With `Bits :: bit_field u16 {a: u8 | 3,
b: u8 | 5}` and `Outer :: struct {h: u8, using bits: Bits}`, the pinned
reference accepts both offset queries for `a` but aborts in `types.cpp` for
`offset_of(Outer, b)` and `offset_of_by_string(Outer, "b")`; that crash is not
a rejection oracle.
The abort reproducers and raw reference results are in `build\m3builtin-bit-field-reference-abort\`.
`conj` covers represented scalar constants and runtime complex/quaternion
values, including arrays and matrices; other domains remain uncovered.
`complex` covers numeric constant components and consistent runtime floating
components, including compatible contextual hints; other diagnostics and
conversions remain uncovered.
`quaternion` covers both consistent named field conventions and reordered
components, duplicate-field and arity diagnostics; positional and mixed
forms and other diagnostics remain uncovered.
`compress_values` covers single represented values, homogeneous inferred
arrays and matching contextual arrays with represented assignments, including
flattened tuple operands. Tuple-first and heterogeneous inferred results produce
structs with ordered `v0`, `v1`, ... fields. Contextual structs, `any` element
conversions and other diagnostics remain uncovered.
`expand_values` covers nonempty arrays and represented structs, producing
tuples for multiple fields or elements. The conservative entry checks callee
identity and records legacy-alias findings; the checked-callee entry uses an
existing proof without recording them twice. Empty aggregates and unproven
callee identities remain uncovered.
`soa_zip` covers uniquely named or positional slice operands, including
inferred structs and matching contextual SOA slices with reordered named
arguments. Mixed arguments, duplicate or blank names, nonslice operands and
other diagnostics remain uncovered.
`soa_unzip` returns ordered slice tuples for represented SOA slices with at
least two fields; other forms and diagnostics remain uncovered.
`byte_swap` covers basic scalar integer, boolean and floating operands,
defaulted untyped values, and one-byte basic-type diagnostics. Vector, enum,
bit-set and other diagnostics remain uncovered.
`simd_add` covers matching represented numeric vectors and scalar-operand
diagnostics; scalar broadcasts, mismatches and other diagnostics remain
uncovered.
`simd_lanes_ne` covers matching boolean, integer and floating vectors, yielding
unsigned masks sized from the injected target. Scalar broadcasts and
unrepresented diagnostics remain uncovered.
`simd_reduce_or` returns the element type of boolean and integer vectors,
preserving distinct identity; other forms and diagnostics remain uncovered.
`simd_bit_xor` returns the original type for matching boolean and integer
vectors; broadcasts and unrepresented diagnostics remain uncovered.
`simd_shl` and `simd_shr` cover equal-length integer and unsigned-count
vectors; scalar broadcasts and unrepresented diagnostics remain uncovered.
The reference rejects a `distinct` wrapper around a SIMD vector. The handlers
therefore leave such artifact types uncovered while preserving distinct element
types inside a SIMD vector.
`unaligned_load` and `unaligned_store` cover ordinary pointers, represented
assignments and non-pointer diagnostics; tuple arguments fail closed.
`has_target_feature` folds constant strings only when the caller explicitly
proves that the target component's recorded default feature set applies.
Unknown selections, feature or microarchitecture overrides, procedure types
and invalid-feature diagnostics remain uncovered.
`atomic_load` covers ordinary pointers to represented atomic basic and
pointer-like types, with non-pointer and struct-pointee diagnostics. Its
atomic read must remain an effect when graph composition and lowering consume it.
`atomic_exchange_explicit` and `atomic_compare_exchange_weak_explicit` check
represented arity errors and covered correct-arity forms as described above.
`mem_copy`, `mem_copy_non_overlapping` and `mem_zero` cover represented
pointers and integer byte counts, including basic-domain and negative-count
diagnostics; tuple operands and unrepresented conversions fail closed.
`trap` accepts no arguments and returns no value; its runtime effect remains
the responsibility of graph composition. `unreachable` also accepts no
arguments and returns no value; graph composition must preserve its
control-flow semantics.
`type_info_of` and `typeid_of` report represented disabled-RTTI diagnostics
before checking the argument, after arity validation. RTTI-enabled reflection
remains uncovered: type IDs are noncanonical artifact handles, and retention
edges do not identify a query's runtime type-info result for lowering.
`overflow_add`, `overflow_sub` and `overflow_mul` produce typed result/boolean
tuples for matching native-endian integers and report represented basic-domain
and mismatch errors; other conversions and tuple inputs remain uncovered.
The type predicates for arrays, integers, unsigned types, procedures and
internally pointer-like types fold represented types; `type_struct_field_count`
counts represented ordinary struct fields. Polymorphic and tuple types and
unrepresented diagnostics fail closed.
`type_bit_set_underlying_type` preserves explicit backing types, including
array backing, and determines inferred unsigned backing from target layout;
represented non-type and non-bit-set inputs are diagnosed.
`type_has_field` and `type_field_type` resolve represented ordinary struct
fields, including promoted pointer fields, and diagnose represented non-string
field arguments. Checked type-valued expressions are accepted as type arguments.
Missing-field diagnostics use the general structural type
renderer, including its abbreviation of structures over 16 fields; unsupported
type domains and unrenderable diagnostics remain uncovered.
Both offset builtins also accept checked type-valued expressions as type inputs.
Wrapped type syntax is resolved as a type in these and the query builtins.
Disabled-RTTI reflection diagnostics require a known enclosing package distinct
from the injected runtime package, including from nested scopes.
`abs` covers represented basic integer and floating values, runtime
complex64/128 and quaternion128/256 magnitudes with runtime-helper retention,
and rejects basic nonnumeric values. Overflow diagnostics, constant
complex/quaternion magnitudes, and smaller runtime forms remain uncovered.
An invalid first operand to these numeric builtins can provoke an additional
reference diagnostic at the call; that path fails closed rather than returning
only the child diagnostic.

The separate `retained_check_missing_entry` operation checks the direct initial
package scope after collection and honors the no-entry-point option; finding a
name there does not establish a valid entry signature.

`retained_register_declaration` records collected constant handles without
retaining syntax storage. `retained_resolve_declaration` uses the caller's
borrowed `Retained_Declaration_File` records to restore declaring-file context,
then dispatches the initializer and caches successful constant operands.
Direct unattributed package/file enum declarations reserve a nominal identity,
complete it through the atomic enum seam, and publish it as a type-name only
after all fields succeed. Forward expression references can resolve those
declarations, while type-syntax forward references, attributes, local enums,
and other type declaration forms remain uncovered. Nested declaration replay
clears the outer enum construction context.
Supported typed basic constants use the assignment checker's exact conversion.
Basic integer overflow of an untyped integer or rune records an error for
initializers covered by the retained expression-spelling routine. The failed
result is cached separately from successful constants. Other typed forms,
nonconstant results, and conversion failures report uncovered until their
diagnostic rules are checked. Identifier-only declaration cycles report their
cycle path and invalid values, including cross-file paths and a typed
self-cycle. Typed prefixes and multi-declaration typed cycles stay uncovered:
reference assignment findings can alter the visible cycle messages.

Recursive type legality also depends on expression checking while the named
type is still in progress, not just the final type graph. With the pinned
reference, `A :: ^A`, `A :: ^^A`, `A :: []^A` and `A :: [^]^A` report
`Invalid type usage 'A'`; `A :: []A`, `A :: [^]A`, `A :: ^[]A`,
`A :: ^[^]A`, `A :: struct {next: ^A}` and `A :: union {^A}` are accepted.
The probe inputs, raw streams, exit statuses, version and binary digest are
retained under local `build\m3-decl-type-cycle-probe`. General type-valued
declaration resolution remains uncovered rather than guessing this rule.

`retained_collect_when` selects only file-scope conditions made from literals
and operators without name lookup. Scope-dependent conditions remain uncovered,
even when the current partial artifact resolves their names. The reference
scans global conditional declaration sources and solves interacting branch
choices: for example, `when true { true :: false }` is contradictory rather
than a successfully selected branch. A graph-wide source and dependency model
is needed before those conditions can be evaluated soundly. Selected blocks
collect immediate declarations before nested `when` conditions; inactive
blocks are not collected. Invalid or unsupported conditions and active items
report uncovered, and a pending scan is not scope-completeness evidence.

The package-private `retained_decl_config` helper evaluates the default before
applying boolean, decimal-digit integer with optional leading minus, and
nonnumeric string definitions. Other numeric-looking definitions, bad arguments
and nonconstant defaults remain uncovered. It records matched
definition indices; the eventual graph checker must report unused definitions
after all packages are checked. Expression call dispatch must opt in to this
helper before it is used.

The semantic artifact now accepts explicit root and dependency records, with
distinct reasons for runtime helpers and type-information uses. Record queries
return copies and remain available after publication and artifact forking;
cyclic dependencies are permitted. Declaration resolution identifies the
current owner in retained input. Producers must still record their actual
dependencies, and graph composition must supply roots and complete effects
before any liveness or removal decision.

Lexical constant registration keeps the declaring block scope and file context
separately, along with the declaring procedure signature when known. Resolution
does not inherit a use-site procedure; missing lexical signatures remain
uncovered. Block composition must collect and resolve constants before
inserting that block's variables, as the reference does; local cycle reporting
remains uncovered. Typed and untyped local constant initializers use the same
exact conversion and expression seams as package constants.

Registered single-name constant declarations check duplicate, unknown,
forbidden and configured custom attributes after their initializers. Attribute
findings are atomic on failure. The retained-specific collector records
non-private attributed values for later checking; mixed private groups,
attributed overflow and attributed cycles remain uncovered. Other declaration
kinds and attribute effects require their own resolution paths.

Runtime core lookup uses an explicitly supplied runtime package scope and
entity identities, including `Context`; a type lookup remains unresolved until
the corresponding declaration has a checked type. `no_rtti` defaults to false
and supplies the universe `ODIN_NO_RTTI` value. Lexical variable operands are
registered after their initializer and retrieved through ordinary scope lookup.
They do not yet record usage or implement parameter-specific write diagnostics.
Declaration replay resets implicit-context availability to unknown instead of
inheriting the use site's scope flags.

## Statement checkpoint

Lexical and termination evidence now recognizes checked `#reverse` range and
`#partial` value-switch wrappers, including nested checking directives.
`#unroll` remains an explicit non-terminating loop for procedure-completion
evidence while preserving its existing branch boundary.
Repeated value-switch defaults diagnose at each later `case` and retain the
first default's location.
Duplicate constant cases compare converted values and diagnose renderable
simple repeated expressions against the first equal case.
Procedures diagnose provably illegal `fallthrough` placement; proven case-tail
positions through plain blocks are accepted. A terminal fallthrough contributes
the reference's procedure-completion evidence, including error recovery.
Single basic scalar returns in multiple-result procedures report the count
and scalar type, including named-result signatures.
Single tuple returns report their expanded arity at the return statement,
including when the procedure declares one result.
Tuple elements are assigned against their respective result types, including
boxing to `any`, rather than requiring exact type identity.
Tuple-valued and scalar expressions in one return list expand in source order
before arity and per-result checking.
The single missing-enum finding has its reference location-only text rendering.
Missing union type-switch variants are diagnosed before repeated cases.
Unmatched basic type cases are diagnosed in case order after exhaustiveness;
their bindings retain the original union type.
Missing or unmatched pointer-to-basic variants use their reference spelling.
Named distinct-basic variants and their pointer chains render the definition
name; aliases and direct qualified selectors use that same name.
Type switches on `any` check case identities and bind each clause without
requiring exhaustiveness; `#partial` reports the reference error and continues.
Nil cases retain the original binding type and do not cover union variants;
repeated cases identify the first nil expression.
Single-pointer union and any tags use their pointee type for case bindings.
Addressable bindings are mutable for any and pointer tags; non-pointer union
tags report the name-point error while retaining reference recovery.

Inferred multi-name locals can unpack one checked tuple of matching typed basic
elements, or initialize from equal-length lists of checked scalar basics.
Arity, duplicate names, all-blank declarations, named-result and
`using` collisions, and unproven local-use conditions remain uncovered.
`m3stmt_tuple_local` passes the reference; the production candidate does not yet
use this retained body path.
Explicitly typed aggregate locals also accept contextual runtime compound
literals checked against a complete destination.

Enabled statement `using` checks direct fields of proven lexical struct and
pointer-to-struct carriers, retaining field and carrier dependencies and enforcing
statement-order lookup. Collisions, promoted fields and unsupported operands
fail closed; aggregate local construction remains open. The two bound-struct fixtures
passed the reference (`artifacts\corpus\20261104T101553Z-acf28796`), while the
distinct production candidate failed both
(`artifacts\corpus\20261104T101604Z-7f21fb40`).
Preselection fails closed for a `defer using` that can shadow a conditional
name; a deferred block keeps its separate scope. The shadowing rejection passed
the reference (`artifacts\corpus\20261104T102134Z-d035526b`) but not the
distinct candidate (`artifacts\corpus\20261104T102146Z-3c76da3e`).
Source-proven procedure `using` parameters now introduce direct struct fields
into the procedure body, including pointer mutability and nested-block shadowing.
Their signature has the same structural identity as an ordinary parameter; a
previous nominal-type comparison incorrectly suggested otherwise. Reference cases passed 2/2
(`artifacts\corpus\20261104T103332Z-119bf191`); the distinct candidate failed
2/2 (`artifacts\corpus\20261104T103400Z-e1fbae4f`).
Single parameter-using field collisions now report the reference diagnostic and
recover without replacing the existing binding. Reference passed 2/2
(`artifacts\corpus\20261104T104400Z-e198a8a0`); the distinct candidate failed
2/2 (`artifacts\corpus\20261104T104422Z-e0a9eaba`).
Single compatible writes to immutable fields now report the appropriate
parameter-list or statement-`using` diagnostic. Reference rejection cases passed
2/2 (`artifacts\corpus\20261104T103919Z-2607f13a`); the distinct candidate
failed 2/2 (`artifacts\corpus\20261104T103945Z-3358cafd`).

Body `when` precollects constants from selected branches before checking the
sequence. Conditions can use ordinary block constants and constants selected by
earlier conditionals; later conditional names are not used to justify a lookup.
Inactive branches introduce no declarations. The reference accepted both
`m3stmt_when_constants` and its parenthesized counterpart; a distinct candidate
failed both comparisons because this retained body path is not yet a production
driver path: it reports the forward-selected constant as undeclared. Raw
comparison evidence is in `artifacts\corpus\20261104T095955Z-36beb0b7`.
After integration n, checking directives around `when` preserve their policy
during precollection. Reference accepted `m3stmt_checking_when_constants`;
the distinct candidate still rejected it. Raw evidence is in
`artifacts\corpus\20261104T101314Z-9d413d8a`.

Empty statements and blocks containing only empty, nested-block, expression, or
if statements now have retained handlers. Blocks allocate nested artifact scopes and
reject other direct child kinds before traversal because declaration
precollection, scope-exit checks and control-flow validation remain outstanding.
Simple expression statements report unused values and resolved basic types used
as statements, preserving child findings and failing closed without a sink.
Calls, compound expression spelling, declarations, returns, control flow and
procedure-body termination still need their own rules. These handlers are not
connected to the production driver.

An `if` without a header initializer and with block bodies checks its condition and both
branches in nested scopes. Non-boolean covered conditions receive the
reference diagnostic. Initializer and `do` forms remain uncovered.

Dispatch-inventory observations on Windows, reference
`dev-2026-10-nightly:84bc3fc` (SHA-256
`19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`):

| Kind | runtime before → after | fmt before → after |
|---|---:|---:|
| Block | 1405 → 0 | 8082 → 0 |
| Local declaration | 992 → 1309 | 4816 → 6612 |
| Expression | 968 → 1165 | 2910 → 3662 |
| Assignment | 843 → 1099 | 4900 → 6545 |
| Empty | 796 → 0 | 4526 → 0 |
| Return | 716 → 1136 | 5124 → 7960 |
| If | 544 → 11 | 3333 → 176 |
| For | 58 → 65 | 374 → 440 |
| Range-for | 38 → 43 | 334 → 431 |
| Switch | 33 → 42 | 297 → 402 |
| Type switch | 11 → 14 | 80 → 87 |
| Branch | 15 → 22 | 256 → 410 |
| Defer | 0 → 0 | 116 → 135 |
| When | 158 → 229 | 289 → 447 |
| Using | 0 → 0 | 0 → 0 |
| Label declaration | 6 → 6 | 41 → 41 |
| Labeled | 6 → 6 | 41 → 42 |
| Checking directive | 7 → 10 | 44 → 53 |
| Control directive | 9 → 12 | 58 → 79 |
| Unroll-for | 0 → 0 | 12 → 21 |
| Call policy | 0 → 0 | 0 → 0 |

These are dispatch events, not distinct syntax-node counts or a completeness
metric. After these changes an uncovered child or condition can be counted both
during enclosing statement dispatch and when independently inventoried, so drops
in block and if counts do not mean those constructs check successfully. The fmt probe
required disabling the test tracking allocator after its first run returned
`Allocation_Failed`; the complete runs and the runtime runs are retained under
`build\m3stmt\`.

After integration onto `d9777a3b`, the statement-kind counts above remained
unchanged. Total uncovered dispatch events changed from 28452 to 26251 for
runtime and from 158686 to 149753 for fmt as expression and declaration
checking was integrated.

Body-level `when` needs declaration precollection before normal statement
checking. The reference reports `Non-boolean condition in 'when' statement`
for `when 1 {}`; a mutable local declared before `when x {}` is not visible
to that condition and produces `Undeclared name: x`. The direct
statement-checking path alone has different condition wording, so these phases
must not be conflated. The measured source and JSON streams are retained as
`build\m3stmt\when-nonboolean.*` and `build\m3stmt\when-var.*`.

Direct dispatch now checks a single-name mutable local with one initializer,
including basic explicit types and inferred default types, without enabling
locals in block traversal. The initializer is checked before a named variable
enters scope; a blank name produces the reference's no-new-declarations
finding and suggestion, then still checks the initializer. The declaration
resolver currently registers constants only in file/package scopes, and
identifier expressions currently route variables through constant resolution.
Lexical constant precollection, variable operands, body control and usage
tracking are prerequisites for enabling local declarations in blocks.
Direct assignments of one value to `_` now also check inside blocks. Both
paths conservatively reject calls and optional-value operands pending the
assignment-unpacking seam.

Blocks can check initialized scalar-basic mutable locals when vet and
strict-style options are off and the file has no tags. They preflight every
direct declaration and reject constants before adding any variables; local
operand reads use the expression checker's lexical bindings. Successfully
initialized mutable locals are registered after insertion; vet-driven
usage/shadow checks remain uncovered.
An isolated `57c5b826` to `b4fc1e8d` dispatch probe gave local-declaration
events 1309 → 1197 for runtime and 6612 → 5691 for fmt; assignment events
1099 → 996 and 6545 → 6025 respectively. Total events remained 27093 and
153022 because successful block prefixes expose later uncovered nodes.

The isolated comparison of `c2245ae6` to `cbe6a961` gave these uncovered
dispatch-event counts:

| Kind | runtime before → after | fmt before → after |
|---|---:|---:|
| Block | 0 → 0 | 0 → 0 |
| Local declaration | 1309 → 1314 | 6612 → 6678 |
| Expression | 1165 → 1190 | 3662 → 3726 |
| Assignment | 1099 → 980 | 6545 → 5922 |
| Empty | 0 → 0 | 0 → 0 |
| Return | 1136 → 1194 | 7960 → 8218 |
| If | 11 → 11 | 176 → 178 |
| For | 65 → 69 | 440 → 452 |
| Range-for | 43 → 43 | 431 → 447 |
| Switch | 42 → 44 | 402 → 409 |
| Type switch | 14 → 14 | 87 → 87 |
| Branch | 22 → 24 | 410 → 481 |
| Defer | 0 → 0 | 135 → 142 |
| When | 234 → 234 | 447 → 455 |
| Using | 0 → 0 | 0 → 0 |
| Label declaration | 6 → 6 | 41 → 41 |
| Labeled | 6 → 7 | 42 → 44 |
| Checking directive | 10 → 10 | 53 → 53 |
| Control directive | 12 → 12 | 79 → 79 |
| Unroll-for | 0 → 0 | 21 → 24 |
| Call policy | 0 → 0 | 0 → 0 |

These are not distinct-node counts: an assignment handler can expose another
uncovered child or allow an enclosing block to reach a later uncovered child.
The total events were 26740 for runtime and 152468 for fmt in both inventories.

`retained_check_procedure_body` verifies the declaration and signature, creates
a lexical procedure scope, binds parameters and named results, and dispatches
the body through the general statement checker. Incomplete package/file scopes
make nonlocal lookups uncovered, including signature type lookups; lexical
bindings can still resolve when the call-scoped body proof accounts for their
scope chain and forward-visible bindings. The walker records each scope's
source association as it enters it; lookups revalidate that chain. Direct local
constant bindings are precollected and resolved before sequential variables,
and resolved constants do not count as executable return-path statements.
Conditional declarations, `using` and labels currently prevent the proof rather than
allowing premature lookup or diagnostics. No checked-body or lowering evidence
is published.
The lexical check validates named parameter and result bindings against the
prepared signature; it does not by itself authorize nonempty signature handles
or prove unrepresented parameter `using` edges.
The terminating-statement analysis covers final
returns, blocks, both arms of conditionals, unconditional loops without
unproven exits, and default switches with terminating cases. Successfully checked
diverging no-value calls contribute termination evidence and report the
unreachable-statement finding if executable statements follow. A defer never
inherits its child's divergence. Calls without proof and unresolved exits fail
closed. A proven fallthrough reports the missing-return finding.
Anonymous procedure expressions reached in bodies prepare a separate signature,
capture-boundary scope, lexical proof and flow collector. Their association is
owned by the enclosing body call; unresolved capture or signature lookup remains
uncovered rather than guessed.
The current root procedure handle accepts only empty result lists, so the body
entry cannot yet apply that analysis to a result-bearing procedure.
Scalar-boolean `or_return` statements check a boolean or `any` final procedure
result, including named multiple results and conversions between boolean types.
In defers, those forms report the deferred-exit error; void procedures report
the missing-result finding first. An unnamed multiple-result signature ending
in a boolean reports the named-results finding before any deferred-exit error.
Scalar-boolean deferred branches report the defer error independently of any
missing-target error. Deferred blocks hide enclosing loop/switch targets, but
targets nested within the block remain visible.
The package-private checked-child optional-exit seam also preserves the
success type of a checked two-value tuple with boolean status. Expression
dispatch supplies the checked child for bare and parenthesized optional exits;
statement-only discard evidence does not survive value-changing operations.
Evaluation and control-flow effects remain separate obligations.

Direct return checks use the enclosing retained signature and the nearest
procedure-expression boundary. Bare returns handle void and named-result
signatures, or diagnose an unnamed result count; a single scalar result is
assigned to its declared type. Returns in a defer are rejected before their
operands are evaluated. General block dispatch checks returns in nested and
deferred blocks, diagnosing statements after a return outside a defer before
checking the return and subsequent statements. Equal-length lists of scalar expressions and a single
call returning an exactly matching tuple are checked against ordered results.
Unequal multi-expression scalar lists report the reference return-count
diagnostic, including for named results; expression diagnostics and tuple
expansion still fail closed.
Multiple blank assignment targets can discard a call's matching typed tuple or
a matching scalar expression list. Lists of registered mutable locals and
blanks can receive matching scalar expressions or exactly matching typed tuple
elements outside a defer when local vet/style handling is known inactive.
Compound integer arithmetic and bitwise assignments accept same-type mutable
local operands. Literal zero divisors can report their checked diagnostics;
successful constant conversions, shifts, and owned assignment evidence remain
separate obligations.
Loop initializers, conditions, post statements and block or `do` bodies use the
general checkers in reference order; named initializer declarations remain uncovered
until scope-exit usage is proven. Labeled branches and named locals in control
scopes with unverified usage still require additional checking.
If `do` bodies and alternatives dispatch their statements in child scopes and
contribute checked termination evidence.
Fixed-array range loops with up to two immutable value/index bindings can check
their bodies; range expressions and other iterable kinds remain uncovered.
Value switches check initializers, boolean/integer/float/string selectors,
case expressions and case bodies through general checking. Duplicate constants,
duplicate defaults, directives and enum exhaustiveness remain uncovered where
their diagnostics or semantics are not proven.
Partial switches over complete retained enums check their case expressions
and bodies with the enum as the expected case type. Non-partial enum switches
report missing represented names in declaration order, while equal-valued
aliases share constant-case coverage.
Union type switches with identifier bindings check exact, distinct case types;
single-type bodies receive the variant type and multi-type/default bodies
receive the union type. Partial and exhaustive switches are represented.
Repeated renderable variant types diagnose with the reference's current-case
label location. Missing builtin union variants are listed in declaration
order; other missing variant spellings still fail closed.
Unlabeled break/continue resolve their nearest checked loop or switch target,
respect defer boundaries, report invalid targets and unreachable statements,
and record their targets as transient loop and switch termination evidence.
An invalid break across a defer also affects the reference's missing-return
analysis for the nearest enclosing loop or switch, without becoming a valid
control-flow target. Labeled
branches in previously unsupported target and defer contexts and type-switch
fallthrough remain uncovered.
General tuple unpacking and further control-flow coverage remain separate
obligations. Defer dispatch checks already-covered child statements and diagnoses
direct local declarations. The deferred-declaration and return-in-defer findings use
point spans, matching the reference's token-position diagnostics.

The body walker now maintains a call-scoped lexical proof through nested
procedure capture boundaries. Anonymous literals and forward-visible local
procedure declarations use an enclosing owner plus literal node association;
their signatures and bodies are checked separately. Inferred variables can
hold a checked direct or parenthesized literal. Captured runtime locals remain
uncovered until package/universe completeness can authorize the reference's
undeclared-name finding; local constants remain visible. Explicit calling
conventions supported by the signature resolver are accepted. Recursive local
procedures, explicit procedure-typed locals, general context availability, and
unauthenticated generic instance bodies remain uncovered.

Checked ordinary void calls carry separate positive divergence or fallthrough
evidence; absent divergence alone does not establish fallthrough. Body `when`
uses the declaration condition evaluator and records its selected branch for
termination analysis. Selected mutable locals enter the enclosing scope in
source order; inactive locals do not. Conditional constants and other
nonsequential bindings remain uncovered.
Supported labels bind only around their target and maintain procedure-local
uniqueness; labeled break and continue track the loops and switches they exit.
Duplicate labels report at the later name. Resolved non-label targets, non-loop
continue targets, blank declarations and uses, and labels used as expressions
report reference diagnostics; missing and unsupported targets fail closed.
Resolved labeled branches inside a defer report
the reference error after any unreachable finding and contribute the same
missing-return recovery evidence as the reference.
Literal-only `using` statements without file tags or vet/style options produce
the reference's disabled-feature diagnostic; enabled statement support is
restricted as described at the start of this checkpoint.

For the Windows reference `dev-2026-10-nightly:84bc3fc` (SHA-256
`19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`),
the focused reference cases `m3stmt_no_value_call`,
`m3stmt_local_proc_variable`, `m3stmt_local_proc_unreachable`,
`m3stmt_when_binding_free`, `m3stmt_when_unreachable`, and
`m3stmt_using_disabled` passed. The separate `m3stmt_when_local_scope` and
`m3stmt_when_inactive_local` cases also passed on both reference and distinct
candidate. A distinct candidate matched the void-call and
binding-free-when cases but did not match the other four. Raw corpus reports
remain under the ignored `artifacts\corpus\` directory. The production driver
does not yet use this retained body checker.

Ordinary range-for additionally checks strings and string16, slices, dynamic
arrays, fixed dynamic arrays and checked intervals, binding reference element
and index types. Proven enumerated arrays retain their enum index type. Proven
maps bind keys and values in that order, and proven
enum types bind enum values and integer indices. Proven bit-set values bind
one value of the element type. Their block and single-statement bodies use
the same scoped checking. A second bit-set loop name reports the reference
binding-limit error and is not introduced. Range-loop initializers are checked
before the iteration expression in the loop scope; the ordinary loop's
unverified-local-usage restriction remains in force.
Value pointers to supported iterables are implicitly dereferenced once;
double pointers remain uncovered. Pointer-to-map reverse loops use the same
unordered-map finding. The valid and double-pointer fixtures passed the
selected reference (`artifacts\corpus\20261104T142819Z-180db64a`); a distinct
production candidate matched the rejection but not the valid case
(`artifacts\corpus\20261104T143130Z-ca7961d0`).
Unlabeled branch resolution now stops at an `#unroll` body but retains inner
loop/switch targets; the body hook is integrated separately by builtins.
Conditional constants and enabled statement `using` have the restrictions above;
generic-instance body provenance and scope-complete missing-name findings remain open.

For the reference above, a Windows/amd64 syntax census of selected procedure
bodies found 38 runtime and 48 fmt range-for statements, 59 and 11 ordinary
for statements, and 0 and 42 defer statements respectively. It parsed 31
runtime and 3 fmt files, excluding 14 and 2, without parse failures. These
are syntactic counts, not supported-body coverage: the retained graph still
stops at the universe-target constant needed by runtime. The census reproducer
and raw output are retained under ignored artifacts.

The checked interval and map fixtures pass the selected reference individually
(`artifacts\corpus\20261104T134443Z-095661cc` and
`artifacts\corpus\20261104T134808Z-c1941b89`). A distinct production candidate
matches the map case (`artifacts\corpus\20261104T135112Z-b6e9f5bc`) but fails
the interval case (`artifacts\corpus\20261104T134503Z-5dab1bfe`); neither
result proves retained-body coverage. In the six-case retained run covering
these fixtures and the four tuple-return fixtures, all six stop at the
runtime target-constant identifier before body checking, with no tool
failures (`build\stmt-work\retained-coverage`). Direct retained-input tests
exercise the changed bodies independently of that graph blocker.
After integration q, a fresh retained probe covering 15 statement and existing
enum-exhaustiveness cases stops instead at stage 4, `File`, in runtime
`core.odin`, with no tool failures (`build\stmt-work\q-coverage`). These cases
therefore do not demonstrate whole-graph retained coverage.

The body entry now accepts a call-borrowed `polymorphic_bindings` mapping and
checks bodies using a scope constructed from authenticated parameter names.
It checks direct bound type parameters and their substituted signatures;
compile-time value parameters and caller-side deduction/provenance remain
unproven. A focused bound-`$T` return mismatch passes the reference case and
the retained-body test. The generic instance producer must still establish
arguments, constraints and owner/body provenance before invoking this entry or
publishing any instance.

On the reference identified above, focused cases
`m3stmt_labeled_nonlabel`, `m3stmt_continue_nonloop_label`,
`m3stmt_blank_labels`, `m3stmt_blank_branch_label`,
`m3stmt_label_expression`, `m3stmt_range_sequence`,
`m3stmt_unroll_branch_boundary`, and `m3stmt_unroll_inner_branch` passed.
Comparisons with a distinct locally built candidate failed for all eight:
production checking does not yet consume the retained body path. Raw evidence
is under ignored `artifacts\corpus\`; the retained-unit and repository checks
passed.

## Generics

Completed generic record instances retain authenticated parameter names in the
artifact and render in declaration order, including nested instances and integer
arguments. Reference diagnostics use labelled forms such as `Maybe($T=int)` and
`Box($T=Pair($T=int, $U=string))`, rather than the surface call syntax. The
instance renderer fails closed for incomplete records and unsupported constant
spellings. Unconstrained symbolic parameters already render as `$T`; a
specialization such as `$T/[]$E` needs a represented specialization type.
The reference passed `m3generics_record_instance_render`
(`artifacts\corpus\20261104T144913Z-df998b91`); the distinct production
comparison failed (`artifacts\corpus\20261104T144926Z-41eb0b76`).
The retained probe reported all six focused group, value-mismatch, and renderer
cases uncovered at `File` in the reference runtime, with zero tool failures
(`build\generics-group-verdict-render`).

Groups can publish simple templates with independent unconstrained type parameters and
scalar parameters. Trial deduction and ranking use scoped append checkpoints, subtract
two for an unconstrained generic, and prepare only the winning instance in the
caller. The reference passed `m3generics_group_poly_mixed`
(`artifacts\corpus\20261104T140822Z-3d778a5b`); the distinct production
candidate failed (`artifacts\corpus\20261104T140905Z-e357a0ab`). Proven
no-match listings render generic template signatures in declaration order;
ambiguities list tied instantiated signatures in ranking order. Reference case `m3generics_group_poly_no_match`
passed (`artifacts\corpus\20261104T141743Z-4865cc47`); the distinct production
comparison failed (`artifacts\corpus\20261104T142008Z-ce7f1246`). A public
retained-input test checks the complete listing and its order.
The ambiguity reference case passed (`artifacts\corpus\20261104T142414Z-48a5232d`);
the distinct production comparison failed (`artifacts\corpus\20261104T142543Z-702e31ff`).
The generic-only group with two independent type parameters passed the
reference (`artifacts\corpus\20261104T142732Z-9fde7ac8`), while the distinct
production comparison failed (`artifacts\corpus\20261104T142842Z-a80b8da6`).
For a two-argument positional call, a mismatch between a value-bound length and
the second array's length produces the reference's deduction diagnostic at the
array argument. The reference case passed
(`artifacts\corpus\20261104T143125Z-67ea5bbc`); the distinct production
comparison failed (`artifacts\corpus\20261104T143231Z-06ba5f48`).

A final `..T` parameter can receive zero or multiple positional arguments when
an earlier parameter already deduced `T`. Normal call checking validates the
remaining arguments, and repeated calls reuse the same instance. Reference case
`m3generics_variadic_bound_type` passed
(`artifacts\corpus\20261104T135002Z-f2c27be5`); the distinct production
candidate failed (`artifacts\corpus\20261104T135125Z-8f21e7e6`).
An incompatible element is still uncovered by retained call checking; the
reference rejects `m3generics_variadic_bound_mismatch`
(`artifacts\corpus\20261104T135307Z-efc389d6`); the distinct production
comparison also fails (`artifacts\corpus\20261104T135350Z-006558ba`).

Generic call preparation accepts independently resolved integer `#any_int`
parameters and delegates conversion to ordinary calls. It does not treat a
polymorphic type name as a concrete declaration-scope type. Instance bodies
remain fail-closed if universe lookup is unverified. Reference case
`m3generics_any_int_concrete` passed
(`artifacts\corpus\20261104T134346Z-068b3bff`); the distinct production
candidate failed (`artifacts\corpus\20261104T134756Z-cb67239c`).

`where` conditions can read typed integer value arguments; false-condition
definitions include the reference's type and exact constant spelling. The
reference passed `m3generics_value_where` and `m3generics_value_where_false`
(`artifacts\corpus\20261104T134129Z-26aafa03`); the distinct production
candidate failed both (`artifacts\corpus\20261104T134129Z-5f3d5fc6`).

Named generic calls can omit a single-name default that introduces no new
polymorphic type, after supplied arguments determine its substituted signature.
The `m3generics_named_default` reference case passed; evidence is under
`artifacts\corpus\20261104T133755Z-5e96fd74`. The distinct production
candidate failed it (`artifacts\corpus\20261104T133813Z-7f666993`).

Syntax matching compares an authenticated integer value binding with a later
array count before deducing its element type; failed matches leave bindings
unchanged. Reference fixtures `m3generics_value_array_count` and
`m3generics_value_array_mismatch` passed; the distinct production candidate
failed both while it still uses the legacy checker. Raw evidence is under
`artifacts\corpus\20261104T133425Z-f5ea2b19` and
`artifacts\corpus\20261104T133507Z-eb815ca7`.

 Direct calls can bind an integer `$N` value parameter from a proven constant,
 including `$N: $T` where the argument also determines `T`. Equal typed exact
 values reuse an instance and different values do not. Nonconstant arguments
 and mismatches remain uncovered. Reference
 checking passes the identity and nonconstant cases (2/2,
 `artifacts\corpus\20261104T132956Z-96f30f90`); the distinct production
 comparison remains 0/2 (`artifacts\corpus\20261104T133209Z-174e65b5`).

 A positional call may omit a single-name default parameter after other
 arguments establish its type; signature preparation checks the default
 against that substituted type. Invalid substitutions and defaults needed
 to infer a new polymorphic name remain uncovered. Reference checking passes
 `m3generics_default_deduced` and its wrapped form (2/2,
 `artifacts\corpus\20261104T132244Z-72142940`); the distinct production
 comparison remains 0/2 (`artifacts\corpus\20261104T132522Z-a5f6d741`).

 A named variadic argument can also supply the proven slice for polymorphic
 deduction; the named and spread forms reuse the same instance key.
 `m3generics_variadic_named` and its wrapped form pass reference checking (2/2,
 `artifacts\corpus\20261104T131505Z-4cdfc64d`); the distinct production
 comparison remains 0/2 (`artifacts\corpus\20261104T131708Z-bebb64e4`).

 A final polymorphic variadic parameter can deduce its element type from a
 single positional spread of a proven non-distinct slice, then reuse ordinary
 variadic call checking and instance-body caching. Individual arguments,
 distinct slices and untransferred trial-owned slice types remain
 uncovered. The reference spread and distinct-slice rejection cases pass 2/2
 (`artifacts\corpus\20261104T131209Z-c3a61d66`); the distinct production
 comparison remains 0/2 (`artifacts\corpus\20261104T131355Z-eb19ccbe`).

 Non-C variadic parameters bind as slices in concrete and authenticated
 polymorphic instance bodies. Reference accepts `..$T` with a spread slice,
 but reports an ambiguous polymorphic variadic call for individual arguments;
 the body change alone does not authenticate either call form.
 `m3generics_variadic_body` and its wrapped form pass reference checking (2/2,
 `artifacts\corpus\20261104T130402Z-d0868085`); the distinct production
 comparison remains 0/2 (`artifacts\corpus\20261104T130430Z-9126d05c`).
 Concrete body checks using universe names still remain behind package-scope
 authentication.

 Authenticated `$N: $T` instance bodies keep `N` as a compile-time constant;
 signature preparation binds the parameter in its scope without shadowing the
 constant during subsequent type resolution. Nonconstant and type-mismatched
 supplied bindings fail closed. The reference cases
 `m3generics_value_parameter_body` and its wrapped form pass 2/2
 (`artifacts\corpus\20261104T125401Z-09cb9bea`). The distinct production
 comparison remains 0/2 (`artifacts\corpus\20261104T125805Z-7ea20b80`).
 Caller-side value deduction is a separate obligation.

 Instantiated enum parameters are usable as tags in both exhaustive and
 `#partial` switches (`m3generics_enum_switch_partial` and
 `m3generics_enum_switch_exhaustive`, with wrapped forms). Scoped control
 directives participate in lexical-binding proof only when their directive
 and underlying control statement are authenticated.
 Direct calls to registered polymorphic procedures infer type arguments in a
 fork, construct and check a concrete signature, evaluate the instance's
 `where` conditions, and check its body once per template and binding key
 (`m3generics_call_instance`, `m3generics_call_instance_diagnostic`, and
 `m3generics_call_where_false`). Type comparisons in constraints fold using
 proven type identity (`m3generics_type_equality`). Wrapped constraint callers
 retain the opening parenthesis as the reference caller location.
 Named arguments are matched to template parameters before inference, even
 when written out of order or following positional arguments
 (`m3generics_call_named`, `m3generics_call_mixed_named` and wrapped forms).
 A positional argument following a named one reaches ordinary call checking
 when the template bindings can still be established
 (`m3generics_call_positional_after_named` and its wrapped form).
 With no borrowed lexical or control-flow state, the private argument trial
 also checks expressions, without access to the external file reader
 (`m3generics_call_expression` and its wrapped form).
 Array argument dimensions supply count constants to both constraints and
 instance bodies (`m3generics_call_count_where` and its wrapped form).
 Deferred whole-program diagnostic ordering and package-scope completeness
 remain separate proof obligations. A later instance finding at a previously
 reported span fails closed and rolls back that instance's findings rather than
 claiming the reference's deferred deduplication order
 (`m3generics_call_multiple_body_errors` and its wrapped form).
 The seven group cases that mismatched in the earlier production comparison
 all stop at `Foreign_Block_Declaration` in the retained-program probe, before
 group dispatch (`build\generics-group-harness`). The focused group tests
 separately exercise the three wrapped diagnostic forms, overflow selection,
 and constructed `#any_int` signatures; they do not prove source `#any_int`
 declaration preparation.
 Empty calls that match no proven scalar group member produce the reference
 candidate list using authenticated declaration locations
 (`m3generics_group_no_arguments` and its wrapped form).
 Positional scalar arguments rejected by every member retain their unhinted
 types before the aligned list (`m3generics_group_arity_no_match`).
 Matching scalar members with equally best ranks produce an ambiguity
 in reference candidate order, with untyped argument spelling and only the tied
 declarations (`m3generics_group_ambiguous_int`, `m3generics_group_ambiguous_three`,
 `m3generics_group_ambiguous_subset`, `m3generics_group_ambiguous_four`, and
 `m3generics_group_ambiguous_eight`, `m3generics_group_ambiguous_nine`,
 `m3generics_group_ambiguous_nine_ranked`, and `m3generics_group_ambiguous_sixteen`,
 including their wrapped forms). Candidate ordering uses the reference's
 score-sort behavior, which is not stable for more than eight matches.
 A proven `#any_int` conversion has the reference's distance-ten score and
 remains below an exact typed match (`m3generics_group_any_int`).
 An out-of-range constant rejects its candidate without suppressing a later
 representable match (`m3generics_group_overflow_trial`).
 Untyped boolean constants are representable for integer trial scoring at
 distance three, but rejected as integer arguments after selection. Scores
 are added across arguments before selecting a candidate, and only the
 selected candidate emits its conversion finding
 (`m3generics_group_bool_rank_conversion`, `m3generics_group_bool_rank_valid`,
 and their wrapped forms). Numeric constants do not match boolean targets.
 An `#any_int` annotation on a polymorphic type parameter is rejected at
 declaration time with the parameter's source location and `$T` type
 spelling (`m3generics_any_int_polymorphic_header` and its wrapped form).
 On the rebased branch, the opt-in retained-program harness reports all 20
 selected boolean, enum-switch and four/eight/nine/sixteen-member ambiguity
 cases uncovered at `Identifier_Expression`, with no tool failures
 (`build\generics-retained-verdict`). The focused component tests are not
 whole-program acceptance evidence. The reference is
 `dev-2026-10-nightly:84bc3fc`, SHA-256
 `19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`.
 Array length variables are inferred from the source parameter syntax against
 the concrete argument type rather than encoded as nominal type-table counts.
 Both the count and element binding commit atomically
 (`m3generics_syntax_array_count` and its wrapped form).
 Instantiated body signatures accept the inferred untyped integer count and
 resolve it in the parameter dimension (`m3generics_body_count`).
 Procedure `where` conditions evaluate in a scope populated by the instance
 bindings, stopping at the first false condition and retaining the caller
 location (`m3generics_proc_where_count_false` and its wrapped form).
 A body check accepts an already-evaluated instance clause while resolving the
 substituted signature (`m3generics_body_where` and its wrapped form).
 Fixed array patterns can reuse an earlier count and type binding or resolve
 a concrete element type (`m3generics_syntax_array_reuse` and
 `m3generics_syntax_array_concrete`).
 Matrix patterns bind rows, columns and element type in one atomic unification;
 a reused dimension mismatch leaves earlier bindings unchanged
 (`m3generics_syntax_matrix_conflict`).
 SIMD patterns similarly bind a concrete lane count and element, and never
 mistake an ordinary fixed array for a vector (`m3generics_syntax_simd`).
 A `$T/[]$E` specialization deduces `E` from the underlying slice while
 preserving the actual distinct type for `T`; a plain slice pattern does not
 erase that identity (`m3generics_syntax_specialized_slice` and
 `m3generics_syntax_plain_distinct_slice`).
 Nested map, pointer and array syntax recursively binds key, dimension and
 element as one transaction (`m3generics_syntax_nested_map`).

Fully proven duplicate polymorphic parameter declarations can be diagnosed
before instantiation, with the original name location retained
(`m3generics_header_duplicate_type` and `m3generics_header_duplicate_value`,
including wrapped declarations). Unsupported independent parameter obligations
remain uncovered rather than publishing an incomplete set of findings.

Direct polymorphic type-variable deduction uses the reference default type for
untyped arguments and retains the first inferred binding
(`m3generics_deduce_default` and its wrapped form). A trial that allocates
types runs in an artifact fork; its handles do not escape the trial. Deduction
alone does not prove conversion, a substituted signature, or an instance body.
Pointer and slice patterns recurse through their element types; a distinct
slice does not match an ordinary slice pattern (`m3generics_deduce_nested`).
Map key and value inference is atomic; a repeated fresh variable must infer
identical types (`m3generics_deduce_map_conflict`).
Concrete fixed-array patterns require matching counts before recursively
deducing the element (`m3generics_deduce_array_conflict`); symbolic counts
have no authenticated representation.
Concrete basic leaves match only identical types; a later mismatch discards
earlier bindings from the same argument (`m3generics_deduce_concrete_leaf_conflict`).
Dynamic arrays require the dynamic-array shape before element deduction,
including through nested slices (`m3generics_deduce_dynamic_conflict`).
Representable cross-family numeric constants use distance three, behind
same-family conversions (`m3generics_group_cross_family`).
Group dispatch can trial fixed typed-scalar signatures against cached
identifier operands using scoped rollback. It rechecks a unique
exact-match winner on the owning checker; ties and unsupported candidates do
not produce a speculative diagnostic (`m3generics_group_exact_trial`).
Representable untyped constants prefer their default type over another basic
type in the same family (`m3generics_group_untyped_trial`).
Registered procedures with distinct fixed scalar parameter signatures can be
published as a group after all memberships and signature obligations are
proven; invalid or incomplete groups do not publish partial memberships.

The `m3generics_group_fmt_benchmark` fixture imports the real formatting
package and selects a generic member. On Windows amd64 with the reference
`dev-2026-10-nightly:84bc3fc` (SHA-256
`19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`),
the collected graph had 28 packages, 204 files and 13,241 declarations.
One successful call allocated 19,562,980 scratch bytes (6,373,298 peak)
with copies and 67,985 bytes (66,368 peak) with scoped trials. The raw before
log is `build\generics-fmt-generic-before.log`; the after log and five-i64
record are `build\generics-fmt-generic-after-final.log` and
`build\generics-fmt-generic-after.bin`. The census continues after the measured
call and is not a full-program compliance result. The corresponding concrete
winner measured 16,440,142/6,374,892 bytes before and 77,012/67,566 after.
Allocation no longer copies the artifact per supported trial, but existing
linear artifact scans still take time proportional to artifact size; general
argument expressions retain the fork fallback. The benchmark is reproduced by
running `driver.graph_retained_development` with `THOR_M3_COVERAGE` and
`THOR_M3_GROUP_BENCH` enabled, the fixture as `THOR_M3_INPUT`, the selected
compiler root as `THOR_M3_ROOT`, configured source suffix as `THOR_M3_SUFFIX`,
`THOR_M3_OS=windows`, `THOR_M3_ARCH=amd64`, and a project-local
`THOR_M3_BENCH_OUTPUT` path.

Supported fixed scalar groups map named arguments independently for each
candidate and render names in no-match bullets. Templates can contain a
concrete integer `#any_int` parameter alongside independent generic
parameters. A proven nested group is rejected as an identifier; recovery when
valid siblings are present remains uncovered. The reference accepted or
rejected all six focused benchmark, named, nested, and any-int cases
(`artifacts\corpus\20261104T152254Z-2f14fcf7`).
For a type-matching integer identifier passed to a polymorphic value
parameter, the reference rejects a nonconstant argument at the identifier;
other operand forms still require independent checking.
An invalid non-variadic `#c_vararg` prefix cannot publish a generic group
member; declaration checking remains responsible for the reference finding.
The full reference run passed 5946/5946 cases
(`artifacts\corpus\20261104T153029Z-4eb069fa`); the subsequently added invalid
prefix case passed separately (`artifacts\corpus\20261104T153431Z-34ef8d41`).
The distinct production candidate passed 0/6 focused comparisons
(`artifacts\corpus\20261104T152927Z-82a98fa0`), and the later mixed-name and
invalid-prefix comparisons also failed. These results do not establish whole
program compatibility for the retained checker.

Specialization belongs to the defining declaration. A record instance must
reuse its nominal identity for equal ordered type and constant arguments;
type aliases are transparent, distinct types and different definitions are
not. Constant arguments are compared by their converted types and exact values,
not by the spelling or handle of the argument. Procedure specialization also
compares the instantiated parameter and result tuple names and constant values,
not just the ordinary procedure type identity. Stored instance keys and types
must outlive the checker and must not borrow a source tree or checker-owned exact
value. An incomplete recursive instance needs an explicit state and must not
be exposed as a completed one.

Check `where` clauses in source order after binding a particular instance,
before checking its body. A false or non-constant/non-boolean condition rejects
that instance; a failed speculative group candidate must not publish its
findings. For a selected call, preserve the condition location, definitions
and caller location. Template declarations and unselected candidates do not
authorize skipping their independent declaration-time obligations.

Group matching must bind and trial candidates in isolation, using the reference
assignment scores rather than source order. On otherwise equal argument scores,
the selected reference favors a value-polymorphic candidate over a concrete
one, then a constrained type-polymorphic candidate over an unconstrained one;
target-feature matching also affects scores. Tied best candidates and no-match
findings have distinct diagnostics. Candidate trials cannot publish mutations,
retention edges or findings for losing candidates. The selected candidate is
checked with its actual context and its own errors. Global diagnostic ordering,
body scheduling and source completeness remain graph-composition obligations.

The artifact now stores record-instance keys with owned exact-value text and
explicit incomplete, resolving and complete states. Equal keys reuse the same
reserved named type across checker destruction and artifact forks. The caller
must establish the actual record declaration, argument bindings, conversions,
constraints and completed base; the key table alone checks none of them.
Unsupported exact kinds fail closed.

Collected, unattributed struct or union declarations with ordinary or `$`
type or integer constant parameters produce a template operand after their supported header is
checked. This operand does not establish the declaration's field obligations;
whole-graph checking must remain uncovered on it. Ordinary callee expression
checking dispatches that operand to the generic call path, including transparent
callee parentheses. Type arguments and parenthesized definitions use the
ordinary type and declaration-shape resolvers. Each new instance checks its field
types in a scope binding proven-complete type arguments whose other represented
type obligations can be established, and converted integer constants.
Composite arguments include slices and procedure types, with ordinary
type identity governing record-instance reuse (`m3generics_record_composite_argument`
and `m3generics_record_procedure_argument`). Oversized arrays remain uncovered
even behind pointers (`m3generics_record_oversized_argument` and its wrapped
pair). Unsupported headers, fields and argument forms remain uncovered.
Recursive value layouts require cycle proof. A resolving key may supply its
reserved handle during field construction, allowing self and mutual pointer
recursion (`m3generics_record_recursive`,
`m3generics_record_mutual_recursive`, and `m3generics_union_recursive`).
Completed keys are reused only after
their referenced retained types are proven; this prevents a dependent completed
inside a later-failed outer attempt from escaping as valid. Integer constant
parameters are checked and converted to their declared type before keying the instance; their checker-owned
synthetic bindings can be used in field types such as `[N]T`. Equal converted
values reuse the instance independently of argument spelling. A new record
instance checks each `where` expression in source order after binding and before
fields. Constant true conditions permit the instance. For a false condition with
renderable operands, `m3generics_record_where_false` confirms the structured,
text and JSON finding, including the record keyword as caller location;
`m3generics_record_where_order` confirms definition order through hash collisions
and growth. Multiple failures at the same condition remain uncovered because the
reference combines distinct failures into one finding and suppresses duplicate
instances. Nonconstant or unsupported conditions also remain uncovered.

Direct value-layout self-cycles produce the reference cycle diagnostic at the
record keyword when all other represented type obligations are proven. The
bare, wrapped, and zero-length array cases are retained in
`m3generics_cycle_bare`, `m3generics_cycle_wrapped`, and
`m3generics_cycle_zero_array`; unions use the same presentation
(`m3generics_cycle_union` and `m3generics_cycle_union_wrapped`). The reference
may change a subsequent cycle's message when several cycles are checked
together (`m3generics_cycle_order`);
additional cycle findings in one sink therefore remain uncovered. Longer
named-type paths and incomplete sibling obligations also remain uncovered.
Record calls with a positional arity mismatch report the reference count
diagnostic before parameter binding when each supplied argument checks cleanly
(`m3generics_record_arity_few`, `m3generics_record_arity_many`, and wrapped
forms). Arguments that produce diagnostics and named arguments remain
uncovered; the reference can emit additional findings after the arity error.

Procedure-group membership can report proven invalid entries in source order
without selecting a candidate. The reference treats `proc{int}` as a non-procedure
entity but `proc{(int)}` as an invalid parentheses expression; this is a
reference-proven syntax exception, not general wrapper sensitivity
(`m3generics_group_invalid_members` and `m3generics_group_parenthesized_members`).
Parentheses around the entire group remain transparent. Groups with any valid
or unresolved entry remain uncovered until complete candidate selection is proven.
Declaration attributes are independently checked before publishing membership
errors: an unknown attribute can precede them in the reference
(`m3generics_group_attributed_error` and its wrapped form).
Boolean constant `where` conditions on individual entries are checked before
membership: false entries are omitted and true entries retain the underlying
member's diagnostic position (`m3generics_group_where` and its wrapped form).
Nonconstant or otherwise unproven conditions remain uncovered.
Invalid binary, call, index and slice members are classified without evaluating
their subexpressions, as in `m3generics_group_expressions` and its wrapped form.

Procedure-instance keys now share the artifact-owned argument storage but use
separate instance IDs, not nominal type IDs. Completion stores a retained
signature only after the caller has checked the instance. Argument types are
compared with nested procedure tuple names, as demonstrated by the distinct
`apply` specializations in `m3generics_procedure_value_identity`; unsupported
type-name comparisons fail closed. The caller must also prove the finalized
signature's tuple-name and procedure-property identity before reuse;
key equality alone is not proof of body validity or emitted address identity.

The pinned reference distinguishes `T: typeid` from `T: (typeid)` in a record
parameter list: the former accepts `Box(i32)` as a type parameter, while the
latter treats the parameter as a constant and rejects that argument with
`Expected a constant value for this polymorphic type argument`; the regression is
`m3generics_parenthesized_typeid`. This reference-proven exception applies to
record parameter classification only. Conversely,
`(Box)((i32))` and `Box(i32)` are equivalent calls. The current parameter
classification preserves that reference distinction; it does not treat the
uncovered constant-parameter case as a checked rejection.

In `m3generics_procedure_value_identity`, the pinned reference assigns a nil
procedure value when `identity` is parenthesized before assignment to
`proc(int) -> int`. Direct assignments produce a callable value and compare
equal. The fixture checks the nil value without calling it.
It does not justify syntax-based coverage gates or equating specialization keys
with emitted procedure addresses.

The current artifact publication gate rejects retained-only type kinds and
retained-marked aggregates. A key table containing such an instance therefore
remains usable only in a writable artifact or fork; successful publication
requires a separately audited retained publication and lowering boundary.

The retained checker currently has no resolved procedure/template or group
declaration operand. Until those seams exist, the call paths must remain
uncovered rather than fabricate a checked instance. The existing legacy generic
checker does not by itself establish retained exact-value, scope or publication
correctness.

## Composition

The pinned reference's `check_parsed_files`, `check_import_entities`, and
`check_all_global_entities` establish the following order; it is not equivalent
to resolving each file and its bodies before moving to the next file:

1. Parsing and per-file declaration collection can overlap. Collection workers
   hold their semantic findings while parsing proceeds. If parsing reports an
   error, the held findings are not published and checking does not begin.
2. Collected package exports are installed, global conditional and foreign
   sources are scanned, and the import graph is ordered. The global/runtime
   scope is first; remaining packages are selected by dependency count and then
   path, decrementing dependants as packages are removed. A cycle also reports
   import-path findings; the reference continues after them.
3. Imports are bound across the graph before conditional and foreign sources
   are resolved. Type aliases and package entities are assembled, newly exposed
   exports are installed, and package/file scopes become read-only. Source
   ordering of entities uses package order, sorted filename within a package,
   declaration order, then byte offset.
4. Global declarations are checked in strongly connected dependency groups.
   Group members retain source order; dependencies may be resolved on demand,
   and lazy entities are checked only when used. File-scope directives follow
   globals. Queued procedure bodies follow preload initialization; nested
   procedures wait for their parent body. Foreign paths, deferred procedures,
   scope usage, type/inline cycle checks and initialization/liveness analysis
   are separate later obligations. A checked signature is not a checked body;
   library bodies cannot be exempted merely because they are library sources.

The emission budget and the published order are different. In `error.cpp`,
the hold flag is per worker but held findings and their counts belong to a
shared collector. On a clean parse, releasing held findings keeps the first
limit errors in held emission order and all held warnings, adds *all* held
counts to the normal counts, and exits before checking if the total errors
exceed the limit. Ordinary errors increment the count before publication; the
first exceeding the limit triggers printing and exit without being appended.
Warnings do not consume the limit unless promoted to errors; ignoring warnings
suppresses them. The default is 36 and `-max-error-count` must be positive.
Storage capacity is not the budget. A sink truncated to 36 messages, a
post-sort truncation, or treating each worker as an independently bounded sink
does not implement this model.

At publication the reference sorts findings by tokenizer byte offset, line,
column, then full path, not by phase, package, or file ID. Same-position
records are merged: the retained record supplies the headline and severity,
and distinct remaining continuation text can be appended. The sort provides
no source-level guarantee about which same-position finding becomes the
headline. JSON's `error_count` is the number of records after merging,
including warnings. In the probes below text mode prints findings without an
additional `N errors` summary; no such summary is added by `print_all_errors`.

Evidence uses the corpus fixtures and the actual reference
`dev-2026-10-nightly:84bc3fc`, SHA-256
`19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`,
Windows/amd64, with `-thread-count:1`:

| Fixture | Observation |
|---|---|
| `m3compose_files_duplicate` | The redeclaration in `b.odin` points to `a.odin`; subsequent errors from both files interleave by offsets 38, 39, 42, 43 rather than by file. |
| `m3compose_imported_errors` | Dependency and root errors interleave at equal or nearby offsets; at offset 44 with the same line and column the dependency's path sorts before the root's path. The root body error is also present. |
| `m3compose_global_body` | Body errors at offsets 32 and 35 print before global errors at 50, 54, 65 and 69, although globals are checked first. |
| `m3compose_error_limit` | With limit 2 only the global errors at 50 and 54 survive; the earlier-positioned body errors never enter the collector. |
| `m3compose_import_cycle` | Both import-path records and independent global/body errors are present. Same-position merging leaves the `refers to` headlines in this run rather than the cycle headline. |
| `m3compose_held_default`, `m3compose_held_limit` | Forty collection errors yield 36 and 2 records respectively; checking the body does not run once held error counts exceed the limit. |
| `m3compose_parse_suppresses_held` | The parse error in `b.odin` is the sole published record; file-scope `using` errors from the other file are absent. |
| `m3compose_warning_limit`, `m3compose_warning_promoted_limit` | At limit 1 the former publishes two warnings and one error; promotion makes the first budgeted record an error and stops the next error. The budgeted error is at offset 126, not the earliest source error. |

The corpus JSON reports and raw streams for these runs are under local
`artifacts\corpus\20261104T053534Z-d4cb1224`; additional text, repeat
and promotion probes with command, version and digest are under
`build\m3compose-ordering`. These observations do not establish deterministic
parallel scheduling or comprehensive semantic compatibility.

`retained_check_program(input: Retained_Program_Input) -> (Retained_Program_Result, Error)`
owns a fresh checker and artifact for the call. It collects selected files,
binds available graph imports, registers and resolves entities, collects
selected conditionals, prepares procedure signatures, checks available
file-scope statements and queues procedure bodies, including library bodies.
The sink tracks emission budgets separately from positional sorting and
same-position merging. A first finding stops this development composition:
dependency-SCC scheduling, complete binding and effect proofs, and whole-graph
emission ordering are not yet established. Consequently it returns uncovered,
not a source acceptance or rejection, even if available subchecks finish.
Foreign-path facts must be supplied by a graph producer; this probe does not
invent them.

`tools\retained_coverage.py` runs the opt-in test executable for a case list or
the entire manifest. It writes binary records, per-case JSONL, a summary and
reference fingerprint under `build\`; unsupported checking options are
uncovered and process/graph failures are separately counted as tool failures.
Its checked-result comparison requires exact exit status and diagnostic streams
apart from documented path normalization. The program entry itself never emits
a checked-result record. A source- or graph-phase error instead produces the candidate's
complete early-exit output for comparison; coverage classifies it as a match
or mismatch rather than asserting parser equivalence. Warnings alone continue
to semantic checking, where an uncovered result stays uncovered.
The owner breakdown assigns collection events to declaration checking and
resolved builtin events to builtins. Other events remain assigned to compose
until their producing subcheck is authenticated; this is an instrumentation
owner, not a guess about an expression or statement implementation.

On the manifest based on `43570aec`, the first complete run recorded
0 covered-match, 0 covered-mismatch and 5,112 uncovered records. The leading
categories were `Region` 4,385, `Graph_Diagnostic` 615 and
`Checking_Options` 96. Sixteen records were tool failures, not valid source
outcomes: 13 `Probe_Failure` and 3 `Graph_Failure`. A separate serial retry
reached `Region` for five of those cases and still had 11 `Probe_Failure`
records. The original report and retry remain separate under
`build\m3compose-coverage-rebased-all` and
`build\m3compose-coverage-rebased-retest`; both retain the reference version
and binary digest. These results identify stopping points, not feature
coverage or a production readiness claim.

After rebase all ten composition fixtures passed their reference expectations
(`artifacts\corpus\20261104T064304Z-58a576d5`). The distinct existing-driver
candidate matched 2/10 (`artifacts\corpus\20261104T064325Z-da4de921`);
this is not a retained-checker comparison. A focused whole-program test also
checks that the held budget is applied before sorting across two files.

The integration-k full manifest measurement has 5,146 cases: 599
covered-match, 5 covered-mismatch and 4,542 uncovered, including 11 tool
failures (`build\m3compose-k-coverage`). The reference was
`dev-2026-10-nightly:84bc3fc`, SHA-256
`19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`.
All covered records are earlier parse-phase rejections, not semantic
completion. The five mismatches are two foreign unroll cases, which the
reference accepts, and three label-name cases with different diagnostics.
In `unroll_foreign_procedure` and `unroll_checked_foreign`, the full parser
retains foreign/file statement scope inside an unroll body nested in a
procedure's foreign conditional. In `label_name_group`, `label_name_number`,
and `label_name_selector`, label dispatch recognizes only a bare identifier
before the colon and misparses expression-shaped labels. Correcting those
parser rules would alter the production driver. The development probe later
temporarily marked these findings uncovered; coverage now compares early
source errors as candidate outputs without claiming parser equivalence.

After adding definition, custom-attribute and source-location option transport,
a serial rerun of the 85 configuration stops and 11 tool failures is retained
separately in `build\m3compose-k-final-retest`. Replacing only those records
in the original measurement gives 603 covered-match, 5 covered-mismatch and
4,538 uncovered (`build\m3compose-k-composite.json`). This is a composite of
two probes, not a second full run. Its complete non-tool-failure breakdown
has only three groups, so there are no additional top-15 entries to report:

| First stop | Owner | Cases |
|---|---|---:|
| `Foreign_Block_Declaration` | decl | 4,454 |
| `Checking_Options` | compose | 54 |
| `Graph_Diagnostic` | compose | 19 |

The foreign-block result refines a structural file-level `Region` to its
actual declaration; it does not skip the pending block. Eleven persistent
tool failures are separate: two imaginary-number cases and nine assembly
cases. Minimal probes show, respectively, an error state without emitted
findings and an incomplete parsed source owner; neither is a source rejection.
The remaining graph findings lack sufficient ordering/provenance evidence to
publish. The program entry still cannot authorize a successful compilation:
foreign declarations, full binding and universe provenance, body/flow,
initialization and liveness proofs remain obligations even for an empty root
package because its runtime graph must also be checked.

On integration-l base `a19a6c86`, the complete retained-coverage manifest
contained 5,212 cases: 0 covered-match, 0 covered-mismatch and 5,212 uncovered,
including 15 tool failures (`build\m3compose-l-coverage\report.json`). The
manifest includes ten composition fixtures beyond that base's 5,202-case
production comparison. All graph findings were already fail-closed in this
run; the earlier covered counts cannot be compared as proofs.

A subsequent composite replaces exactly the initial `Graph_Diagnostic`,
`Checking_Options`, and tool-failure records with disjoint retests from
`build\m3compose-l-retest-a\report.json` and
`build\m3compose-l-retest-b\report.json`. The full manifest SHA-256, reference
binary digest and version output, target, and retest ID coverage were checked
before replacement. The 693 retested cases used probe SHA-256
`ce958d2c7fa259f0faedee8f98400cf7e5d52da5fa9fd078fb361452437b080e`;
the original used
`1e094e3049e707c594b6c0d6a4a4bf92166cb400286ff295ea1802d5b5c7bd9b`.
This is not one full run of the newer probe. The composite and source paths
are recorded in `build\m3compose-l-composite.json`. Its totals remain
0 covered-match, 0 covered-mismatch and 5,212 uncovered; 11 of those are
tool failures. Its leading non-tool-failure first stops are:

| First stop | Instrumentation owner | Cases |
|---|---|---:|
| `Foreign_Block_Declaration` | decl | 4,523 |
| `Source_Diagnostic:PAR147` | compose | 454 |
| `Source_Diagnostic:PAR150` | compose | 49 |
| `Checking_Options` | compose | 47 |
| `Graph_Diagnostic` | compose | 47 |
| `Source_Diagnostic:PAR090` | compose | 14 |
| `Source_Diagnostic:LIT003` | compose | 13 |
| `Source_Diagnostic:PAR002` | compose | 8 |
| `Source_Diagnostic:PAR091` | compose | 7 |
| `Source_Diagnostic:PAR149` | compose | 7 |
| `Source_Diagnostic:PAR003` | compose | 5 |
| `Source_Diagnostic:PAR001` | compose | 5 |
| `Source_Diagnostic:LIT006` | compose | 4 |
| `Source_Diagnostic:LEX007` | compose | 3 |
| `Source_Diagnostic:LIT001` | compose | 3 |

`Source_Diagnostic` identifies the first authenticated local parser, lexer or
literal finding for attribution, not proof of reference-equivalent recovery
or a checked rejection. Remaining graph findings include import, package and
build-tag findings and warnings. Their reference emission ordering and
completeness remain unproved. Remaining option stops include malformed or
duplicate flags, target and feature overrides, and metadata-bearing policy
flags. The selected-target effects of feature overrides are not established
by the target package's global-name validator. These cases stay uncovered.

All observed foreign-block stops point to `base\runtime\core.odin`, byte span
19057..19223, an unnamed block containing `_startup_runtime` and
`_cleanup_runtime`, each `proc "odin" () ---` with a `link_name` attribute.
Binding enumeration does not prove block and member attributes, link names,
calling convention, foreign signatures and declarations, or applicable
library resolution. There is no public accessor proving those obligations.
Likewise the scope check lacks independently attested complete universe names
and values; the missing calling-convention binding and its observable enum
member prevent a complete-value attestation. The program input can forward
caller-supplied universe metadata without inventing build identity or time.
The persistent failures comprise `m3exact_complex_arithmetic`,
`m3exact_imaginary`, and nine assembly cases. They are tool failures, never
valid source rejections.

The integration-m reference source confirms the phase gate, not parser
equivalence: `main.cpp` calls `parse_packages`, prints and returns when
`any_errors()` is true, then releases held findings and calls
`check_parsed_files`; `parser.cpp` tests the individual file's error count
before parsing its declarations. Unpromoted warnings do not trigger this gate.
A direct reference probe with a deprecated `#field_align` warning followed
by an undeclared call produced both the warning and the later checker error
(`build\m3compose-warning-proof\reference.json`). Therefore even an authentic
source warning cannot be published as a complete program result without
continuing semantic checking.

The pinned-reference comparison with a freshly built integration-m candidate
still fails all five prior parser counterexamples
(`artifacts\corpus\20261104T085926Z-eb684a05`): the two unroll examples
are accepted by the reference but rejected by the production parser; the three
label examples produce different error positions or diagnostics. A broader
comparison of the 47 observed graph findings matched those fixtures, but
corpus agreement does not establish a general parser or graph-diagnostic
equivalence proof. These five cases are reported as covered mismatches, not
silently treated as matching reference diagnostics.
For example, `label_name_group` reaches the reference checker, which reports
an invalid label name and an undeclared name; the production parser instead
reports two syntax errors at different offsets. `unroll_foreign_procedure`
exits 0 in the reference but exits 1 with production syntax errors.

The new LF fixtures `m3compose_warning_before_check` and
`m3compose_warning_before_parse_error` passed their reference expectations
(`artifacts\corpus\20261104T091443Z-5eac94c0`). In the first, the reference
emits the checker error at byte 30 before the earlier-produced parse warning
at byte 60. In the second, it emits a parse warning at byte 26 and parse error
at byte 59, without checking the undeclared name in the body. The development
probe keeps warnings while continuing the checker; because semantic results
remain uncovered, it cannot yet publish the combined warning/checker stream.
The early diagnostic result is currently composed by the development driver,
before calling `retained_check_program`; that semantic entry does not accept
front-end findings or return a completed diagnostic stream. Completing its
output seam and merging parse warnings with checked findings remain separate
obligations, rather than a claim made by the early-exit comparison.

The full source-only coverage run on integration m contains 5,306 cases and
reports 611 covered-match, 5 covered-mismatch and 4,690 uncovered, including
11 probe failures. The mismatches are `unroll_foreign_procedure`,
`unroll_checked_foreign`, `label_name_group`, `label_name_number` and
`label_name_selector`. The report and raw records are in
`build\m3compose-source-all`; its manifest SHA-256 is
`bed13e3758916bb4aa6b0246017b0042c0d3d7b0da5670c9c6f202f09d278415`
and its probe SHA-256 is
`9438848564ce258c5371b6df0eb13f16bfde32d76ebfe6bf457e1e2de5f2367e`.

The graph-inclusive run over the same manifest reports 622 covered-match,
5 covered-mismatch and 4,679 uncovered. The same five IDs mismatch. Only
three first-stop categories occur, including the 11 probe failures; no
additional first-stop categories exist to fill a top-15 table.

| First stop | Instrumentation owner | Cases |
|---|---|---:|
| `Foreign_Block_Declaration` | decl | 4,623 |
| `Checking_Options` | compose | 45 |
| `Probe_Failure` | unassigned | 11 |

The graph-inclusive report and raw records are in `build\m3compose-graph-all`.
The probe SHA-256 is
`0e70a4fac59df8302a75c25553d8b83a8c6c49fca8c5dfb27797d1faa502be06`;
the manifest digest is the same as the source-only run above. Both runs use
the recorded pinned reference `dev-2026-10-nightly:84bc3fc`, SHA-256
`19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`,
Windows/AMD64 and four worker jobs. A covered result is the candidate's
complete early-error output compared to the reference, not a proof of
general parser or graph compatibility.

For check-mode arguments that the retained graph adapter cannot yet forward,
`--arguments-probe` optionally runs the command's own parse/rejection path,
without loading sources or invoking a checker. A definite argument rejection
is compared with the reference like any other complete early exit; unknown
arguments, accepted arguments and warnings remain uncovered. The probe's raw
candidate output is retained in the normal record format and its binary digest
is in the report. The upstream flag registrations are in `main.cpp` lines
684–782; flag parsing and application occur at lines 1125–1205, 1487–1523 and
1742–1802, with the vet-package prerequisite at line 2069.
Targeted run `build\m3compose-option-targets` compared all 45 previous option
stops: 31 matched and 14 remain uncovered, without probe failures.

The 11 prior probe failures have two causes. Nine assembly fixtures make
`unit_file` mark the assembly group or body opaque, leaving the unit
incomplete without a source error; the adapter now reports that retained
node as uncovered instead of a probe failure. Targeted results are in
`build\m3compose-asm-targets` (eight `Asm_Body_Region`, one `Asm_Group`).
The other two, `m3exact_complex_arithmetic` and `m3exact_imaginary`, contain
reference-accepted `1e+i` (also `j`/`k` in the latter). The number decoder
marks the magnitude invalid, while `unit_decode_leaf` suppresses the
imaginary finding but still sets `has_errors`, so there is no retained unit
and no published graph error. Those two remain probe failures pending a
reference-backed literal/exact-value correction; they must not be relabeled
as valid source rejection.

For statements nested under a foreign block, the recursive file parser now
uses the enclosing procedure context for assignment placement, rather than
the foreign declaration-scope flag. This follows the reference
`parse_simple_stmt` and `parse_foreign_block` distinction: `curr_proc` governs
simple-statement placement independently of `in_foreign_block`
(`parser.cpp` 4383–4424, 4510–4538). The two foreign/unroll regression
cases now pass the parser unit test. The distinct-candidate corpus comparison
`artifacts\corpus\20261104T095736Z-8b3c7042` still fails 0/2 because the
legacy production checker returns `thor: check pipeline failed` after parsing;
it no longer reports the incorrect file-scope syntax errors. The retained
coverage metric must not count this legacy tool failure as a match.

For labels, `parser.cpp` 4510–4629 parses the complete left expression list,
then permits one expression before `:` on an eligible attachment; only
`check_stmt.cpp` 731–738 requires the label name to be an identifier. The
file and regional parsers now retain a non-identifier expression for that
semantic obligation instead of emitting syntax errors. Focused parser tests
cover parenthesized, literal and selector expressions. The distinct-candidate
comparison `artifacts\corpus\20261104T100459Z-05a9f64a` still fails 0/3:
the legacy production checker reports a tool failure after the parser accepts
the forms. This parser fix does not claim that checker diagnostic completion.

The full integration-m retained-coverage manifest at compose commit
`68434848` contains 5,304 cases. With the new policy-option transport it
reports 0 covered-match, 0 covered-mismatch and 5,304 uncovered, including
11 tool failures. The four policy and allocator fixtures formerly stopped at
`Checking_Options`; they now reach the runtime foreign block. The new
intrinsics metadata pass-through was added after the probe was built, with
unknown metadata by default, so this measurement predates that seam.
Raw evidence is in `build\m3compose-m-coverage\report.json`; the manifest
SHA-256 is `a6e4ebd8dcc239217a9109a08b6d94e979431b89f27191631a611de2d528b1ad`
and probe SHA-256 is
`337ed585c37a78d8f038a7db68ad41839d3c35cb17a8c75d22ebfdec34722ced`.

| First stop | Instrumentation owner | Cases |
|---|---|---:|
| `Foreign_Block_Declaration` | decl | 4,617 |
| `Source_Diagnostic:PAR147` | compose | 454 |
| `Source_Diagnostic:PAR150` | compose | 49 |
| `Graph_Diagnostic` | compose | 47 |
| `Checking_Options` | compose | 45 |
| `Source_Diagnostic:PAR090` | compose | 14 |
| `Source_Diagnostic:LIT003` | compose | 13 |
| `Source_Diagnostic:PAR002` | compose | 8 |
| `Source_Diagnostic:PAR091` | compose | 7 |
| `Source_Diagnostic:PAR149` | compose | 7 |
| `Source_Diagnostic:PAR003` | compose | 5 |
| `Source_Diagnostic:PAR001` | compose | 5 |
| `Source_Diagnostic:LIT006` | compose | 4 |
| `Source_Diagnostic:LEX007` | compose | 3 |
| `Source_Diagnostic:LIT001` | compose | 3 |

After rebasing onto integration n (`bd19419a`), the complete 5,413-case
development coverage run with both probes yielded 653 covered matches, zero
covered mismatches, and 4,760 uncovered cases. First stops were
`Foreign_Block_Declaration` (4,735), `Checking_Options` (14),
`Asm_Body_Region` (8), `Asm_Group` (1), and `Probe_Failure` (2). The tool
failures remain `m3exact_complex_arithmetic` and `m3exact_imaginary`, both
involving `1e+i`; the retained-type owner confirmed literal decoding is outside
that ownership and the reproducer needs the literal owner. The 45 previously
blocked option cases now include 31 exact argument-rejection matches and 14
still-uncovered option selections. The five prior parser mismatches now reach
the foreign-block stop; this is not semantic diagnostic coverage. The complete
report and per-case raw records are in `build\m3compose-n-all`, with reference
`dev-2026-10-nightly:84bc3fc` and SHA-256
`19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`.
The manifest SHA-256 is
`d673f5aa68a48dfbf93701eb7635f222c84a8343c887c672d3bec4830e04321f`;
the graph and argument probe SHA-256 digests are
`5f34f3741ce4ef380c0e44b8db405e1710f2378e70b550999ffec466df736b42` and
`b0beeebe52eb3ecefbc986444e04077de13e895ecc13af53675c6f46d77035a1`.

The distinct production candidate built after this rebase still compares 0/5
for `unroll_foreign_procedure`, `unroll_checked_foreign`, `label_name_group`,
`label_name_number`, and `label_name_selector`: each reaches the old checker's
tool failure rather than a complete compilation or intended rejection. Raw
records are in `artifacts\corpus\20261104T101949Z-09704e6c`. No failure is
counted as a valid source rejection.

The source unit now retains the first unpublished imaginary literal failure
only when every unit literal error is of that class, parsing completed without
errors, and no literal decoder API failed. The development adapter reports
that span as an uncovered `Literal_Expression` without transferring the unit or
changing production checking. A decoder error mixed with another failure
does not receive this classification; published source errors still use the
early-error path and decoder API failures remain tool failures. This
classification does not establish a numeric value or a source rejection.

The bare and parenthesized fixtures `m3compose_imaginary_magnitude` and
`m3compose_imaginary_magnitude_wrapped` pass reference checking (2/2,
`artifacts\corpus\20261104T102952Z-6cdb15eb`). The production candidate
comparison is 0/2 because both still hit the old checker tool failure
(`artifacts\corpus\20261104T102952Z-44604660`). The 18-case development
retest in `build\m3compose-literal-targets` has no probe failures: the
two former imaginary probe failures and two new fixtures stop at
`Literal_Expression`, nine assembly cases stop at their opaque regions,
and five additional retry cases reach the foreign block. The reference's
exact imaginary magnitude behavior remains a literal/checker obligation.

The fresh 5,415-case full development run after that change produced
653 covered matches, zero covered mismatches, and 4,762 uncovered cases,
with zero tool failures. These are all the distinct first-stop categories
(the report lists up to 15):

| First stop | Instrumentation owner | Cases |
|---|---|---:|
| `Foreign_Block_Declaration` | decl | 4,735 |
| `Checking_Options` | compose | 14 |
| `Asm_Body_Region` | compose | 8 |
| `Literal_Expression` | compose | 4 |
| `Asm_Group` | compose | 1 |

The report and raw records are in `build\m3compose-literal-all4`.
The manifest SHA-256 is
`3d6cd46784cc7c6fa3c5e31bcbafae6f217ec2e50980846f0b33233b6a2e98e6`;
the graph and argument probe SHA-256 digests are
`ec0dd8cc7282a57c81cf534f074d6baa669b503ca34bdb2f20c71b5972fbbc76` and
`b0beeebe52eb3ecefbc986444e04077de13e895ecc13af53675c6f46d77035a1`.
The reference remains `dev-2026-10-nightly:84bc3fc`, SHA-256
`19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`.
The 45-option subset remains 31 matches and 14 uncovered; the five parser
cases all reach the foreign-block stop, not completed semantic diagnostics.

The reference accepts imaginary literals whose scanned magnitude has a missing
exponent, including signed and fractional forms. Its exact value keeps an
invalid component on the selected axis, which compares unequal to itself;
ordinary malformed integer tokens still report syntax errors. The literal
decoder now represents this component explicitly, and the retained exact
consumer preserves it. Only the opt-in retained path transfers such units;
the production path keeps its prior failure behavior. This supersedes the
unpublished-literal classification described above.

The four imaginary regression fixtures pass reference checking (4/4,
`artifacts\corpus\20261104T105749Z-ff1e6969`). The distinct production
comparison remains 0/4 with the previous checker tool failure
(`artifacts\corpus\20261104T105830Z-24b40a84`). The opt-in retest
(`build\m3compose-imaginary-coverage`) has zero probe failures and all four
now reach the foreign-block first stop; this is not semantic completion.

The command probe now retains authenticated nonpositive thread-count warnings
ahead of completed source findings. The development adapter also proves narrow
collection directory and duplicate failures before publishing their CLI
diagnostics; it leaves unproved filesystem and mixed-option cases uncovered.
After a failed collection option the reference treats another collection flag
as previously set. The six-case option retest in
`build\m3compose-options-coverage3` reports four exact covered matches and two
foreign-block stops, with no tool failures. The new warning/parse and repeated
collection cases pass the reference (2/2,
`artifacts\corpus\20261104T110609Z-f7287080`); the distinct production
comparison passes three of four cases and differs for the repeated collection
(`artifacts\corpus\20261104T110617Z-d5d900f7`).

The development harness authenticates the error-position environment before
applying a supported explicit style flag, and forwards that selection to the
program and census universe metadata. Unknown environment spellings and
duplicate or unsupported flags remain uncovered. Unix-style text findings
remain uncovered because the reference text renderer does not yet support that
presentation; JSON is still compared byte-for-byte. The two new Unix
diagnostic cases and the existing universe-selection case pass reference
checking (3/3, `artifacts\corpus\20261104T111735Z-1b0c1d70`); a distinct
production candidate rejects their flags (0/3,
`artifacts\corpus\20261104T111804Z-d674365a`). In the five-case retained
retest (`build\m3compose-style-coverage2`) the JSON case and the existing
thread-warning case match, the text case is explicitly uncovered, and both
universe-selection cases reach the foreign-block stop. There are no tool
failures.

Assembly expression checking now recognizes an assembly group or template
directly used as a positional call argument, including parentheses. The
reference reports illegal use before inspecting the group's members or
template instructions; their source spans and the template's no-value mode
are retained. Other placements, assembly signatures, instructions and group
declarations remain uncovered. In particular, the graph unit adapter still
stops on opaque assembly, so these expression-level results are not yet
whole-program coverage. The normalized argument and legal declaration cases,
plus three existing assembly cases, pass reference checking (5/5,
`artifacts\corpus\20261104T112727Z-97b1dd46`). The distinct production
comparison remains 0/5 (`artifacts\corpus\20261104T112725Z-b7d2939e`).

On the selected Windows amd64 target, standalone `-no-rtti` is rejected by
reference target initialization before source parsing. The harness therefore
leaves this configuration uncovered instead of treating its source findings
as authoritative. The regression passes the reference (1/1,
`artifacts\corpus\20261104T113013Z-37e757f6`); the distinct production
comparison is 0/1 (`artifacts\corpus\20261104T113012Z-fddec7ac`). The
development sample in `build\m3compose-checkpoint-sample` confirms the
rejection remains a `Checking_Options` stop, not a covered source error.

The development harness now forwards the authenticated compile-time panic
policy to both the program adapter and the census. A normal selection reports
a constant panic; `-internal-ignore-panic` suppresses the finding while the
expression remains diverging. Unknown selection remains uncovered. The
five-case reference run passes (5/5,
`artifacts\corpus\20261104T114223Z-ef8b9d63`); the distinct production
comparison is 0/5 (`artifacts\corpus\20261104T114223Z-07f7ab15`). All five
development retests reach `Foreign_Block_Declaration`, with no tool failures
(`build\m3compose-panic-coverage`); this is not semantic completion.

The development adapter now renders Unix-position source and graph findings
using `path:line:column:`, with the same excerpts and notes as default text.
Generic semantic text in this style remains explicitly unsupported, and the
adapter does not publish semantic findings. The EOF, lexical and warning
cases and their JSON/default controls pass the reference (6/6,
`artifacts\corpus\20261104T114757Z-b0716a2b`), while the distinct production
comparison passes the two default controls and rejects four Unix-flag cases
(`artifacts\corpus\20261104T114757Z-1d992e02`). All six match in the retained
probe (`build\m3compose-unix-coverage2`), with no tool failures.

The Windows amd64 no-RTTI target rejection can now be published by the
development harness when argument and root-directory checks establish its
precedence. An authenticated thread-count warning remains before it; unknown
targets, conflicting options and unproved roots stay uncovered. Both cases
pass the reference (2/2, `artifacts\corpus\20261104T115119Z-ae1984d2`) and
match in the retained probe (`build\m3compose-rtti-coverage2`), with no tool
failures. The distinct production comparison remains 0/2
(`artifacts\corpus\20261104T115119Z-367abcb9`). This supersedes the earlier
uncovered classification for the proven Windows target rejection.
