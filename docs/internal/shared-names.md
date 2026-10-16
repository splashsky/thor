# Shared signature names and prefix placement

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Preserve prefix placement, required
diagnostics and instantiation provenance, effects/traps, and address escapes.
Written metadata cannot authorize aliasing, no-capture, purity, or removal policy.

## Implemented boundary

The first named declaration in parameter, result, and record-parameter lists now
retains prefixes before later shared names. Declaration-leading prefixes keep
their original child position. A later binding uses `Prefixed_Name`, containing
its own `Parameter_Prefix_List` followed by the plain or polymorphic binding.
Ordinary names keep their original layout. Commas, prefix metadata, binding names,
raw origins, and source order remain distinct; no name or policy flag is invented.

Prefix blocks use independent repetition sets. Leading declaration permissions
still apply, while known prefixes on later names in the first shared group do not
receive declaration-level permission checks. The reference accepts later no-alias
on an integer binding, no-capture, subtype, and 'using' without giving those later
prefixes their ordinary declaration effects. Semantic checking must resolve this
placement explicitly. The grammar does not strip source or establish alias facts.

Later-name prefixes in subsequent declarations receive `PAR104`, with guidance to
move the prefix before the first name or use a separate declaration. `PAR103`
reports an absent binding after a prefix. Unknown/duplicate prefixes, polymorphic
name mixing, and trailing name commas retain existing diagnostics. Recovery keeps
wrappers and can omit an absent binding. Defaults, variadics, results, typeid
specialization, and record name-style rules remain independent constraints.

An unnamed 'using' parameter now receives `PAR035` when its list has other entries,
matching the reference's whole-list restriction. Its file feature policy remains
separate. Complex non-name/type mixtures and opaque type/default directives still
retain whole-selection obligations with prior errors and no provisional findings.

Private prefix parsing now returns explicit list/kind values rather than changing
declaration state. The shared iterative workspace keeps four explicit allocations,
bounded scratch, call-only immutable source/token borrows, allocation-free parsing,
atomic capacities, deterministic recovery, and independent owned output. No public
API, component dependency, mutable context, semantic cache, or target default was
added. Nested procedure-body regions remain separately counted.

The driver composition test now distinguishes later binding metadata from the
binding through public tree queries and authentic raw origins. Separate body
artifacts retain source/span/full-stream association. Prefix metadata is not
transferred through hidden parser state; decoded default/body digits retain caller
storage after artifacts, scratch, and source are released.

## Evidence and semantic obligations

Eight parser tests cover wrapper roles, ordinary/polymorphic/record/result names,
prefix scope, local newlines, missing/recovered children, later declaration rules,
unnamed 'using', prior errors, opaque handoffs, atomic buffers, and workspace reuse.
Stress cases use 2,000 shared prefixed names, 2,000 nested signatures, and 2,048
generated streams in both entry contexts. The fixture uses a panic allocator for
measurement/publication and validates every output through immutable syntax storage.

Twenty-four original corpus cases comprise six exact-output runtime programs,
six successful checks, and twelve intended rejections. They distinguish leading
constant-argument requirements from ignored later prefixes, preserve call effects,
exercise record/result/using forms, and bind rejection meaning, position, and
severity. Original raw streams still participate in differential comparison.

An invalid leading no-alias declaration nested in an unused generic body is
accepted, then rejected upon instantiation. Ordinary leading declarations remain
checked even if unused. Later prefix spelling must not suppress those checks or
permit removing calls. The runtime cases demonstrate the selected reference's
effects and applicability, not alias optimizations, ABI encoding, escape analysis,
or emitted-code DCE. Those remain semantic/lowering/backend obligations.

Local probes and the
[official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
provide grammar evidence. No upstream code or fixtures were copied. Verification
passes 18 component checks, 263 compiler tests, 25 tooling tests, and 426 reference
cases. Evidence stays under ignored artifacts. Candidate compatibility remains
unmeasured; no compiler CLI, semantic checker, or emitter is supplied here.

## Next sequence

Local declaration attributes are covered in `local-attributes.md`.
Extend file attributes/directives, complex mixed field/type forms, and file/package
policy before complete parse success. Establish owned semantic values with explicit
prefix applicability, name/type checking, specialization provenance, typed IR with
default first-class reachability/DCE, and explicit target/ABI input before direct
encoding. Keep checking, transformation, and observations independent.
