# Internal implementation notes

The repository has component contracts, dependency enforcement, a differential
harness, and source/diagnostic foundations. No compiler command is provided, and
the repository never forwards compilation to the reference as an implementation.

Source snapshots own copied names/bytes and line indexes behind opaque handles.
They validate bounds and map offsets to scalar and byte columns, including EOF,
CRLF, BOM, combining marks, and malformed bytes. Allocation-failure injection
covers cleanup at every allocation point. Immutable queries do not allocate.

Structured messages validate their stable codes and source references, compare
by explicit deterministic keys, and render into caller-owned buffers without
allocation or I/O. Rendering includes secondary locations, notes, help, severity,
and control-byte escaping. Buffer or validation failure does not publish partial
output. The component text format is independently tested; it is not yet wired
to a compiler CLI or asserted as reference-compatible presentation.

Reference and self-test reports validate corpus expectations and harness behavior
only. Candidate compatibility remains unmeasured until a distinct compiler is
supplied. The corpus is a seed, not exhaustive evidence of language compliance.

Next establish lexing and parsing with focused tests before semantics and typed IR.
Choose and document the first explicit target/ABI before encoding machine code.
Extend the corpus with each semantic addition. Keep accepted public contracts
narrow; add procedures when their ownership and failure semantics are testable.
