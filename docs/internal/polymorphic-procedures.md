# Polymorphic procedure syntax and checking provenance

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Keep all parameter/pattern declarations,
constraints, written bodies, source origins, and grammar obligations. Semantic
roots, specialization dependencies, checking provenance, effects, traps, and
retention reasons must precede removal and direct machine emission.

## Implemented boundary

Expression/type grammar now records '$name' patterns with optional '/type'
specialization. These nodes remain syntax in type and bound positions such as
'[$N]$T'; they do not resolve a binding or assert a semantic type. Compile-time
parameter names retain separate marker/name nodes in signature name lists.
Top-level parameter 'typeid/type' syntax has its own specialization role.
Parameter name-list lookahead and parsing retain '$' markers without introducing
name lookup, inference, constant evaluation, or a specialization cache.

Procedure constraints retain 'where' and comma-separated expressions after
results. A syntax `Procedure_Type` can carry that clause, but this is not permission
to construct a semantic procedure type. A definition retains its separately
counted token-only body region. Constraint headers stop before typed-literal
suffix braces; bare composites can start operands as detailed in `record-headers.md`.
Groups/calls/subscripts establish independent value context. Each list owns its
newline policy, even when nested in grouping. Synthetic newlines can precede
'where' and a defined brace body, while commas continue constraints across lines.

Missing/blank '$' names produce `PAR074`. Mixed plain/polymorphic names, '$' result
names, and specialized 'typeid' without polymorphic names produce `PAR075`.
Missing constraints produce `PAR076`; constrained procedure types, undefined-body
markers, and missing defined bodies produce `PAR077`. Recovery keeps written
structure and invalid name tokens without inventing names/types/conditions.
Compile-time defaults, constness, binding uniqueness, inference, specialization
compatibility, and constraint truth/type remain separate semantic obligations.

The four-allocation workspace, `2 * capacity + 8` scratch bounds, explicit input
lifetimes, exclusive scratch access, cancellation, deterministic ordering, and
failure-atomic publication contract are unchanged. Parsing/measurement allocate
nothing and use iterative frames for deep patterns and signatures. Blank-name
queries borrow the source snapshot only through the call. No public owner/API,
allocator, dependency allowance, shared mutable context, cache, or target policy
was added. Published syntax remains independent of scratch reuse/destruction.

Type directives, procedure groups, mixed unnamed-to-named list forms, opaque
directives, and other productions retain whole-selection handoff with prior errors and one counted
obligation. Nested procedure bodies in defaults and constraints remain counted
alongside the outer body. No inference, instantiation, semantic constraint checking,
typed IR, liveness transform, or compiler CLI is implemented by this milestone.

## Evidence and checking obligations

Eleven parser tests cover type/bound patterns, parameter names, typeid
specialization, complete source roles, constraints, local contexts, newline policy,
focused recovery, semantic syntax retention, prior findings, nested regions,
whole-selection handoff, output atomicity, and scratch reuse. Stress tests include
2,000 nested specializations, 2,000 compile-time parameter declarations, 2,000
constraints, and 2,048 generated streams in each value/type mode. Every published
output crosses immutable syntax validation under allocation-free parsing checks.
A driver test decodes two constraint literals and one separately parsed body
literal through raw origins into distinct caller buffers, validates exact body
source/range association, and retains values after both artifacts/source/scratch
are released. Grammar success does not establish a valid instance.

Twenty-three original corpus additions comprise six runtime cases and seventeen
intended rejections tied to structured diagnostic positions. Runtime cases cover
implicit type inference, compile-time values and name lists, explicit type
arguments, distinct-type specialization, pointer/slice/array patterns, bounds,
multi-condition constraints, accepted newlines, and unused generic declarations.
Rejections cover malformed/blank names, mixed/result names, typeid specialization
rules, constraint syntax/type/constness/truth, constant defaults/arguments,
specialization mismatches, and checking after a call.

The installed reference accepts an unused generic body with an unresolved name,
but diagnoses that name when the procedure is called. It also accepts an unused
false-constrained generic, rejects a call whose constraint is false, and rejects
syntax errors in an unused generic body. Constant parameter defaults are rejected
even without a call. Required syntax/declaration checks therefore differ from
checks that depend on instantiation. Default reachability/DCE must preserve both
obligations at their required times; neither eagerly type-checking all bodies nor
discarding all unused-template diagnostics is justified by liveness alone.

Installed-reference probes establish fixture behavior; the
[official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
provides primary grammar context. Implementation and fixtures are original.
Verification passes 18 component checks, 202 compiler tests, 23 tooling tests,
and 268 reference cases. Raw evidence stays under ignored artifacts. These are
self-test and reference results; candidate compatibility remains unmeasured.

## Next sequence

Record headers and unnamed fields are covered in `record-headers.md`.
Matrix/bit-set/bit-field syntax is covered in `specialized-types.md`.
Aggregate header tags are covered in `aggregate-tags.md`.
Procedure suffix tags are covered in `procedure-tags.md`.
Procedure parameter prefixes are covered in `parameter-prefixes.md`.
Shared signature names and prefix placement are covered in `shared-names.md`.
Local declaration attributes are covered in `local-attributes.md`.
Extend type directives, complex mixed field forms,
attributes/directives, and file/package policy before complete
parse success. Establish owned semantic values and explicit name/type/control-
flow checking with specialization provenance before typed IR and default
first-class reachability/DCE. Choose an explicit target/ABI before direct machine
encoding.
