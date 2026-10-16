# Type directives and layout-policy provenance

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Preserve required constructor checks,
instantiation and branch-selection provenance, initializer effects, storage
behavior, traps, roots, dependencies, and address escapes before removing work.

## Implemented boundary

Expression and type entries recognize '#type', '#simd', '#soa', '#row_major',
'#column_major', and '#sparse'. Each wrapper preserves its hash operator, name,
and operand in source order. '#type' produces `Helper_Type`; the remaining forms
produce `Type_Directive`. Repeated and nested directives remain written wrappers,
not resolved flags. A helper boundary is not transparent to constructor checks.

Private iterative phases reuse the existing workspace, four explicit allocations,
sizing limits, exclusive access, cancellation, and failure-atomic publication.
Parsing and measurement allocate nothing. Source bytes are borrowed only during
the call; immutable artifacts own copied nodes/tokens and retain raw origins.
No owner, dependency allowance, public API, target default, or mutable policy was
added. Parameter-prefix classification shares the private directive vocabulary.

Constructor checking unwraps parentheses and ordinary type-directive wrappers.
'#simd' and '#sparse' accept array or slice grammar. '#soa' additionally accepts
dynamic arrays, fixed-capacity dynamic arrays, and pointers. Matrix-order forms
require matrix grammar. Named aliases cannot replace those written constructors.
`PAR120` explains mismatches at the operand. '#type' itself does not prove that
its operand denotes a type; semantic analysis owns that question.

The operand enters annotation context. Outer grouping can allow a newline directly
after the directive name; the nested annotation resets element and nested-prefix
newline permissions. Fresh operand parentheses establish their own context.
Ordinary type wrappers can serve as composite-literal types; helper types do not
acquire that suffix. Union/list operands delegate hashes to type grammar while
bit-field hash ambiguity retains its whole-selection obligation.

Leading parameter prefixes stay separate from directive operands, including
unnamed parameter types and result types. Mixed later shared-name/type forms
retain their existing explicit handoff. Unknown directives or opaque child grammar
discard provisional findings and return a counted whole-selection region while
preserving prior source errors. Earlier handoff tests now use an opaque child
under the recognized type directive; dedicated tests exercise successful grammar.

## Evidence and semantic obligations

Eight parser tests cover child roles, all six spellings, wrapper order, helper
boundaries, constructor errors, local newlines, composite suffixes, signatures,
records/unions, semantic obligations, handoffs, exact capacities, prior errors,
and workspace reuse. Panic-allocator calls parse 2,000 nested ordinary wrappers,
2,000 helper wrappers, and 1,024 generated streams in both entry contexts. Every
published result crosses immutable syntax storage validation.

Two driver tests retain independent signature and nested body artifacts, authentic
origins, and literal digits after source/tree/scratch cleanup. Directive wrappers
and parameter prefixes retain distinct roles. Malformed numeric bounds produce
independent literal findings even when grammar succeeds.

Forty-five original reference cases comprise eighteen accepted checks, four
exact-output runtime cases, and twenty-three intended rejections. Negative
expectations bind message fragments to severity and LF byte/line/column position
on the same diagnostic; full streams remain strict comparison inputs. Runtime
cases exercise SIMD arithmetic, SoA initializer order, matrix storage order, and
sparse enum-indexed values. No upstream code or fixtures were copied.

Local probes and the
[official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
establish constructor and newline context. Slice tags, fixed-capacity SoA,
pointer applicability, element types, dimensions, and enumerated domains still
require semantic validation. Nested policies can overwrite inner policy: an
outer SoA wrapper over SIMD syntax differs from the reverse order. Matrix-order
directives similarly retain written replacement order. Do not accumulate flags
or choose layout during parsing.

The reference rejects constructor mismatches inside unused generic bodies and
inactive branches. A generic SIMD element type can remain unchecked until the
procedure is instantiated. Default liveness must preserve this distinction;
neither checking every unused generic element nor skipping eager constructor
errors is reference compliant. Runtime output alone does not prove emitted dead
work was removed.

Verification passes 18 component packages, 310 compiler tests, 25 tooling tests,
and 604 reference cases. Raw evidence remains in ignored artifacts. Candidate
compatibility remains unmeasured; this milestone supplies no compiler CLI,
semantic checker, reachability implementation, or machine emitter.

## Next sequence

Basic query/assertion/input operands are covered in `basic-directives.md`.
Expand expression/statement policy directives, file declaration grammar, and
complex mixed fields before complete compilation-unit authorization. Establish
owned semantic values and checking provenance, typed IR with default first-class
reachability/DCE, and an explicit target/ABI before direct machine encoding.
