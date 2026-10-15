# Internal implementation notes

This is a scaffold, not a working compiler. Component contract types, dependency
enforcement, and a differential harness are present. No compiler command is
provided, and the repository never forwards source compilation to the reference
compiler as an implementation of Thor.

Reference and self-test reports validate corpus expectations and harness behavior
only. Candidate compatibility remains unmeasured until a distinct compiler is
supplied. The corpus is a seed, not exhaustive evidence of language compliance.

The first implementation should establish source snapshots, diagnostic rendering,
lexing, and parsing with focused tests before semantic analysis and typed IR.
Choose and document the first explicit target/ABI before encoding machine code.
Extend the corpus with each semantic addition. Keep accepted public contracts
narrow; add procedures when their ownership and failure semantics are testable.
