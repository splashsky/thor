# machine contract

`Section_ID`, `Symbol_ID`, and `Fixup` identify machine artifact locations.

IDs are artifact-scoped and zero is invalid. offset is a byte offset within its section; addend is signed and the encoding operation must supply an explicit relocation kind. Machine artifacts own code bytes, symbol records, and fixups. They are immutable after publication. Target instruction/ABI decisions must not leak into semantic or syntax packages.

Reachability and dead-code elimination are default, first-class compiler capabilities. Machine artifacts retain symbol references, section dependencies, relocation edges, and required entry/export/runtime roots for precise retention.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
