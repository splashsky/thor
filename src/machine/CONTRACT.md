# machine contract

`Section_ID`, `Symbol_ID`, and `Fixup` identify machine artifact locations.

IDs are artifact-scoped and zero is invalid. offset is a byte offset within its section; addend is signed and the encoding operation must supply an explicit relocation kind. Machine artifacts own code bytes, symbol records, and fixups. They are immutable after publication. Target instruction/ABI decisions must not leak into semantic or syntax packages.

Reachability and dead-code elimination are default, first-class compiler capabilities. Machine artifacts retain symbol references, section dependencies, relocation edges, and required entry/export/runtime roots for precise retention.

`create_text` borrows code bytes and a byte-string symbol name for the call and
returns an immutable artifact owning independent copies through the supplied
`core:mem` allocator. Code and name must be nonempty; names cannot contain NUL;
code length must fit u32 bytes and name length must be at most `max(u32)-5`
bytes. The sole symbol is at byte offset zero of section 1 and must carry the
explicit `Entry`, `Export`, `Entry_Export` (both roles), or `Dependency` retention reason. `Dependency` is
reachability from another retained symbol, not an entry or export directive.
There are no other symbols or fixups in
this artifact, so serialization retains its complete section. Allocation failure
releases partial state. `destroy_artifact` releases ownership and clears the handle;
nil is safe. Handles must not be forged, shared for independent destruction, or
used after destruction.

`text_info` returns counts and artifact-scoped IDs by value. `copy_text` and
`copy_symbol_name` require the corresponding ID and a caller-owned buffer of at
least the reported byte count; insufficient capacity leaves the buffer unchanged.
Only returned prefixes are written. Calls borrow inputs only for their duration,
perform no I/O, allocate nothing except during creation, and are deterministic;
cancellation is between calls. `core:mem` is allowed for artifact ownership.

`create_text_with_externals` additionally copies ordered, nonempty, unique
external symbol names and ordered fixups into the owned artifact. Symbol 1 is
the retained root; external symbol IDs start at 2 in input order. Each external
must be referenced by at least one fixup and must differ from the root name.
Names cannot contain NUL and each is at most `max(u32)-5` bytes. A fixup targets
section 1, an external symbol, and a four-byte zero placeholder at a byte offset
inside the code. `PC_Relative_32` denotes a signed displacement relative to the
byte immediately after that field, plus an explicit signed 32-bit addend. Fixups
must be ordered by offset and cannot overlap; at most 65,534 are accepted.
Invalid inputs fail without publishing an artifact; allocation failure releases
partial copies. The artifact owns the copies, and does not infer a target, emit
instructions, or interpret opcode bytes. `text_info` reports external and fixup
counts; `external_name_size`, `copy_symbol_name`, and zero-based `fixup_info`
copy values or names without exposing owned storage. They borrow the artifact
for the call, allocate nothing, and fail closed for invalid IDs or indices.
The caller supplies liveness/root policy for the symbol; each fixup preserves
the dependency on its external target. Calls are deterministic and cancellation
is between calls.

The optional `Win64_Stack` passed to `create_text_with_externals` describes a
single stack allocation in the function prologue for Windows AMD64 unwinding.
All-zero means no unwind record. Otherwise the stack allocation is 8 to 128
bytes inclusive, in multiples of eight; the allocation-end byte offset is
nonzero, at most the prologue length, and the prologue length is at most the
code length. The code producer must ensure these facts describe the emitted
instructions and their epilogues; machine storage does not decode instructions.
The metadata is copied by value and returned in `Text_Info`.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
