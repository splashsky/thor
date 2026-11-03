# target contract

`Byte_Order`, `Description`, `Layout`, `Basic_Layouts`, `Basic_Kind`, and
`Extent` describe explicit target properties. `windows_amd64` returns the
configured Windows amd64/MSVC/COFF table, without consulting the host.
`valid_description` accepts exactly that complete table and rejects unknown,
incomplete, or inconsistent descriptions. The driver validates before use.

Every `Extent.size` and `Extent.align`, and each `Layout` metric, is in bytes.
An extent has positive size and power-of-two alignment. `word_size` is the
architecture's machine word in bytes; `pointer_size` and `int_size` are the
pointer and language `int`/`uint` sizes. `pointer_bits` is in bits and equals
eight times `pointer_size`. `max_align` is the reference's scalar-alignment
cap, not a limit on explicit aggregate alignment; `max_simd_align` is the
alignment cap used for SIMD vectors. For the configured target these are 16
and 512 bytes respectively. `basic_layout` returns a basic kind's size and
alignment from the supplied table without revalidating it; `.Invalid` and
out-of-range values return `{0, 0}`.
Signedness and byte-order variants share the corresponding width's extent,
as do equivalent string/pointer kinds. `Basic_Kind` covers typed source
language basic kinds, including `byte` and the endian variants; untyped values
and backend-only types have no basic extent.
Complex and quaternion alignment is that of one component, not their full size.
No composite offsets, aggregate-layout algorithm, calling-convention rules, or
allocation policy are implied by this table.

Descriptions and extents are plain values, copied by callers. Identifier
strings in the configured description have static immutable lifetime; a
caller-supplied description's strings are borrowed during validation only.
These procedures allocate nothing, retain nothing, perform no I/O, cannot be
cancelled during a call, and produce deterministic results for equal inputs.
No target width, alignment, or ABI is inferred from the compiler host.

Reachability and dead-code elimination are default, first-class compiler
capabilities. Retention uses explicitly injected ABI, runtime, entry, export,
and relocation policy; liveness must not assume the host ABI.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
