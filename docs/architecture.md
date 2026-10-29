# Architecture and component seams

The compiler is written in Odin. Python is used only for repository tooling.
Language display identity is supplied as metadata; the toolchain manifest
is the single source of tool names, source suffixes, and command protocols.
Versions are measured from executables, never copied into source.

The driver composes this flow:

```text
source -> lexer -> parser -> syntax -> semantic -> lower -> ir
                                                        |
                                     target ----------> codegen
                                                        |
                                                     machine
                                                        |
                                                      object -> linker
```

The arrows describe data flow; the import allowlist is authoritative for code
dependencies. `diagnostic` carries structured findings, `observe` carries
optional events, and `platform` supplies injected filesystem/process services.
`identity` carries build-injected display metadata. The driver is the composition
root. No stage imports it. There is no universal utility package or global
compiler context.

`literal` is a source/lexer/diagnostic seam for exact target-independent spelling
decoding. Its caller-owned text and numeric descriptors avoid host-number rounding.
Parser input normalization owns synthesized semicolons and continuation validation
while retaining raw token origins. Neither seam evaluates types, chooses targets,
or makes semantic liveness decisions.

`syntax` owns immutable copies of normalized tokens and preorder nodes behind an
opaque tree handle. It validates storage invariants and exposes values and ordered
child/sibling handles. `parser` outlines file/declaration structure into caller
buffers; regions retain tokens for grammar validation. Storage validity, structural
findings, full grammar validation, and semantic validity are distinct obligations.
The driver retains source/raw artifacts for text, trivia, and token provenance.

Foreign declaration grammar consumes exact outline regions through the reusable
grammar workspace. Ordered import paths retain expression syntax; single paths
retain literal tokens. Library names remain optional written syntax. Foreign
blocks carry counted declaration-body regions, distinct from statement bodies.
The driver keeps grammar, literal/path policy, context, resolution, explicit ABI,
and linking/liveness obligations separate. Unused library omission cannot suppress
required path/signature checks or create guessed retention roots.
Foreign-body grammar uses explicit enclosing file/procedure placement and private
per-frame direct/conditional contexts. Ordered foreign declarations, attributes,
and every 'when' branch retain provenance; direct-item restrictions and selected
semantic checking remain distinct. Nested procedure bodies consume their own
entry and reset context. Library association stays with the driver, and syntax
does not infer executable effects or checking from apparent branch selection.

