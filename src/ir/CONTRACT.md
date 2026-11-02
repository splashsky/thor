# ir contract

`Value_ID`, `Block_ID`, and `Location` identify typed intermediate values and their source locations.

Zero IDs are invalid and all IDs are module-scoped. Modules own their storage and are validated at publication and after transformations. Types, control flow, side effects, traps, and target layout must be explicit. No source syntax trees or semantic caches escape into IR. Transformations must preserve behavior, including evaluation order and diagnostic/source mapping where observable.

Reachability and dead-code elimination are default, first-class compiler capabilities. IR must make control flow, data dependencies, calls, memory effects, traps, and observable operations explicit so liveness has a testable semantic basis.

`create_i32_return` publishes an immutable owned `Module` for one C-convention,
zero-argument function whose sole block returns an explicit signed 32-bit constant.
It has exactly one value and one block, both with module-scoped ID 1, no calls,
memory effects, traps, relocations, or other declarations. Its single externally
visible symbol must be explicitly retained as `Entry`, `Export`, `Entry_Export`
(both entry and export), or `Dependency`.
`Dependency` means a caller has already established reachability from another
retained symbol; it is not itself a linker entry or export. It does not imply
runtime initialization or source-language entry
semantics. The caller must establish those obligations before constructing IR.

The nonempty symbol name is borrowed for the creation call and copied using the
supplied `core:mem` allocator; it cannot contain NUL and is at most
`max(u32)-5` bytes. The source span is copied by value, requires a nonzero file
ID and ordered byte offsets, and must refer to a source known to the caller;
this API does not borrow or validate a snapshot. Failure returns a nil handle and
releases partial allocations. `i32_return_info` returns typed values and IDs by
value; `copy_root_name` copies into a caller buffer and leaves it unchanged if too
small. `destroy_module` releases and clears the handle; nil is safe. Handles must
not be forged, independently destroyed through aliases, or used after destruction.
Only creation allocates; calls borrow inputs for their duration, are deterministic,
and permit cancellation between calls. `core:mem` is allowed for owned modules.

`create_i32_call` publishes a separate retained, zero-argument C-convention i32
function whose only body operation calls an explicitly named external,
zero-argument C-convention i32 function and returns its result. The call is an
ordered observable operation and conservatively may read or write memory, trap,
and have arbitrary external effects; it is never folded or discarded. The root
retains the explicit external dependency. The caller must establish the callee's
identity, signature, root policy, source provenance and any whole-program/runtime
obligations; this module is a function fragment, not a complete program.
Root and callee names must be distinct, nonempty, NUL-free and at most
`max(u32)-5` bytes. Their bytes and the ordered, nonzero-file source span are
copied into module-owned storage. Allocation failure releases partial state.
`i32_call_info` and `copy_callee_name` expose copied values without exposing
storage; return-only modules reject these queries, and call modules reject
`i32_return_info`. Inputs are borrowed for each call; creation alone allocates,
calls are deterministic, and cancellation is between calls.

`create_void_return` creates a distinct immutable zero-argument C-convention
function fragment whose sole block returns no value and has no calls, memory
effects or traps. It requires the same explicit root reason, source span and
symbol-name constraints as `create_i32_return`; it neither establishes runtime
startup nor source-language entry semantics. `void_return_info` returns the
entry, span, root, convention and name length by value; i32 and call queries
reject this module and the void query rejects those modules. Name ownership,
allocation, failure atomicity, determinism and cancellation match the i32 leaf.

`create_void_call` creates a distinct zero-argument C-convention void function
whose only body operation calls an explicitly named zero-argument C-convention
void function, then returns no value. The call remains an ordered dependency
with arbitrary possible effects and traps. `void_call_info` reports its entry,
span, root, convention and name sizes; `copy_callee_name` copies the dependency.
i32 and void-leaf queries reject this module, and the void-call query rejects
other modules. Caller obligations, input restrictions, ownership, failure
atomicity, determinism and cancellation match `create_i32_call`.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
