# Matrix, bit-set, and bit-field syntax

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Retain dimensions, domain ranges,
backing/element types, field widths/tags, initializer effects, raw origins, and
checking provenance. Semantic roots, specialization dependencies, effects/traps,
layout obligations, and retention reasons must precede removal and emission.

## Implemented boundary

The iterative grammar workspace now records matrix dimensions and element types,
bit-set domains with optional backing types, and bit-field backing types plus
named typed fields, explicit widths, and tags. Five syntax kinds distinguish
matrix/bit-set/bit-field types, bit-field declarations, and width wrappers. Matrix
and bit-set headers use bracketed parameter nodes. Written punctuation and child
order distinguish roles even when an annotation operand is absent.

`PAR082` reports missing matrix commas; `PAR083` reports non-explicit bit-set
backing separators; `PAR084` reports missing/multiple bit-field names; `PAR085`
reports missing ':'/'|'. Shared type/operand/bracket/list/body findings apply.
Invalid field starts advance while preserving tokens, including malformed width
ranges. Outputs cross immutable storage validation under recovery. No unknown
name, dimension, width, backing value, or target layout is resolved by parsing.

Matrix parameters and bit-set backing types inherit enclosing newline context;
unlike array value bounds, their default context does not permit newlines before
parameter separators/closers. Groups establish local context. Bit-set ranges are
enabled only in the domain frame. Bit-field backing/field types and widths own
their context; widths exclude ungrouped ranges and typed-literal suffixes. A body
can follow a synthetic newline. Field lists retain comma/final-newline rules even
inside an outer group. Matrix/bit-set types can precede composite literals; direct
bit-field type syntax cannot, even in grouping. Named bit-field literals remain
ordinary identifier-based composite syntax.

Type annotations can retain omitted matrix dimensions and bit-field widths for
later validation. Value-context spellings report missing operands. This is an
explicit grammar context distinction, independent of liveness or generic lookup.
Bit-width arithmetic and bitwise expressions remain syntax; grouping/constness/
size/type restrictions require semantic validation. No default dimension, backing
storage, field width, or packing choice is invented.

Ownership, immutable source/token borrows, exclusive workspace use, cancellation,
four explicit allocations, `2 * capacity + 8` scratch bounds, deterministic
publication, and failure atomicity remain unchanged. Measurement/parsing allocate
nothing. New private phases compose with shared type and aggregate list machinery;
there is no new public owner/procedure, dependency, callback, global mutable
context, cache, or target policy. Nested procedures still contribute counted body
regions. Opaque type directives/mixed lists retain whole-selection handoff with prior errors.

## Evidence and checking obligations

Ten parser tests cover ordered dimension/domain/backing/width roles, literal
binding, local newline/range/brace rules, annotation omissions, focused recovery,
semantic syntax retention, prior findings, nested body regions, whole-selection
handoff, atomic capacities, and immutable ownership after workspace reuse. Stress
checks use 2,000 nested matrices, 2,000 nested bit-set backing types, 2,000 nested
bit-field field types, 2,000 bit-field declarations, and 2,048 generated streams in
both expression/type modes. A driver test decodes five numeric leaves and an
embedded-NUL tag into independent caller buffers through authentic raw origins;
the values survive artifact/workspace/source cleanup.

Twenty-five original corpus additions comprise six runtime cases and nineteen
rejections bound to structured diagnostic positions. They cover matrix arithmetic
and indexing, initializer call order, enum/range set operations, field reads and
updates, tags/newlines, template inference, and intended syntax/type/value failures.
The matrix fixture executes initializer calls in written order. Ordinary invalid
matrix counts/element types, bit-set ranges/storage bounds, and field widths are
diagnosed even when their declared type is unused.

Unused generic record fields can retain invalid specialized types, unresolved
names, omitted matrix dimensions, and omitted bit-field widths without immediate
rejection. Instantiating an omitted-column record diagnoses its missing count.
A missing comma inside an unused generic field is still a required syntax error.
Thus default reachability/DCE cannot derive checking policy from apparent use or
turn annotation omissions into eager syntax rejection. Preserve both declaration
checks and instantiated validation with source/specialization provenance.

Installed-reference probes establish fixture behavior; the
[official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
provides primary grammar context. Implementation and fixtures are original.
Verification passes 18 component checks, 224 compiler tests, 23 tooling tests,
and 315 reference cases. Raw evidence remains under ignored artifacts. These are
self-test and reference results; candidate compatibility remains unmeasured.

## Next sequence

Aggregate header tags are covered in `aggregate-tags.md`.
Procedure suffix tags are covered in `procedure-tags.md`.
Procedure parameter prefixes are covered in `parameter-prefixes.md`.
Shared signature names and prefix placement are covered in `shared-names.md`.
Local declaration attributes are covered in `local-attributes.md`.
Extend file attributes/directives, complex mixed field forms, and
file/package policy before complete parse success. Establish owned semantic
values and explicit name/type/control-flow checking with specialization provenance
before typed IR and default first-class reachability/DCE. Choose and document an
explicit target/ABI before direct machine encoding.
