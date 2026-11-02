# lower contract

`Result` identifies the entry block of a validated lowered artifact.

Input is an immutable successful semantic artifact and explicit target policy. Output belongs to a new IR module. A successful result has a nonzero entry scoped to that module. Lowering cannot recover past a static error, emit bytes, invoke external tools, or retain mutable semantic storage. Failures are structured diagnostics with source provenance.

Reachability and dead-code elimination are default, first-class compiler capabilities. Lowering preserves dependency edges, root reasons, effects, and source provenance; it cannot drop required evaluation or diagnostics because a result is unused.

`constant_i32_return` lowers one published semantic constant-return record into
an independently owned `ir.Module`. The selected procedure must have no
parameters, a C calling convention, and a signed 32-bit integer result. The
checked constant must parse exactly and fit i32. The supplied target must be
Windows AMD64, `msvc`, 64-bit little-endian COFF. An explicit nonempty linker
symbol name and `Entry`, `Export`, `Entry_Export` (both roles), or `Dependency` retention reason are inputs:
`Dependency` is not a linker root. The caller owns selection
of roots, external names, initialization, other declarations and runtime
obligations. This operation lowers a function fragment, not a complete program,
and the existence of a record does not authorize omitted work.

Inputs and names are borrowed only for the call; IR owns its copy and source
span independently of the semantic artifact. Invalid allocator, target, root,
name, absent or ineligible records, range failure, and allocation failure return
no module and no result. There are no source diagnostics from this eligibility
query; callers retain the checked source findings and provenance. Calls perform
no I/O, are deterministic, and allow cancellation between calls. `core:mem`
supplies explicit output allocation and `core:strconv` parses canonical integer
text without host-dependent width inference.

`direct_i32_call` lowers a published `Call_Return` into an owned call IR
fragment for the same explicit Windows AMD64 MSVC target. Both checked
procedures must have zero parameters, C convention and the same signed i32
result. The caller supplies the expected artifact-scoped callee ID and the
resolved linker names for both procedures; a mismatched handle, empty or equal
names, or invalid root fails. The caller is responsible for a correct and unique
mapping from semantic handles to linker names, whole-program roots, initialization
and retention of the callee and its dependencies. The emitted fragment retains
the call's effects, source span and explicit dependency and never folds it.
Ownership, failure, allocation, determinism and cancellation match
`constant_i32_return`; no source diagnostics or I/O are produced.

`empty_void_return` lowers a published empty-procedure record into a distinct
void-return IR fragment for the same explicit Windows AMD64 MSVC target. The
procedure must have zero parameters and a C calling convention. The caller
supplies the linker name and explicit retention reason and remains responsible
for other roots, initialization, runtime startup and whole-program completeness.
It shares the ownership, failure, allocation, determinism and cancellation rules
of `constant_i32_return`; no source diagnostics or I/O are produced.

`direct_void_call` lowers a published void `Call_Return` into a distinct void
call fragment for the same target. Caller and callee must both have zero
parameters, zero results and C convention. The expected callee handle and both
linker names are explicit inputs. The dependency, effects and source span are
preserved; caller obligations, ownership, failure, allocation, determinism and
cancellation match `direct_i32_call`.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
