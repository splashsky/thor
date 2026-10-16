# Record headers and unnamed fields

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Retain parameter declarations/defaults,
constraints, written field types, raw origins, nested grammar obligations, and
initializer effects. Semantic checking provenance, specialization dependencies,
layout, roots, effects/traps, and retention reasons must precede removal.

## Implemented boundary

Struct/union headers now retain optional record parameter lists and 'where'
constraints before field/variant bodies. They share private signature-list
machinery with explicit record context: plain and '$' parameter names, typeid
specializations, multiple names, and typed/inferred defaults remain distinct
syntax. Whole-list name-style checks differ from procedure parameters. Empty or
wholly unnamed record parameters produce `PAR078`; mixed styles, 'using', and
variadics produce `PAR079`. Existing name/list/default/tag findings remain.
Plain record names can carry specialized 'typeid' without a procedure-only error.

Unnamed struct fields retain type children and any written prefix, without
inventing blank names or ':' tokens. Initial identifier lists ending in ':' are
named declarations. Missing colons after named declarations produce `PAR080`;
unnamed tags produce `PAR081`. An unnamed 'using' field must be the sole field.
Recovery advances after a type fails without consuming input, or stops at a
delimiter. A minimized 'struct{+}' regression guards against empty-field loops.
Complex type-to-name lists still hand off the entire selection.

Constraints own their newline and header context. Typed literal suffixes cannot
consume the following aggregate body, while bare composite operands can begin a
constraint. The same distinction now applies to procedure constraints, supported
by reference probes of unused templates. Groups/calls/subscripts retain their
independent value context. Top-level membership remains a header boundary.
Default and constraint procedure literals expose counted body regions. Generic
syntax never resolves names, evaluates defaults/constraints, instantiates fields,
selects a layout, or establishes semantic validity.

The same four-allocation workspace, `2 * capacity + 8` scratch limits, exclusive
access, immutable input borrows, call-only snapshot access, iterative grammar,
allocation-free measurement/parsing, deterministic findings, cancellation, and
failure-atomic publication remain. No public owner, procedure, dependency,
allocator, global context, cache, or target policy was added. Immutable artifacts
survive workspace reuse/destruction. Composite suffixes attach the complete type
once without sharing header children across separate parents.

Type directives and complex mixed field
forms retain explicit whole-selection grammar obligations. No semantic instance
cache, typed IR, liveness transform, machine emitter, or compiler CLI is supplied
by this milestone.

## Evidence and checking obligations

Ten parser tests cover ordered header roles, plain and '$' names, defaults,
specialization, unnamed fields without invented names, local newline/brace context,
focused recovery, nested bodies, prior errors, grammar handoff, atomic output
capacities, workspace reuse, and semantic syntax retention. Stress checks use
2,000 nested parameterized records, 2,000 parameters, 2,000 unnamed fields, 2,000
constraints, and 2,048 generated streams in both expression/type modes. Outputs
cross immutable syntax validation under allocation-free parsing. A driver test
decodes default/constraint numbers and an embedded-NUL field tag through raw
origins into independent caller buffers that survive all source/syntax cleanup.

Twenty-two original corpus additions contain six runtime cases and sixteen
rejections bound to structured diagnostic positions. They cover type and constant
arguments, multiple-name declarations, inferred/typed defaults, distinct-type
specialization, unions, constraints/newlines, unused templates, unnamed fields,
initializer effects, malformed names/lists/tags, and invalid instance arguments.
The unnamed-field fixture executes both initializer calls in source order.

The installed reference accepts unused records with unresolved field types and
false constraints, but diagnoses them when instantiated. It rejects syntax errors
in an unused record field and nonconstant parameter defaults even without an
instance. It also accepts bare composite constraints in unused templates. Thus
declaration/default checking and instantiated field/constraint checking have
different obligations; default reachability/DCE cannot decide checking from
usage alone or discard initializer calls because fields lack written names.

Installed-reference probes establish fixture behavior; the
[official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
provides primary grammar context. Implementation and fixtures are original.
Verification passes 18 component checks, 213 compiler tests, 23 tooling tests,
and 290 reference cases. Raw evidence remains under ignored artifacts. Candidate
compatibility remains unmeasured; these are self-test and reference results.

## Next sequence

Matrix/bit-set/bit-field syntax is covered in `specialized-types.md`.
Aggregate header tags are covered in `aggregate-tags.md`.
Procedure suffix tags are covered in `procedure-tags.md`.
Procedure parameter prefixes are covered in `parameter-prefixes.md`.
Shared signature names and prefix placement are covered in `shared-names.md`.
Local declaration attributes are covered in `local-attributes.md`.
Extend file attributes/directives, and
file/package policy before complete parse success. Resolve complex mixed field
forms with explicit source roles and recovery. Establish owned semantic values
and name/type/control-flow checking with specialization provenance before typed
IR and default first-class reachability/DCE. Choose an explicit target/ABI before
direct machine encoding.
