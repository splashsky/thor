# object contract

`Format` identifies a configured object-format policy; `Artifact` owns serialized object bytes.

Format zero is invalid. bytes are owned by the object artifact and transferred explicitly to the driver; consumers may not mutate published bytes. The object writer consumes an immutable machine artifact and explicit target policy. It checks section bounds, symbol indices, relocation widths, overflow, and alignment. It does not emit instructions, access files, or invoke linkers.

Reachability and dead-code elimination are default, first-class compiler capabilities. Object emission preserves retained symbol identities, section dependencies, relocations, and externally visible roots; linker garbage collection is an additional check, not the compiler's only liveness mechanism.

`create_coff` consumes an immutable `machine` text artifact and an explicit
Windows AMD64, 64-bit little-endian COFF target description with a nonempty ABI.
It copies the complete section and its explicit retention reason (including a
combined entry and export reason) into an
owned artifact. The output has one 16-byte-aligned executable text section, one
defined external function symbol at offset zero, and a zero timestamp. It also
serializes the machine artifact's undefined external symbols and ordered
`PC_Relative_32` fixups as AMD64 `REL32` relocations. The signed addend is written
into the relocation field; symbol table indices, sizes, and offsets are checked.
This retains each explicit dependency but does not choose roots or emit calls.
For `Win64_Stack` metadata it also emits `.xdata` and `.pdata` sections with
AMD64 image-relative relocations for the function range and unwind record,
using the small-stack-allocation unwind code. Invalid metadata fails closed;
the producer remains responsible for matching instructions and metadata.
`Dependency` denotes a function retained by a compiler-owned edge, not an export.
An external COFF symbol alone is not a PE export or a linker retention directive:
the linker's separately supplied entry/export policy must retain the symbol.
Names of at most eight bytes are inline; longer names use the COFF string table.
Section, symbol-table, string-table and file sizes are checked before allocation
and must fit u32 byte offsets and host `int`. Input errors, unsupported target
descriptions, size overflow, and allocation failures return distinct errors and
release partial output. No instruction bytes are interpreted or generated here.

`artifact_info` returns format and size by value. `copy_bytes` copies the owned
bytes into a caller buffer; insufficient capacity leaves it unchanged.
`root_info` returns the sole retained root reason and symbol-name length in
bytes. `copy_root_name` copies that symbol's exact bytes, without a terminator,
into a caller buffer; insufficient capacity leaves it unchanged. The reason and
name remain available after the input machine artifact is destroyed and must be
carried alongside serialized bytes to select the linker's entry/export policy.
They are object-artifact metadata, not directives embedded in the COFF bytes.
`destroy_artifact` releases and clears the handle, with nil safe. Inputs are
borrowed only for each call; creation owns its output independently of the
machine artifact. All calls are deterministic, cancellation is between calls,
and only creation allocates. `core:mem` is allowed for object ownership.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
