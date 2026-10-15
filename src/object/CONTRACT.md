# object contract

`Format` identifies a configured object-format policy; `Artifact` owns serialized object bytes.

Format zero is invalid. bytes are owned by the object artifact and transferred explicitly to the driver; consumers may not mutate published bytes. The object writer consumes an immutable machine artifact and explicit target policy. It checks section bounds, symbol indices, relocation widths, overflow, and alignment. It does not emit instructions, access files, or invoke linkers.

Reachability and dead-code elimination are default, first-class compiler capabilities. Object emission preserves retained symbol identities, section dependencies, relocations, and externally visible roots; linker garbage collection is an additional check, not the compiler's only liveness mechanism.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
