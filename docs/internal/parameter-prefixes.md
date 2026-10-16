# Parameter prefixes and semantic policy boundaries

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Preserve written prefixes, required
checking and instantiation provenance, effects, traps, ABI obligations, and address
escapes. Prefix spelling alone cannot prove purity, no-capture, or removal safety.

## Implemented boundary

Signature declarations now retain ordered `Parameter_Prefix_List` entries before
names or unnamed types. A `Parameter_Prefix` contains either 'using' alone or '#'
and a written name. Names and hashes retain authentic source spans and raw origins.
The grammar recognizes no-alias, no-capture, C variadic, constant-argument,
integer-conversion, subtype, by-pointer, and no-broadcast spellings. It does not
reduce entries to semantic flags or supply target/ABI defaults.

The subtype spelling is rejected on signature declarations. Result and record
parameter declarations reject leading hash prefixes; existing 'using' result/record/single-name rules
remain. Leading hash prefixes can apply to multiple names in one declaration.
`PAR099` through `PAR102` distinguish missing identifiers, unknown names, invalid
list permission, and repetitions. Repetition and permission findings are bounded
per kind/list while all written entries survive recovery. The existing 'using'
restriction codes remain stable; file feature policy is still a driver obligation.

Synthetic newlines after prefixes are allowed independently of outer grouping.
Declaration separators, default expressions, and type grammar retain their own
contexts. Recognized type directives enter type grammar, including after a
recognized prefix; see `type-directives.md`. Opaque operands and mixed later-name/
type forms retain whole-selection obligations. Later shared-name prefixes are
covered in `shared-names.md`.
Complex mixed named/unnamed forms remain explicit grammar obligations.
No provisional prefix finding survives whole-selection handoff; prior errors do.
Old handoff regressions now contain actual opaque type/default directives.

The same iterative workspace retains four explicit allocations, bounded scratch,
immutable call-only inputs, no retained source views, allocation-free measurement/
publication, atomic buffer failures, and deterministic recovery. No public API,
owner, component dependency, cache, mutable context, or target default was added.
Nested procedure bodies retain independent counted statement-grammar regions.

'using' in a signature is now an entry in the ordered prefix list, including when
it is the only prefix. Plain structure-field 'using' keeps its existing layout.
The syntax/parser/driver contracts and consumers change together. A composition
test queries nested callback prefixes through raw origins and consumes a body into
a separate immutable tree associated by source/span/full-stream range. Default
and body digits occupy independent caller buffers after every artifact is released.

## Evidence and checking timing

Nine parser tests cover ordered layouts, all recognized families, combining
'using' and hash prefixes, shared/unnamed parameters, local newlines, invalid names/
permissions/repetitions, prior errors, whole-selection handoff, atomic capacities,
and workspace reuse. Stress coverage includes 2,000 nested prefixed procedure types,
2,000 repeated allowed/disallowed prefixes, and 2,048 generated streams in both
entry contexts. The shared fixture uses a panic allocator during measure/parse and
validates every published output through immutable syntax storage.

Thirty-four original corpus additions comprise five exact-output runtime cases,
seven successful checks, and twenty-two intended rejections. They cover pointer
effects through direct/indirect calls, constant arguments, integer conversions,
by-pointer parameters, no-broadcast arrays, foreign C variadics, enabled 'using',
types/newlines, prefix permissions, immutability, and semantic checking provenance.
Rejections bind an intended diagnostic to exact LF byte offset, line/column, and
severity; full streams still participate in future differential comparisons.

The reference rejects no-alias on an integer or slice parameter and on an unused
generic '$T' parameter. That same invalid declaration nested inside an unused
generic body is accepted, then rejected when instantiated. A constant-argument
parameter with a written default is accepted when unused but rejected when a call
omits the argument in the selected reference. Explicit constant arguments work.
No-capture is recognized syntactically but reserved by the selected reference's
semantic checker. The corpus identifies that diagnostic without embedding its
implementation-status wording in executable code or fixture expectations.

By-pointer parameters remain immutable. No-broadcast rejects scalar-to-array
argument broadcasting; any-int still rejects noninteger parameters/arguments.
C variadic eligibility and convention are separate checks. These facts must be
established in owned semantic values before lowering or default liveness, rather
than guessed from tags. Runtime tests preserve call effects but do not prove ABI
encoding, alias optimization safety, escape analysis, or emitted-code removal.

Local system-compiler probes and the
[official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
provide grammar context. No upstream implementation or fixtures were copied.
Verification passes 18 component checks, 255 compiler tests, 25 tooling tests,
and 402 reference cases. Evidence stays under ignored artifacts. Candidate
compatibility remains unmeasured; no compiler CLI, semantic checker, or emitter is
supplied by this milestone.

## Next sequence

Shared signature names and prefix placement are covered in `shared-names.md`.
Local declaration attributes are covered in `local-attributes.md`.
Extend attribute/directive attachment and complex mixed field/type forms,
then file/package policy before complete parse success. Establish owned semantic
values, explicit name/type/policy resolution, specialization provenance, typed IR
with default first-class reachability/DCE, and explicit target/ABI input before
direct encoding. Keep required checking, liveness, and observations independent.