Operator expression parsing uses an explicitly allocated reusable scratch owner,
then publishes preorder syntax through caller buffers. Its grammar-region count,
source-error state, and literal/semantic validation obligations remain separate.
The driver uses leaf token origins to compose exact literal decoding into distinct
caller-owned buffers; no grammar dependency on literal value policy is needed.
Basic directive operands retain hash/name provenance and ordinary call syntax.
The parser never reads external inputs, substitutes source/caller metadata, or
evaluates compile-time assertions. Semantic composition provides explicit input
capabilities, dependencies, and checking provenance separately from runtime effects
and default liveness; ordinary, generic, selected-branch, and foreign contexts can
require different checks on the same written directive.
Call argument lists, postfix control nodes, and subscript bounds preserve source
order and provenance. Call-policy directives wrap calls and procedure literals
as ordered statement/value nodes with same-line binding and eager
attachment/conflict findings; convention and tail-call checks stay semantic.
Procedure groups retain the `proc` operator and ordered name entries with
strict comma policy; overload identity and duplicate checks stay semantic.
Declaration lists read leading identifiers as binding names once ':' appears;
constrained attribute groups parse entries and values through a dedicated entry
whose value grammar decides comma ownership. File-level `when` selections
retain ordered branches, token-only conditions, and recursively outlined file
items; selection and retention stay semantic. The driver discharges every
unit region through its grammar entry with caller-bounded worklist and pools,
failing closed on opaque remainders and exhausted buffers. Owned package
inputs assemble caller files with per-directory clauses, certain-collision
duplicates, and iterative cycle reports; lookup never touches the filesystem.
Build-tag selection evaluates measured words against injected os/arch with
per-file decisions; misplaced tags fail at outline time. Request validation
checks injected identity and target completeness with classified failures
before any checking. Per-frame grammar context isolates call newline rules and
subscript range rules; no shared mutable grammar mode crosses nested expressions.
The command's source suffix comes from build-injected toolchain configuration.
Directory discovery uses the platform capability and driver-owned source facts;
the command cannot authorize a package when discovery truncates or required
semantic checking remains incomplete.
The type entry point shares this explicit workspace and immutable publication seam.
Type constructor parameters, cast destinations, and typed assertions retain syntax
without deciding type identity, constant bounds, conversions, or target layouts.
Aggregate fields and composite elements share the iterative grammar workspace and
immutable publication seam. Local list context preserves comma/newline rules;
named fields, tags, variants, enum bases, and keyed/range elements retain source
order without imposing semantic initialization order or allocation policy.
Procedure signatures use that same workspace and ownership contract. Parameter
and result lists retain names, types, defaults, variadic markers, and raw calling
convention strings. Procedure body regions carry separate counted statement
grammar obligations alongside the parsed signature; a nonzero expression handle
cannot discharge those obligations. Convention/ABI and file policy remain explicit
validation inputs, independent of syntax storage and literal buffer ownership.
Procedure suffix tags retain written order after constraints, separately from
body artifacts. Semantic analysis establishes optional-result rules and explicit
checking-policy scope before lowering; default liveness preserves required checks,
effects, and traps independently of the written policy names.
Checking directives retain ordered hash/name/attachment wrappers for statements
and value operands. Applicability, repetition, conflicts, and enclosing grammar
constraints are explicit findings; syntax never changes a global checking mode.
Signature suffix and statement policies keep separate artifact provenance.
Semantic resolution establishes nested overrides, reference-required suppression,
selection/instantiation timing, and effects/traps before lowering or default DCE.
Parameter prefixes retain ordered entries before names or unnamed types, including
'using', without reducing syntax to aliasing/capture/ABI flags. Type directives
have separate hash/name/operand wrappers, with '#type' as a helper boundary.
Nested written policies retain their order for semantic replacement rules rather
than accumulating guessed layout flags. Semantic validation establishes each policy
and required checking timing before lowering or default liveness; metadata spelling
does not prove purity, no-capture, address-escape roots, or removal permission.
Shared-name wrappers preserve later binding metadata separately from leading
declaration prefixes and binding names. Prefix parsing returns explicit private
values; semantic policy resolution uses source placement and required checking
provenance rather than flattening all written prefixes into optimization flags.
Polymorphic signature syntax keeps compile-time names, type/bound patterns,
specialization syntax, and constraints explicit without binding or evaluation.
Semantic analysis distinguishes declaration checking from checks required at
instantiation and records specialization provenance/dependencies before default
liveness. Unused template bodies cannot be treated as universally checked or
universally exempt from checking; source syntax and required diagnostics remain.
Record headers retain parameter declarations/defaults and constraints through
that same list grammar with explicit record-specific rules. Unnamed fields keep
written types and prefixes without invented name tokens. Semantic instantiation
establishes field types, layout, checking provenance, and specialization edges;
syntax storage and default liveness cannot infer those from apparent usage.
Matrix dimensions, bit-set domains/backing types, and bit-field widths retain
distinct syntax roles. Semantic checking owns constant values, permitted types,
packing/layout, and required checking timing; no host layout enters grammar.
Omitted annotation operands remain visible obligations before instantiation,
lowering, default liveness, or emission.
Aggregate header tags retain written order, names, and expression arguments.
Grammar reports syntax constraints and warnings; semantic checking owns constant
alignment, target layout, and checking timing. Warning publication is independent
of error state, and driver warning policy remains explicit. Default liveness cannot
discard required tag findings or use layout policy to reorder initializer effects.
Statement-body entry points consume those exact regions into distinct owned
syntax artifacts. Blocks, declaration/assignment lists, exits, and defer structure
preserve scopes and written order. Consumers associate artifacts by source/range
and keep nested grammar obligations and semantic checking explicit; syntax does
not infer execution order or remove statements after exits.
Declaration attributes retain ordered groups, names, and value syntax through an
attachment wrapper. Body grammar parses their values; file outlines retain each
as a separate value region and attach ordinary value/import declarations or whole
foreign regions. The driver composes independent expression artifacts by source
and full-stream range, preserving nested obligations. Metadata and bindings remain
distinct. Constraint commas retain whole parenthesized attribute-group obligations;
structural scanning cannot turn them into guessed attribute entries. Owned
artifacts and allocation-free calls keep those obligations explicit;
semantic policy and duplicate-checking order require explicit provenance before
lowering or default liveness. Attribute spelling never establishes retention,
purity, exports, check suppression, or removal permission by itself.
Conditional headers use frame-local brace context while groups/calls/subscripts
establish their own expression context. Initializers, conditions, braced or 'do'
bodies, and every written alternative retain explicit roles. Semantic analysis
determines runtime branch scopes and selected 'when' declaration visibility;
syntax storage and default DCE cannot select branches or erase required checking.
Loop headers retain initializer, condition, post, binding, and iteration input
roles. Per-frame membership context distinguishes iteration from grouped value
expressions. Semantic analysis establishes scopes, checking obligations, numeric
bound and collection evaluation, and defer/continue/post/break edges before
lowering or default liveness; written node order is not an effect schedule.
Switch syntax keeps value/type headers, case values/defaults, and unbraced case
bodies distinct. Recovery completes nested grammar frames at case boundaries;
semantic analysis establishes binding scopes, coverage, required case checking,
evaluation, and fallthrough/defer/loop edges before branch selection or default DCE.
Control directives retain partial-switch, reverse-iteration, and partial-literal
roles through ordered wrappers, including explicit label nesting. Semantic policy
establishes coverage/return completion, collection capability, omitted literal
values, checking timing, iteration/input effects, and defer order before lowering
or default liveness. Written 'partial' does not prove exhaustive control flow or
waive unrelated initialization constraints.
Unroll iteration has distinct argument/binding/input/body syntax. Grammar performs
no expansion or compile-time bound evaluation; semantic checking establishes amount,
collection capability, branch applicability, specialization, and required checking
before lowering. Empty iteration cannot alone justify skipping body validation.
Input evaluation and per-iteration effects/defer scopes remain explicit for default DCE.
Labels retain separate declaration and whole-construct attachment nodes, with
independent branch-name provenance. Syntax creates no name table or target edges;
semantic analysis resolves namespaces, scope/procedure boundaries, applicability,
and deferred effects before lowering and default reachability transformation.

