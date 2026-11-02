# codegen contract

`Result` identifies the primary code section of an emitted machine artifact.

Input is validated typed IR plus explicit target/calling-convention data. Output is an owned machine artifact; a successful result has a nonzero text section. This component selects and directly encodes instructions and manages registers/fixups. No assembly text or external compiler process. Every instruction encoding and ABI seam requires independent byte/layout tests and executable differential regressions.

Reachability and dead-code elimination are default, first-class compiler capabilities. Code generation consumes explicitly validated liveness results and preserves all required effects, ABI entry points, exported addresses, and runtime obligations.

`emit_i32_return` borrows the rooted single-function `ir.Module` for the call
and emits its signed i32 return value directly as an AMD64 C-convention function.
It accepts only an explicit Windows, AMD64, `msvc`, little-endian 64-bit COFF
target description. The generated function has no arguments, calls, stack use,
relocations, or effects other than returning its value; all retention reasons
are preserved in the resulting machine artifact. The instruction sequence writes
the 32-bit result to EAX and returns. This does not supply runtime startup or prove
that a source-language entry point can use this ABI.

Creation uses the supplied `core:mem` allocator for scratch and the independently
owned machine output. Invalid allocator, target, module, size, and allocation
failures return a nil artifact and no result; partial state is released. The
caller owns the machine artifact and destroys it through `machine`. Calls retain
no IR input, perform no I/O, are deterministic, and permit cancellation between
calls. `core:mem` is allowed for scratch and artifact construction.

`emit_i32_call` consumes the rooted `ir.create_i32_call` fragment for the same
explicit Windows AMD64 MSVC target. It directly emits a C-convention call,
reserving 32 bytes of shadow space and maintaining 16-byte call-site alignment,
then returns the callee's i32 result. Its external dependency is represented by
a PC-relative fixup, and its 40-byte stack allocation has Win64 unwind metadata.
It preserves the call and its potentially arbitrary effects and traps; it does
not replace the call with a constant or infer whole-program roots. It has the
same ownership, allocation, failure, determinism and cancellation rules as
`emit_i32_return`.

`emit_void_return` consumes a void-return IR fragment for the same explicit
Windows AMD64 MSVC target. It emits a single near return instruction without
register writes or flag changes beyond its architectural stack-pointer update
and return-address read; there is no stack allocation, external reference or
stack-unwind record. The supplied root reason is retained. It has the same
ownership, allocation, failure, determinism and cancellation rules as
`emit_i32_return` and does not establish source-language entry or startup ABI.

`emit_void_call` consumes the distinct void-call IR form for the same target.
It uses the same direct-call encoding, shadow space, alignment, external fixup
and Win64 unwind metadata as `emit_i32_call`, preserving the callee's possible
effects and traps while returning no value. Ownership, failure, allocation,
determinism and cancellation match `emit_i32_call`.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