## Boundary discipline

Each package's `CONTRACT.md` identifies its public surface and its producer /
consumer obligations. `config/architecture.json` is a reviewed directed acyclic
graph. `python tools/architecture.py` scans all component source files, rejects
undeclared imports and import forms it cannot validate, and detects cycles.
External imports are separately allowlisted by component with exact paths.
Test-only external imports have a separate `test_imports` allowlist and apply
only to files ending in the configured source suffix preceded by `_test`.
Compiler checking verifies declarations in every component, even if no other
package imports them. Policy tooling checks structure; ownership and semantic
contracts also require review and focused tests.

Component tests live beside their implementation and run through the configured
test protocol as part of `python tools/check.py`. They use documented component
APIs and preserve the same dependency graph. Generated test binaries stay under
`build/tests/`; raw process evidence goes to `artifacts/checks/`.

The contract declarations define vocabulary without committing stage
algorithms or a universal result/allocator abstraction. Add a procedure at its
owning seam when its semantics can be specified and tested. Public means a
declaration explicitly listed in the contract; implementation declarations use
`@(private="package")`.

Inputs are immutable for a call. Persistent values have an explicit owning
session or artifact. IDs are scoped to their owning artifact, and zero is invalid
where documented. Transfer ownership explicitly; never use an unannotated slice
to mean both borrowed and owned memory. No pointers into reallocatable storage
cross a package boundary. Cleanup is deterministic on all failure paths.

Target policy includes architecture, operating system, object format, endianness,
pointer width, alignment, ABI, and runtime/library requirements. Host behavior is
not a target default. Instruction selection, register allocation, encodings,
fixups, and relocations live in backend packages. The compiler emits machine
bytes directly; assembly text and third-party compiler backends are not pipeline
stages. External linking is an adapter with an explicit input/output contract.

## Changes to a seam

Reachability and dead-code elimination are default, first-class capabilities in
all normal build modes. Semantic symbols, IR values/blocks, machine symbols,
sections, and relocations expose explicit dependency edges. The driver provides
entry, export, runtime, initialization/finalization, foreign-interface, reflection,
and address-escape roots under target policy. Compute deterministic fixed points;
retain unknown effects conservatively. Removal preserves reference-required
checking, compile-time evaluation, observable effects, and traps. The compiler
owns this capability even when the linker also collects unused sections.

Keep analysis, transformation, and explanations at separate seams. A liveness
result identifies its artifact and roots; a transform validates it before use.
Observations explain retention/removal without becoming semantic dependencies.
See `docs/internal/reachability.md` for the implementation plan and milestones.

Document the invariant and caller impact, update the allowlist only if needed,
migrate all callers, and include tests at both sides. Explain why the dependency
belongs there. Do not work around a boundary with relative paths, filesystem
reads, raw pointers, duplicated representations, or process invocations.

Language behavior is checked before performance is measured. Performance reports
record input digest, build metadata, target, environment, warmup policy, sample
distribution, and correctness results. Observability has a separately injected
sink and cannot change diagnostics, generated bytes, or execution semantics.
