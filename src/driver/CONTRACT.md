# driver contract

`Request` holds injected identity, explicit target description, source paths, and destination.

The caller owns all request strings/slices for the entire compilation call. The driver validates configuration, sequences stages, owns session cleanup, and aggregates ordered diagnostics. It injects platform and observation capabilities. Source errors, configuration failures, internal failures, and cancellation remain distinguishable. No behavior is delegated to the reference compiler. No stage may import this composition root.
`Request.options` is the semantic `Check_Options` value. Composition borrows
its slices and strings read-only for the call, allocating and retaining none of
them. Parse findings remain reportable before checking; requests requiring
checker option evaluation fail as a distinct tool failure if that evaluation
cannot be performed.
The injected `no_rtti` option defaults to false. The existing production path
rejects a true value as an unevaluated checker option; it has no command-line
flag for it. It similarly rejects effective bedrock, disabled nonconstant
globals, and disabled init/fini checking unless an earlier parse finding stops
the compilation.

`compose_package` takes injected filesystem and environment capabilities, the
input directory, configured source suffix and build root, explicit target words,
collection flags, and an allocator. It discovers selected files, follows relative
and collection imports including runtime, checks package names, parses each file,
and returns a `Package_Graph_Result`. Root packages, including the
implicit runtime, report empty or target-ineligible directories directly; an
explicit edge to a root does not duplicate that finding. Excluded files retain
package-header findings, while their bodies and imports are not checked. A tag
after the package clause stops processing that file. Empty or whitespace-only
siblings are ignored; a root without any package name cannot authorize success.
After validating collection flags, bedrock mode removes the default `core`
and `vendor` collections while retaining `base`, `shared`, and other supplied
collections; normal mode retains all four defaults.
Findings carry their source
snapshot handles and are ordered by the sequential-reference parse comparator;
target-selected filenames beginning with `_` produce source-free findings before
content findings, even when a file tag excludes them. Source findings at the same
reference position retain their first message and merge distinct notes. Lexical
positions use the tokenizer's effective byte offset and displayed line/column,
including EOF, `PAR148`, and `PAR150` token-end conventions, before
equal-position merging. A parser `PAR025` finding with message `Syntax Error: Expected
a type`, or `PAR003` with an incomplete unexpected-token message, uses its token
span to construct the reference spelling in the graph's owned string pool and
publishes a zero-width location. Missing-package suggestions use the eventual
package name when one exists, but are not attached to findings for content before
a later package token. `Package_Finding.eof_point`
marks zero-width parse findings at the source's end, except an unterminated
literal or block comment reported on an empty final line; reference presentation subtracts one
from marked source columns while preserving the offset. Source-free findings
have nil snapshots. The result also records selected root
file and import counts, total loaded package, file and resolved-import counts,
whether its findings came from the single-file semantic path, completion/error
state, and a distinct tool-failure state and optional message. A tool failure
does not publish partial findings. Semantic checking runs only for the existing proven single-file,
no-explicit-import path. Inputs and capabilities are borrowed for the call;
findings, their message data and snapshots are read-only and live until
`destroy_package_result`, which releases the opaque owner and zeros the result.
Neither filesystem contents nor environment are retained by reference.
The retained file-reader adapter resolves decoded directive paths against the
originating graph source file and selected collections, using only the
injected filesystem. Its existence operation caches classified results by
resolved path for the graph check; unknown path or filesystem failures remain
uncovered. A successful read or buffer-full result proves a file was opened;
only an explicit not-found result proves absence. Other operating-system
errors do not establish permission or absence. A contents request reopens an
existence-only entry and then caches the exact bytes or classified failure;
later existence queries use that result. The graph owns cached path text and
the reader owns cached bytes. The reader context and cache live through the
check and are then released. Directory requests are independent operations.
Cancellation is between calls. Allocation, capacity, and platform failures
fail closed rather than becoming source findings. Graph packages, files, links,
collections, findings, retained notes and string storage grow using the supplied
allocator; source file IDs are limited to nonzero 32-bit values. Retained strings
and notes have stable storage for the result lifetime. Per-package discovery
grows its caller-owned buffers on demand. Results are
deterministic for identical capabilities, input data, target, flags and metadata.
The optional positive error limit defaults to 36 findings. A shared budget counts
parse findings in emission order across sequentially loaded files, before position
sorting and same-position merging; warnings do not consume the limit. The first
subsequent error stops publication. The parser receives token-indexed lexer
findings and injected literal, package-name, tag, and import-resolution policies
so their findings enter that same stream. Storage capacity is independent of the
limit. JSON reports the number of retained, merged output records, including
warnings.
The tag policy is called for one header tag at a time in source order; its
selection state accumulates until exclusion or the end of the header.
The optional `warnings_as_errors` boolean is borrowed by value for the call;
it promotes parser warnings before the shared budget and semantic warnings
before publication. It defaults to false and adds no allocations or I/O.

For retained-file collection the driver supplies a text-literal reader backed by
the file's live raw lexer tokens and snapshot. It validates each normalized token's
origin, kind, and span before decoding text or numeric literals, writes into
caller storage, allocates and retains nothing, and distinguishes other token
kinds, insufficient output, and invalid inputs. The bundle and output are
borrowed only during the call.
Resolved graph imports are bound to their target package scopes in the retained
checker. Written aliases supply the name span; otherwise the import path supplies
it, and the target directory's final path component supplies the default name.
An unaliased directory name outside the proven ASCII identifier subset fails
closed rather than publishing an unverified binding. An explicit alias does not
depend on the directory name.
This composition borrows the graph and scope arrays for the call and does not
perform selector, unused-import, or compilation checks.
The retained graph adapter also decodes single-literal foreign paths, whether
explicitly or implicitly named,
from their original tokens. For a validated supported target, it resolves
`system:` paths without filesystem lookup and resolves relative or configured
collection paths against the importing package or collection root, using the
injected canonicalization capability. Check-mode path resolution does not
assert library existence. It supplies semantic with file/node-keyed path
facts; multiple paths, unsupported targets or spellings, and
unresolved paths produce no such fact. Canonicalization failures leave that
declaration uncovered without suppressing other declarations. The graph owns
the copied path strings until destruction; output records borrow them, and
snapshots, trees and target selection must remain unchanged while consumed.
Path scratch and record buffers use caller/graph allocators. Capacity and
allocation failures return an error with the produced prefix; cancellation is
between calls and identical graph inputs and capabilities produce equal facts.
The development coverage probe composes these inputs with a validated target,
source and literal readers and installs universe bindings before creating
package scopes. For `is_package_imported`, its whole-program entry borrows
the declared names of every successfully loaded graph package, including the
initial and runtime packages and excluding virtual intrinsics/builtin packages.
It attests the inventory only if graph loading has no error and every package
is loaded and named; otherwise the inventory remains unknown. The name buffer
uses the caller's allocator and lives through the semantic call only.
Its census selects non-bedrock, executable build, default
subtarget and Windows subsystem, minimum OS version, optimization mode and
diagnostic style, unsanitized mode, and selected-target f16 capability, with
default allocator and check policies unless explicitly supplied; it does not
infer them from the host. One optional caller-supplied universe metadata record
replaces these defaults, with strings and other inputs borrowed only during
initialization, which copies their values. The development invocation constructs
that complete record from census defaults and selected policy overrides;
missing build identity and timestamp remain unbound. It attests the pinned
reference's fast-math intrinsic types, but other intrinsic entities remain
separately unchecked. Its syntactic dispatch inventory includes inactive branches
and is not a semantic-checking result. An uncovered dispatch remains a
tool failure even when the probe continues to count additional events.
For census only, it can advance past pending collection when all uncovered
items have complete *pending bindings*: foreign blocks and resolved
foreign-library names still retain their uncovered library, attribute and checking
obligations, and file expressions still require checking. Deferred imports
and conditional branches remain separate stages. The conditional stage visits
file-level and direct foreign-block `when` items in source order; the semantic
selector handles their selected nested conditions. In census mode, attributed
file imports also bind after graph path resolution; their attributes remain
unchecked. Unsupported binding-producing
items still stop the probe. No such deferral is compilation evidence.
An import of the virtual builtin package binds to a shared virtual package
scope, without claiming that its members have been populated or checked.
Selecting an unrepresented member remains uncovered, never a proven absence.
The scope cannot satisfy the full semantic package-completeness proof.
The test probe can receive explicit selected-reference atomic-enum evidence;
without it the intrinsic package does not claim that nominal enum is present.
The opt-in development test also builds owned retained trees in dependency/file
order and calls `semantic.retained_check_program` with the selected graph's
snapshots, literal readers, target, options and provenance-checked resolved
foreign paths. Direct-import records include declarations wrapped in file-level
attributes; the semantic checker validates the attributes separately.
Unresolved paths remain absent and fail closed. For conditional selection it
attests graph provenance only for a complete, unstopped, error-free graph
whose packages are loaded and whose selected sources, direct import records,
names and targets are authenticated by the adapter and retained collection.
Each file's declaration and pending-statement capacities are bounded by its
node count. A graph-owned file-reader context is live through the program call,
then destroys its cache; it forwards the source-file and collection path
semantics documented for `Retained_Check_Input.file_reader`.
Its optional binary output
contains the program result, rendered source/graph errors or an explicit
tool-failure status; an invalid selected target-feature list produces a
distinct uncovered-configuration status. Completed results include a zero
or nonzero compiler status and all published graph and semantic findings in
reference order. They are development observations, not production
compilation, and the probe never invokes a compiler.
For text output the probe prefixes ordinary semantic findings with their
reference severity; JSON keeps severity separate from message text. Source
findings retain their existing renderer policy. Semantic error counts determine
failure status even when same-position merging retains a warning headline.
An uncovered diagnostic obligation uses status 5 in the existing 29-byte
little-endian result header, followed by five little-endian `u32` values:
the UTF-8 byte lengths of the source path, obligation kind, Thor origin file,
and origin procedure, then the origin's one-based line number. The four byte
strings follow in that order. The header carries the source span and syntax
kind, and its stage is `Completeness`. All strings are nonempty; malformed,
truncated, or non-UTF-8 records are tool failures.
With `THOR_M3_BODY_CENSUS` and `THOR_M3_OUTPUT`, the development probe also
requests the semantic body census and writes a `THBC2` binary record list at
the specified path. It allocates at most one record per retained graph node;
allocation, malformed spans, I/O errors, and insufficient capacity fail the
probe. Records contain the outcome, stage, construct or builtin identity,
byte span, source path and one-based display line and column, procedure name,
buffered diagnostic count, reporting-origin file, procedure and one-based line,
and the same instrumentation owner hint
(`stmt_or_expr` or `builtins`). The hint is not an ownership decision.
Paths and names are length-prefixed UTF-8. Diagnostic-only records have no
reporting origin. A little-endian count follows the
five-byte magic; each fixed record uses the layout
`<BBHQQIIBQQIIIBIII` followed by the source path, procedure name, origin
file and origin procedure bytes. The last three integers are origin-file
length, origin-procedure length and line. The two
outcomes are uncovered (0) and diagnostics (1); owner codes are 1 and 2 in
the order above. A body with partial diagnostics before an uncovered event
retains the uncovered outcome and its diagnostic count. The caller owns the
output files. The probe borrows graph snapshots until serialization, then
releases them; no finding is published from the body census. Identical inputs,
target and allocator behavior yield the same list, in queued-body order.
Cancellation is between checks. Earlier-stage stops can yield an empty list;
the accompanying normal result distinguishes them from a completed body pass.
The development coverage harness records separate per-case graph- and
argument-probe process measurements. On Windows these are the maximum
`PeakWorkingSetSize` and `PeakPagefileUsage` values in bytes across that case's
probe invocations, including a timed-out invocation after termination; they
exclude the harness, reference compiler, and child processes. Each entry also
records the number of successfully started invocations, total elapsed seconds,
and any measurement error. A zero invocation count has null peaks. If no query
succeeds the peaks are null; failed queries record errors even when another
invocation was measured, so
partial peaks are distinguishable. Observations do not change checking results
or turn a tool failure into a successful result.
A source or graph error stops checking, and source and graph findings collected
so far are sorted, merged
and rendered in the requested text or JSON format. This is the candidate's
output, not an assertion of parser parity: the coverage harness compares
status and streams with the reference and reports matches or mismatches.
Warnings alone do not stop the program check. They remain attached to the
graph while semantic checking proceeds and are rendered alongside completed
semantic findings. Uncovered results publish no partial semantic findings.
When an error-free unit is incomplete because the unit producer retains an
opaque assembly group or body, the development adapter reports its first
retained node as uncovered rather than treating it as a probe failure. It
does not check or authorize that unit.
It borrows the graph while checking, destroys its trees before returning, and
writes only to the caller-specified development output path.
The development harness carries no-entry, strict-style, the supported `-vet`
group and individual vet flags, warning promotion, recognized positive
decimal, hexadecimal and decimal-exponent error limits, no-RTTI, and recognized
integer-division modes to graph loading and semantic checking. It prefixes
authenticated thread-count warnings to any completed source diagnostic stream.
For the selected Windows amd64 target, the harness publishes the no-RTTI
target-initialization rejection only after argument validation and a valid
root-directory check. It includes preceding authenticated thread warnings and
leaves other target or conflicting selections uncovered.
The harness validates the selected error-position environment before flag
overrides and forwards the default or Unix style to universe metadata and
reference text rendering for completed source and graph findings. Generic
semantic text in Unix style remains unsupported; the program adapter does not
publish semantic findings.
The development harness explicitly forwards normal compile-time panic
reporting, or ignored panics only when the corresponding flag is selected.
Collection rejections are published only after argument parsing and a bounded
filesystem proof; ambiguous paths and I/O failures remain uncovered. It also passes
explicit normal, filename, and none
source-location modes to the program entry; it does not invent the exact
reference path mapping needed for normal or filename file/directory values.
For check-mode invocations it passes explicit debug, disabled assertion,
bounds/type-assert check, foreign-error-procedure, and default allocator
policies as `Retained_Universe_Metadata`, including known false values when
these flags are absent. The full options profile also attests that unsupported
flags, including bedrock, no-CRT, sanitizer and build modes, were rejected
before the probe and the command is not test mode; it supplies known-false
bedrock, no-CRT and test defaults, an empty sanitizer set, executable build
mode, the default platform subtarget, and the default optimization mode
(`None` for debug, otherwise `Minimal`). Shorter profiles make no such
attestation. It rejects conflicting
allocator flags.
For that full profile and a matching selected-reference digest, the
development probe also supplies the reference's separate-module policy:
enabled at the default optimization levels for non-wasm targets and disabled
for wasm targets. Unknown references, shorter profiles, other optimization
modes, and unrepresented module-selection flags leave the value unresolved.
The selected target and reference attestation, not the compiler host, determine
this fact; the temporary flag buffer is borrowed only during checking.
With the same reference-digest evidence, the probe supplies the selected
target's f16 capability: false for wasm and Darwin amd64, true otherwise.
An already supplied capability is preserved; without reference evidence it
remains unresolved. The capability buffer is borrowed only during checking.
With a matching reference digest and an explicitly known intrinsics target, the
development probe also injects the verified `c_va_list` ABI fields for the
represented Windows amd64, JavaScript wasm32, Linux arm64 and freestanding
amd64 targets. Other targets or unknown references leave the field profile
unbound. The temporary field buffer is borrowed only during checking.
Duplicate or unsupported checking flags are recorded as
uncovered configuration rather than ignored. A single explicit target equal
to the already selected target is preserved; other or duplicate target
requests remain uncovered. The harness also transports
an authenticated build-mode target-feature list as a lowercase override on
the explicit target description; unknown target features stay uncovered, and
check-mode feature flags are not forwarded. The harness injects the selected
reference binary's digest; a match with the generated target profile and a
validated target establish feature evidence only when no unsupported
microarchitecture selection is present. For a represented explicit
microarchitecture, the harness may attest the complete enabled-feature set
obtained from the selected reference's target-feature listing, or from its
debug metadata for a deliberately rejected source when `native` is selected.
Raw query evidence is retained with the coverage records. The probe borrows
the set in the target description and never infers it from
the host. With feature evidence and the full options profile, it supplies the
non-strict procedure feature mode, including with verified overrides.
Short options profiles
do not establish this mode. It also transports
conservatively validated definition, custom-attribute and vet-package names with
length-prefixed UTF-8 bytes in a per-case file under `build`; definition values
are preserved verbatim after command-line outer-quote handling. The
unused-procedures flag is carried only with a valid vet-package filter. The
development probe borrows the decoded names and values from that file's owned buffer while
loading and checking the graph, and releases it after use. Unsupported flag
spellings and duplicate definitions remain uncovered; malformed or unreadable
option files fail as tool errors.
Existing custom collection directories under the repository are resolved from
the case working directory and passed to graph construction; missing,
duplicate, conflicting or unvalidated collection requests remain uncovered.
The retained graph census separately counts syntax-only nodes by package,
kind and possible owner, and records actual collection, signature, body,
conditional and resolution attempts where reached. These are observations, not
scope-completeness capabilities.
Graph consumers that resolve declarations supply retained trees, snapshots,
file scopes and literal-reader contexts for each declaring file through the
semantic check input; these remain live through nested resolution.

`validate_collections` applies the same root and collection-flag validation
without reading source files. It borrows the injected filesystem, environment,
build root and flags for the call, allocates a `Package_Graph_Result`, and
returns its owned tool-failure state and optional message. The caller releases it
with `destroy_package_result`; capacity and allocation failures fail closed,
cancellation is between calls, and equal inputs produce equal results.

Import resolution distinguishes a missing collection name from an unknown
collection. Invalid resolutions borrow the offending full path or collection
rest in `Search_Resolution.invalid_path` for the caller's diagnostic. The
reference's prohibited ASCII punctuation, backslashes, and non-space ASCII
whitespace are rejected before directory lookup.
Directory lookup maps `Not_Found`, `Invalid_Path`, `Not_Directory`, and
`Directory_Unreadable` to the corresponding reference source diagnostics at
the import keyword. Unclassified platform failures remain tool failures, apart
from the existing readable-file probe. Decoded paths are validated in full;
filesystem resolution and diagnostic interpolation use their prefix before the
first NUL, matching the reference's native path and message handling.

`compose_source` checks one named source text using the same front and semantic
composition with explicit target words. A nonempty suffix applies the existing
single-file package proofs. Its `Source_Result` carries read-only findings,
snapshot, whether errors arose before semantic checking, completion and failure
state; `destroy_source_result` releases the
opaque owner and zeros the value. The input text is borrowed only for the call;
source bytes and names are copied into the owned snapshot. Allocation failures
and representational-size failures are tool failures. Lexical, normalization,
and whole-file parse output storage grows with the input and findings rather than
imposing a fixed finding limit. Cancellation is between calls, and results are deterministic
for identical inputs. File parse findings use the same ownership and ordering
policy as package composition. Parse retries grow only the caller buffer reported
exhausted by the whole-file parser; capacity is independent of output policy.
Package import collection uses the parser's decoded-path normalization before
filesystem resolution. Decoded storage remains driver-owned through collection.
Formatted lexical diagnostic text is allocated by the driver and remains owned
and immutable for the lifetime of the result.
The driver scans each source once, growing caller-owned lexer token and finding
buffers on demand and allocating stable text for formatted lexical findings.
Allocation and capacity failures remain tool failures and publish no partial
lexical artifacts. Normalization uses a preallocated buffer sized for at most
one output token per raw token plus a possible final EOF separator.

`compose_source_file` reads a named source through the injected `File_System`
and composes it using the same positive error limit as `compose_source`.
When a build root is supplied, the injected environment and collection flags
also configure import resolution relative to the file's directory; an empty
build root leaves filesystem import resolution disabled. It grows a
caller-allocator byte buffer on
`Too_Large` and releases it after the result has copied the source. It borrows
the capability and path only for the call. A missing read callback, invalid
returned byte count, platform failure, or representable-size exhaustion returns
`Cannot_Read`; buffer allocation failure returns `Out_Of_Memory`. Both return
an empty result. Composition failures remain in the returned `Source_Result`,
which the caller destroys normally. Cancellation is between calls; identical
filesystem responses and inputs produce identical results.

Expression composition retains lexer/normalizer, whole-file syntax, and
literal-value findings as one emission-ordered parse obligation.
An expression leaf's normalized token refers to its authentic raw token through
`origin`; literal decoding uses that raw token while the snapshot is alive.
Decoded bytes/digits belong to distinct caller buffers, retained with source spans
for as long as value descriptors are used. Source/syntax/workspace cleanup cannot
invalidate those buffers. Grammar validity never substitutes for literal value or
semantic validation. Test-only `core:testing` exercises these cross-stage contracts
without adding dependencies between the grammar and literal components.

For a union compared with a right-hand boolean-result expression, diagnostic
spelling and operand span use its innermost parenthesized expression. Left-hand
operands retain their written parentheses. Source text remains borrowed for the
semantic call; the semantic checker owns its resulting diagnostics.

Regional checker scratch may parse a subtree after a clean whole-file parse.
Warnings from that scratch are not published again; the whole-file parse owns
them. Reparse errors or insufficient diagnostic capacity fail the check rather
than authorizing success.

`create_parsed_unit` creates an opaque owner using the supplied allocator, or
returns nil and false on invalid allocator or allocation failure.
`destroy_parsed_unit` frees its retained nodes and zeros the handle; nil is safe.
The owner copies whole-file nodes and borrows the same snapshot and normalized
token array until checking finishes; their identity, backing address, contents,
and lifetime must not change. The driver validates literal leaves independently.
Warnings do not prevent semantic checking. `check_unit` rejects mismatched or
incomplete owners as bad input. Its internal queries borrow retained nodes only
for the check call; missing checker subtrees use regional scratch. Ownership is
exclusive during construction and destruction; cancellation is between calls.
Retention allocation failure fails closed without discarding findings.
Foreign-body selection borrows retained nodes only while the parsed-unit owner
is alive and consumes the same bounded selection slot as the reparsing path;
its 64-diagnostic scratch limit remains in effect.
For a foreign variable or signature, the retained file can supply its type
subtree. Checking borrows that subtree directly using its original node IDs;
the retained owner keeps it immutable during the check. Reuse requires a live
workspace with enough token capacity and preserves the standalone node-buffer
limit; otherwise the ordinary parse or capacity failure applies. The borrowed
subtree lives only through the check. Standalone
fallback nodes remain scratch-owned and are invalidated by the next parse.
Procedure signature checking temporarily activates the tree that owns its node
IDs, including for default evaluation, and restores the prior active tree on
every exit; this applies to retained and standalone signatures alike.
File declarations, nested bodies, literal checking and generic instantiation
share one procedure-expression shape scan. It identifies the signature and
either a body region or the foreign-only marker without checking their semantics;
the nodes remain borrowed from their owning tree for the call.
Deferred-call recognition and declaration diagnostic spans share the same
parenthesis unwrapping. Malformed or oversized wrapper shapes retain the
caller's original fallback span and do not become calls.
For a non-generic signature, the existing type-convention walk runs once for
each parameter before parameter type resolution. An unresolved earlier parameter
therefore cannot prevent independent pure array-bound findings in later
parameters. Result-type checking retains its existing scope and order.
Parameter types resolve in a signature scope populated in declaration order:
each parameter group is bound after its own type is resolved, and the same
scope is retained in the procedure type. Earlier parameter values shadow outer
types for later groups, but cannot shadow the type in their own group. A local
parameter value is not deferred as an unresolved outer type. Failed parameter
types retain their ordinary invalid-type stubs for later checking.
When a procedure-local foreign variable's type has a reported name error, the
walker declares its name as an invalid-type stub. Later uses remain poisoned
instead of producing spurious undeclared-name findings; independently invalid
sibling declarations are still checked. Unreported or deferred types do not
use this recovery.
The same recovery applies to procedure-local foreign variables and signatures
whose type checking reports a zero divisor in a pure array bound. Sibling
declarations remain checked; the stub does not establish a valid type.
Attributes on a procedure-local foreign variable use the local-variable policy,
with foreign-specific `static` and `thread_local` rules. Rejected attribute
entries retain their complete written value span, while declaration-level
findings use the foreign declaration span. Attribute errors do not suppress
independent type findings or prevent subsequent declarations from being checked.
For a procedure-local typed foreign declaration with at most 64 names and at least
one nonblank name,
the shared type resolves before any name is bound. Each nonblank name is then
declared in source order using that type, or as an invalid-type stub after a
reported type error; the type finding is reported once. Duplicate names remain
available for ordinary scope validation, and attributes are checked once for the
declaration. Deferred or unreported types do not create stubs.
An unattributed file-scope typed foreign group with at most 64 names and at
least one nonblank name registers every nonblank name in declaration order.
The first name owns the shared type check; later names wait for its conclusion
and receive the same type identity, or an invalid-type stub after a reported
name or zero-divisor error. Forward type dependencies still defer. Name
collisions use ordinary package scope validation; attributes and initialized
foreign groups retain their separate checking paths.

A body value that cannot be evaluated and produces no conclusive finding marks
the body incomplete. Its containing declaration is skipped rather than reported
as checked. Deferred values remain eligible for retry; reported source errors
remain independently available to the caller.

Pure integer or rune literal expressions, including nested arithmetic and
parentheses, check constant `%%` through semantic floored modulo. A zero divisor
retains its operand span and the modulo-specific diagnostic; error propagation
uses the existing zero-divisor path. Typed, runtime, named, and otherwise
unproven operands do not use this path and cannot establish a successful check.

`check_unit` may transfer its sealed semantic artifact through an optional,
initially nil `artifact_out`. A transfer requires the matching completed parsed
unit, a clean file parse, no skipped declarations, no checker errors, and no error
diagnostics. Otherwise the output stays nil; invalid output ownership or a missing
parsed unit returns `Bad_Input`. On transfer `Check_Result.package_scope` is the
artifact-scoped package handle and the caller destroys the artifact. Without a
transfer it is zero. Findings remain in caller-owned buffers; this option does
not alter their order, severity, or contents. The artifact owns its symbols,
types, constants, and recorded bodies independently of the snapshot and parser.
Foreign-library aliases retain checker-owned symbol identities and
prevent artifact transfer, since the artifact does not carry their dependencies.
It is not proof of executable completeness, resolved imports, runtime startup,
whole-program checking, or root policy.

When that output is requested, a file-scope non-generic procedure with exactly
one direct return statement can record its checked integer constant return.
Only integer or rune literals, parentheses, and pure unary/binary combinations
of those literals qualify. The ordinary return checker must have accepted the expression,
the result type must be an integer, and the complete body walk must be clean.
Calls, names, additional statements, unresolved types, reported errors, and
unhandled bodies cannot supply such a record. The record carries artifact-scoped
procedure/type/constant handles and the expression's source span, not syntax
storage or a declaration of entry/export status. Failure to allocate aborts
the requested handoff. This record alone cannot justify dropping other checks,
initializers, roots, or effects.

The same opt-in handoff can record a file-scope procedure whose complete body is
one checked return of a direct no-argument call to a distinct procedure in the
same package scope. Parentheses around the call are transparent. The callee
must resolve to the checked procedure symbol, have no parameters, and return the
same integer type as the caller. The callee must be a directly declared
procedure literal or foreign signature, not a procedure alias whose underlying
dependency has not been recorded. Calls through variables, overload groups,
arguments or defaults, recursive self-calls, extra statements and unchecked or
errored bodies do not supply this record. The caller and callee handles form an
explicit dependency with conservative call effects; no root, linkage spelling,
initialization or whole-program completeness is inferred. The handoff does not
alter checking diagnostics or completion, and allocation failure aborts it.

The same checked handoff may record a file-scope zero-result procedure whose
complete body is one checked direct no-argument call to a distinct zero-result
procedure in the same package. The callee must be a directly declared
procedure or foreign signature, not an alias, variable or overload group.
Arguments, defaults, extra statements, deferred calls and unproven bodies retain
the ordinary path. Its explicit dependency conservatively retains the call's
effects and traps; it establishes no root, startup or package completeness.

When that handoff is requested, a file-scope non-generic zero-result procedure
whose entire checked body contains no statements may record an empty-procedure
handle and its body span. The body walk must be complete and clean; nested,
generic, nonempty, deferred and erroneous bodies cannot supply the record.
The record does not establish calling convention, roots, initialization,
runtime startup or whole-program completeness. Failure to allocate aborts the
requested handoff without changing ordinary checking.

`emit_reachable_fragments` composes checked i32 constant-return and direct-call,
void direct-call and empty void-procedure records from a nonempty ordered list of explicit
entry/export roots, walking call edges until a leaf, an explicitly external
binding, or an already visited symbol. Each emitted procedure must satisfy its
lowering contract, including the C convention and zero-parameter requirements.
It emits each reached definition once in first-visit order; every explicit root retains its
requested reason even when first reached from another root. Other definitions carry `Dependency`, with their first
retaining caller recorded in `Fragment_Object.retained_by`. External callees are
left as object fixups, not emitted definitions. A cycle terminates without
dropping its call edges. Unreachable bindings are not emitted.
Root IDs must refer to non-external bindings, and each record carries an entry or
export reason. The same symbol may occur once for each reason; the emitted
artifact then carries `Entry_Export` and remains a single definition. Repeating
the same reason for the same symbol is invalid.

The caller supplies immutable, unique nonempty linker names and artifact-scoped
procedure handles, including every reached definition and external callee. It
must establish correct symbol-to-linker-name mappings and which bindings are
truly external, as well as all package checking, initialization, other roots,
reflection and runtime obligations. This function emits only the selected
fragment graph, not a complete program or a build command. Unhandled reachable
bodies fail closed. Inputs are borrowed for the call; the output slice must be
initially empty, not alias inputs, and have one slot per reached definition.
Successful object artifacts belong to the caller, which must destroy them.
Their bytes and retained names are independent of the semantic artifact; the
returned `symbol` and `retained_by` IDs are scoped to that artifact and may be
resolved only while it remains alive. External bindings must be supplied by the
eventual link rather than being treated as emitted definitions.
Failure clears and releases every produced output and returns count zero;
buffer exhaustion, allocation failure, invalid input, unsupported forms and
stage failures remain distinct. Cancellation is between calls. Graph order and
output bytes are deterministic for the same inputs; no I/O occurs here.

Contextual implicit selectors use the declared enum type, or the unique enum
variant of a union that defines the member. They retain the selected operand and
constant for the ordinary declaration, assignment, argument, and return checks.
Unknown enum members use the semantic selector diagnostics and suggestions;
unresolved or ambiguous union selectors do not authorize semantic success.
The source spelling and scratch are borrowed for the check; findings copy into
the caller-owned diagnostic pools.

Basic directive operands preserve hash/name provenance separately from ordinary
call arguments, nested procedure-body regions, and literal findings. Signature
defaults and consumed bodies remain distinct immutable artifacts; decoded path/
configuration bytes belong to independent caller buffers after source/tree/scratch
cleanup. Grammar does not read files/directories, consult configuration, substitute
source/caller/branch metadata, or evaluate assertions. Semantic composition supplies
explicit input capabilities and dependency evidence, resolves argument/scope policy,
and retains ordinary/generic/selected-branch/foreign checking provenance. Required
compile-time checks and input reads remain distinct from runtime effects, emitted
roots, and default reachability/DCE; written directives alone decide none of them.

A bare `#assert` in an evaluated value position reports that it must be called,
with the hash token as the primary span. The checker copies the finding into
caller-owned diagnostic storage, poisons the value, and latches capacity errors.

In procedure bodies, an empty `#assert()` reports `SEM038`; named-only calls
report the builtin-field `SEM013` without evaluating their arguments. Positional
calls with more than two arguments report their arity and evaluate the first
operand for independent findings, without evaluating later operands. The call
is poisoned after a finding. Ordinary bodies, called generic bodies and direct
statements after an exit retain their respective checking rules; inactive
`when` branches and uncalled generic bodies do not evaluate the call. Findings
use caller-owned pools, with buffer and artifact failures propagated normally.

For one or two positional arguments in a named, non-generic, zero-parameter,
zero-result default-convention body, `#assert` evaluates its condition through
the ordinary expression checker. A nonconstant or nonboolean condition reports
at the call while retaining independent operand findings, and does not evaluate
the message. A direct string literal is accepted as the optional message; other
message expressions report that they are not constant strings. Parentheses around
a string literal are transparent for validity; a successful assertion diagnostic
retains their trivia-free spelling, while invalid grouped message expressions report
their innermost spelling. A false condition
reports the assertion and enclosing-procedure note. Forward and shadowed names
use ordinary lookup; inactive `when` branches are not evaluated. Unhandled forms
remain incomplete rather than proving semantic success.

Checking wrappers retain ordered policy names, attachment context, applicability/
duplicate/conflict findings, and nested grammar obligations. Procedure suffix
policy stays with the signature while statement policy stays with its independent
body artifact; source/span/full-stream association links them without shared IDs
or scratch state. Literal digits remain in independent caller storage after
source/tree/workspace cleanup. The driver cannot treat a parsed wrapper as a
resolved check mode or use it to erase other findings. Semantic policy resolution
must account for nested overrides, selected branches, generic instantiation,
constant bound checks, compile-time assertions, effects/traps, and required checking
before lowering or default reachability/DCE. Placement, attribute applicability,
foreign declaration rules, and invalid defer targets remain independent constraints.

Control directives retain switch/iteration attachment and partial-literal roles,
including both label placements and nested checking wrappers. Signature default
literals and consumed body controls belong to independent artifacts with exact
source/span/full-stream associations. Decoded digits survive source/tree/scratch
cleanup in caller storage; literal findings remain independent of grammar success.
Semantic checking resolves enum/type coverage, omitted enum-array values,
collection capability, positional counts, all-or-none fields, generic/selected
checking, and return completion. A partial switch cannot establish exhaustive
control flow, and a reverse loop cannot erase input/body checking or dictate an
effect schedule from spelling alone. Preserve unmatched continuation, input/index/
initializer effects, labels, defer order, traps, and roots before default DCE.

Procedure bodies check statement by statement through the driver. Each
parameter type defers on a pending outer declaration even when the parameter
uses the same name; only the enclosing procedure itself is excluded from that
dependency. A direct dynamic-array parameter likewise defers for a pending
element declaration, and reports unresolved element names through signature
recovery. When that recovery reports a missing element, its parameter names
are stubbed without a type so subsequent parameters and the body can be
checked independently. The same stub is used after a reported `#any_int`,
`#no_alias`, or `#no_capture` finding for a resolved dynamic-array element.
The walker borrows its procedure name for the walk.
For a single direct assignment to a resolved integer, boolean, float, string,
slice, array, map, struct, union, enum, any, cstring, typeid, multi-pointer,
or procedure parameter, a usable single value retains the parameter-assignment
finding and then undergoes the ordinary assignment check. Transparent aliases
follow their underlying type; poisoned or gated values do not produce that finding.
A direct assignment to a pointer or raw-pointer parameter follows the same
checking order but suggests shadowing the parameter instead.
Distinct wrappers follow their underlying type for this suggestion without
changing the declared type used by ordinary assignment checking.
In a one-to-one assignment list without expanded values, the same rule applies
independently to each parameter target and its paired value.
An expanded single value with exactly as many results as targets follows the
same rule for each result.
For a single parameter target with extra values, a usable first value retains
the parameter finding and undergoes ordinary checking while the count finding
is suppressed; all value expressions still evaluate. A poisoned or gated first
value retains ordinary count checking.
For multi-target assignments, each present usable expanded value checks its
target, retaining the gating status of its original expression.
If the first target reports the parameter finding, a count mismatch is
suppressed and the bound target/value pairs continue ordinary checking.
For a direct `name.field` selector on a resolved struct parameter, a usable
paired value reports the parameter finding using the selector without trivia in
the message and the parameter name in the suggestion. The rendered selector
uses walk-owned scratch and is copied into the diagnostic before that scratch
is released; allocation failure aborts checking.
Selection through pointers follows ordinary assignment checking.
Index evaluation passes an untyped-`nil` marker to semantic checking instead
of treating its empty operand as an internal value. Map-key nilability and
index conversion findings remain with the semantic checker.
Type-valued indices pass their role and source spelling to semantic checking,
which reports the ambiguous value use for indexable bases.
Matrix cell indices pass nil and type roles independently for row and column;
the semantic checker retains both coordinate findings.
For a poisoned coordinate whose base resolves to a matrix, including through
distinct wrappers and one pointer, the driver preserves its finding, substitutes
zero for recovery, and checks the other coordinate. The cell remains poisoned.
Other bases keep their existing recovery path. Matrix cells reached through a
pointer retain the pointer addressability hop.
For nonconstant boolean, integer, float, array, slice, map, string, struct,
union, any, cstring, raw pointer, typeid, procedure, or multi-pointer bases,
matrix cell checking reports the invalid base before evaluating coordinates.
Pointers directly to those types or another pointer follow the same rule;
pointer-to-matrix bases retain matrix checking.
Type-valued matrix bases report at the base span before either coordinate is
evaluated, including parenthesized type spellings.
An untyped nil matrix base reports before either coordinate is evaluated;
normal name resolution distinguishes a shadowing declaration from nil.
Direct non-rune scalar literal constants report their constant matrix-base
finding before either coordinate is evaluated, retaining their written spelling.
Identifier bases whose resolved constants are boolean, string, or floating
values follow the same rule, using their declared types when present.
Slice evaluation similarly passes untyped-`nil` markers for present bounds;
absent bounds remain absent and semantic checking reports their conversions.
For a poisoned slice bound, evaluation retains its existing finding, substitutes
a zero bound for recovery, and continues checking the other bound and slice.
The resulting expression remains poisoned even if slice checking succeeds.
Type-valued slice bounds pass their role and source spelling to semantic
checking, which reports the ambiguous value use and performs order recovery.
For a direct struct-parameter field compound assignment, the parameter finding
is retained only when the compound operation itself checks cleanly.
Unparenthesized chains of direct struct fields follow the same rules when
every intermediate field belongs directly to its struct and none crosses a
pointer. Their diagnostic spelling omits trivia and uses the root parameter
in the suggestion. Other chains retain their ordinary checking paths.
An evaluated direct literal or identifier index of a fixed-array parameter,
including up to 32 enclosing groups or unary `+`, `-`, and `~` operators, is
an immutable assignment target.
Parentheses and operators are retained in its diagnostic spelling.
Its diagnostic spelling omits bracket trivia, using walk-owned scratch; its
source span remains unchanged and allocation failure aborts checking.
Slice and pointer indexing follow ordinary mutable-place checking.
When a usable first value is assigned to such an indexed target, a count
mismatch is suppressed and bound pairs still undergo ordinary checking.
If index checking reports an error but retains the element type, the target
and paired values still check while the index finding is preserved.
If the index is poisoned without an element type, the known array parameter
provides its element type for the same recovery, without discarding the index
finding or checking unrelated array forms through this path.
For a single direct compound assignment, the parameter finding follows only
when ordinary compound checking succeeds and the value is usable.
Each body identifier use resolves a visible `true`, `false`, or `nil` binding before
falling back to the corresponding untyped builtin; constant evaluation skips
same-scope variables as for other names. A uniquely declared direct-body constant using one of these
names before its declaration defers while its value is unresolved. The body
and signature-default walk pushes the implicit-`context` scope: only
the default and `odin` conventions carry one, so nested literals
see their own convention while outer variables (and any redeclared
`context`, which the parser rejects) stay hidden; file scope and
procedures without one report uses at the name. The depth and
availability restore around every walk like the optional-exit
depths. A non-generic
procedure literal with an unnamed single result re-parses its body range into a
walker-local statement list, declares its parameters and named result names in
a fresh signature scope, then walks statements in a direct body block scope
beneath it, skipping names already noted in the walk so the
signature scope owns the single redeclaration finding,
pre-recording its direct `::` names as untyped
constants so earlier uses bind the declared name and defer (only
constants hoist; `:=` names keep use-before-declaration reporting),
and pre-recording the untyped boolean value of a direct unannotated,
unattributed, single-name constant initialized by `true` or `false`,
when no visible binding, pending file selection, or written body name can
shadow that spelling, so earlier uses and nested procedures resolve that value;
the same pre-recording applies to direct unannotated, unattributed,
single-name constants initialized by canonical nonnegative decimal integer
spellings of at most 18 digits. The artifact owns the exact untyped value,
its ordinary declaration still checks and establishes its type,
and walks statements in order: single-name local
declarations, assignments, bare expressions, defers, returns, and
if/when conditionals. Body locals
declare through the file-level declaration entry with constant folding for
error text, and a walker-local duplicate set lets them shadow file-level names
without leaking across procedures; the body scope is restored when the walk
ends, and the checker scope only moves under that save/restore so
early exits never leak a stale scope into later checking. Body-level
declarations shadow parameters in the nested scope; directly shadowing
a named result reports SEM030 at the name point instead of declaring,
so later uses keep seeing the result, while deeper blocks shadow
normally and rejected shadows never pre-record. Local declarations
track each value's drained findings across evaluation, marking
poisoned values whose window reports only undeclared names from the
value's own position (parentheses unwrapped, or a bare use that
still does not resolve), so constant declarations skip the
double-reporting follow-on. Declarations reuse a same-scope still-untyped stub instead of
recording a duplicate the lookup would never reach; outer scopes
never match so shadowing still declares fresh. Reported-absent
stubs mark their symbols, so later uses conclude invalid instead
of deferring while polymorphic and forwarded names keep
deferring for retry. A lone procedure
literal carries its own type row through the shared procedure-type
entry, so callers check against the recorded type; annotated
declarations keep their annotation and generics stay untyped.
Truly absent
signature names report once and stub to type 0 so the procedure
still records and its body still checks; declared-but-untyped
dependencies defer for retry. A resolved value used as a signature type reports
the value-used-as-type finding rather than being treated as an absent name.
During body signature checking, earlier parameters are visible to later type
expressions. If a type name resolves to one of those values, the ordinary
value-used-as-type finding is reported; a parameter is not visible in its own
type or in an earlier parameter type. Composite types use the same lookup.
For a file-scope procedure-type declaration, the first absent or non-type
signature name reports at its type-use span, as does the first such name in
each independently resolvable parameter. A named dependency still awaiting
resolution defers; a recursive reference to the declaration keeps its existing
path. For the implicit context name, the enclosing procedure type's convention
chooses the context-specific finding.
For a parameter whose entire type is an unresolved bare name, directly written
nil, boolean, or decimal integer defaults are evaluated in file scope and, when
valid, report their assignment to the invalid type at the ungrouped value span.
Pointer and other composite type failures do not use that invalid-type rule.
Other bare default names follow the same path unless they name `context`; an
earlier parameter with a resolved type supplies a typed runtime operand, while
an earlier parameter whose bare type name failed reports the parameter-reference
finding. An absent name reports its own use error, and a type value reports the
ambiguous-expression finding.
A resolved value used as a file or local declaration annotation reports the
same finding at the type name. A file initializer with an unresolved annotation
still evaluates without a conversion goal, retaining independent
findings and deferring unresolved value dependencies. If a variable initializer
evaluates directly to a type, its ambiguous-type expression finding is retained.
Parenthesized type-name spellings omit trivia while the diagnostic span retains
the complete original expression.
Pointer chains ending in a name retain the ambiguous type-expression finding
when expression evaluation produces a type shape. Their rendered spellings omit
trivia and preserve written parentheses; the primary span retains the expression.
For a constant initializer that is a bare or parenthesized type name, the
resolved type is rendered and its type-value finding is reported at that name.
When a constant initializer is a pointer chain to a resolvable bare or
parenthesized type name, its resolved pointer type is reported at the outer
pointer expression.
If that pointer expression has already produced an invalid pointer-type
spelling and its terminal name has an error, its constant-type finding is also
reported at the outer pointer expression for undeclared names and the file-scope
`nil`, `context`, and blank-name findings.
For a pointer chain ending in a resolved constant or procedure value name, the
initializer's type-value and value-used-as-type findings are reported without
first treating the pointer expression as a value. Variables retain expression
checking. Unshadowed boolean names follow the same recovery.
Pointer chains ending in an integer, single-line string, raw string, or rune
literal of at most 128 source bytes, or a float or imaginary literal of at most
18 source bytes, check the literal and report its type-use finding alongside
the initializer finding. Imaginary literals use the numeric decoder without
materializing a numeric constant.
An unshadowed parenthesized `nil` used as a pointer element reports its
type-use finding on the inner name, without changing the enclosing type span.
A procedure value used as its own signature
type reports the value-used-as-type finding at the name, including through
supported pointer and slice wrappers. A bare self type also retains a
`#no_capture` finding, and `#any_int` on renderable self-containing parameter
types retains its invalid-type finding. Direct dynamic-array parameters whose
element names the enclosing procedure report the type-use finding, with or
without an `#any_int` prefix. A result type shadowed by a failed bare
self-typed parameter reports the failed-type shape, while a parameter whose
composite type contains self retains the value-used-as-type shape. Nested procedure literals walk through the same entry with a
boundary walker parented to the enclosing body scope: labels, loops,
results, and declarations start empty so branches and returns bind
inside; lookup past the nested members scope hides outer variables
while sibling and self procedures, other constants, and package
names keep resolving, and outer variables report undeclared; the
literal name itself still declares untyped in the enclosing walk. Deferred declarations report at the `defer` span while deferred calls
and assignments check through the ordinary entries; deferred blocks
walk in a child scope with loop and switch depth reset, so
unlabeled branches answer misplaced, labeled branches report,
and returns report; control statements stay silent while a callee
nothing declares reports through the ordinary use entry, since it
can never resolve on a later pass, except a missed callee spelling
a builtin type, which converts through the shared conversion entry.
Direct calls branch on the invalid-kind result count into the
non-procedure callee shape, except type names, which convert through
the same conversion entry (polymorphic variables keep the unchecked
path), and procedure groups, which trial. Assertion builtins
(`assert`, `panic`, `unreachable`, `ensure`, `unimplemented`)
with no shadowing declaration
check through their own checker against hidden procedure types
with recorded defaults for the optional parameters, so `assert`
and `ensure` take `condition, message, loc` and `panic` and
`unimplemented` take `message,
loc` while `unreachable` takes none; the location goal spells
`Source_Code_Location` explicitly. A positional argument after
a named one reports the mixture shape without evaluating;
overflow reports the reference range shape (`1..=3`, `1..=2`,
bare `0`) at the whole call, evaluating arguments for their
own findings first except for `unreachable`, which never
evaluates; `unreachable` with arguments also reports the
result-use shape. `ensure` checks like `assert` (never diverges)
and `unimplemented` checks like `panic` (diverges, `0..=2`
range). Everything else checks through the shared
call entry, so missing, unknown, duplicate, and conversion
findings match the ordinary shapes, including fanned-out
multi-result arguments. Void answers carry the callee type for
the value-use path; clean `panic`, `unreachable`, and
`unimplemented` calls
diverge bare statements and complete `Diverge`, while every
value position takes the ordinary void-use shape instead.
Type-layout queries (`size_of`, `align_of`) with no shadowing
declaration check through their own checker: arities other than
one report at the closing parenthesis point, a lone named
argument reports the field-value shape at the whole call, and
each argument mixing named and positional form reports the
mixture shape at its own span, all without evaluating; clean
single positional arguments evaluate to a type or typed value
with untyped constants defaulting to their implicit type (rune
literals take `i32`), answer the target extent as an untyped
integer constant, and carry the builtin name so bare uses
report result-use. Layout failures and missing primitive
tables keep the unchecked path. A direct array type operand resolves
through the type resolver before its extent is computed. Length and capacity queries
(`len`, `cap`) share the call shapes and the builtin name, then
check domains of their own: strings, slices (length only),
fixed arrays with known counts, dynamic arrays, maps, and
constant strings answer through the shared entry, with
fixed-array and constant-string lengths answering untyped and
every other sized value the typed integer goal; anything else
reports the unsupported shape at the whole call, suggesting
`card` for bit sets. Offset queries (`offset_of` with one or two
arguments, `offset_of_by_string`) share the call shapes and the
builtin name, then locate one named field: the type argument must
be a type (parenthesized non-types report expected, identifiers
and boolean or nil constants report used-as-type, everything else
reports not-a-type), single-argument calls must select a single
field from a value (other shapes report invalid, chains report
chained, type bases report not-an-expression), field arguments
must be identifiers (or constant non-empty strings for
`offset_of_by_string`), and lookups follow `using` promotion with
cumulative offsets; pointer crossings report embedded while
anything unresolvable reports missing with close-field
suggestions. Clean answers take the typed `uintptr` goal as a
constant. Reflection queries (`type_info_of`) share the call
shapes and the builtin name, then check their argument is a type
or a typeid value, reporting the expected shape otherwise; clean
answers take the hidden `^Type_Info` goal naming the runtime
type information. Math builtins (`min`, `max`, `clamp`, `abs`)
with no shadowing declaration share the call shapes and the
builtin name, then check through their own checker: `clamp`
counts other than three report before evaluating while `min`
and `max` count through the checker (none reports the expected
shape, one reports the two-or-more shape), evaluation stops at
the first failed argument, and any failure poisons; clean
answers carry the call spelling. The implicit `context` value never declares:
value, target, and callee uses with no shadowing declaration
answer the hidden `Context` goal (runtime fields over hidden
nominals with `user_index` as a plain integer, spelling
`Context`) in procedures carrying one, report the
only-allowed-within shape at file scope and the not-defined
shape in procedures without one, and type positions report the
not-a-type shape in procedures carrying one instead; selectors,
calls, conversions, and assignments flow through the shared
entries from the answered operand. Selectors and subscripts
render their base domain from the checked type (nominal names,
structural anonymous structs, pointers, arrays) and locate
missing fields at the base expression; the procedure
declared-by shape keeps the whole span. `nil` call arguments
carry an explicit marker so conversion sees the untyped nil
instead of an empty operand. Signature defaults
evaluate with the declared procedure's own `context`.
Conversion calls check
missing and extra arguments at the whole call and mixtures at the
first divergent argument without evaluating; a lone `field = value`
reports at the whole call, then its value still evaluates and
converts. Single values gate void calls through the compound
value-use shape and multi-result calls through the N-valued shape at
the value span, then convert through the shared cast checker,
answering the goal type with any folded constant; union goals
convert with declaration-style diagnostics instead, answering
clean fits and reporting ambiguous, close, and rejected shapes
with the nominal goal spelling. Parenthesized
expressions answer the inner value spelled as written, so diagnostics
quote the source shape while folds stay canonical. Binary expressions
pass both operand spellings and spans into the operator checker, so
conversion findings locate the converting operand. Comparisons with
a `nil` side route through the nil comparator instead, which
reports the reference diagnostics or answers the boolean type;
every other operator with a `nil` side routes through the nil
arithmetic entry, which reports the convert, mismatch,
numeric-only, or shift-count shape. Unary operators with a
`nil` side route through the nil unary entry, which reports
the sign, boolean-only, or complement shape at a point at
the operator; address and dereference keep their own
checkers. A previous
statement's finding never suppresses the current annotated
declaration: values always evaluate, and missing annotation types
still evaluate theirs for follow-on findings before declaring
untyped. Only the statement's own deferral or a tool failure skips
its value. Shared result
declarations expand per name everywhere they count: the procedure
type records one result symbol per name, result counts and per-name
type slots expand the same way, so `-> (a, b: int)` binds two
results for returns, calls, and assignments. Multi-value body declarations,
assignments, and returns copy each nonempty folded spelling into walk-owned
scratch before evaluating the next value. The copy lives through expansion and
checking; allocation failure reports the ordinary capacity error. Return values convert against the single result
type with arity checked first, while bare returns fill named
results and report against one unnamed result. In a one-to-one return list
whose count matches the result count, an operand whose own evaluation reported
only undeclared names starting at its unwrapped value position remains poisoned
while independent sibling conversions still check. Unreported typeless failures,
expanded lists, and arity mismatches keep the existing guard. Void values
report with no results expected while unresolvable result
types keep the evaluation-only path. Struct composites resolve
their type and walk entries in order with the first entry setting
the keyed or positional mode: minority entries report mixture and
drop, positional entries after mixture report separately, and
accepted values evaluate and convert in order with positional
arity checked at the end; keyed call entries gate void and
multi-result calls at the value span without converting, while
positional call entries splice results in order. Type-expression
heads that never evaluate as values resolve their type directly
so array, slice, and map literals still check entries: fixed
arrays convert positional values toward the element type with
per-entry bounds, whole-literal short counts, constant-integer
designators with entry-span bounds and repeats, and poisoned
entries filling their slots while later entries keep checking;
sized-zero arrays check positional scalar identifier, grouping, unary sign,
and arithmetic entries with literal or identifier leaves within a depth of 16.
For those shapes the bounds finding precedes evaluation: an error at the same first byte is
replaced by the bounds finding, but later-position findings and warnings remain.
An unbound, non-type identifier called with no arguments also takes this
precedence path, including builtin calls without declared shadowing; void-use
errors at the same entry start do not replace the bounds finding. Type-valued,
declared-but-untyped, or conditionally pending identifiers, other calls,
comparisons, and other shapes retain their existing handling. The precedence scope is restored after
each entry; a previously emitted competing error is retained on retry rather
than publishing both. Single-element bare composite defaults in this subset
render their expression without source trivia in signature diagnostics.
Outside procedure defaults, a direct unary `!` of an integer or rune
literal also uses the bounds finding and attaches any same-site unary suggestion notes to it.
A direct singleton integer-array procedure default follows the same rule and
retains the invalid entry's constant classification; other defaults do not.
Nested and other unary forms retain their existing handling; notes are copied
into the check-owned diagnostic pool and do not duplicate on retries.
slices check the same without counts; maps convert keys and
values with positional entries rejected. Bit-set literals check
entries toward the element type with keyed/range/nil entry shapes
and range-bound checking; clean literals answer the head type and
failed ones poison. Entry checking only
reports findings while clean array, slice, and map literals answer
their head type and failed ones poison, matching the struct tail;
scalar and enumeration goals take
the scalar shapes (empty lists conclude cleanly, valued lists
report at the whole literal) while other composites keep the
unchecked path. Builtin type names answer in value position
like declared type names, so builtin-headed composites
proceed to the scalar shapes. Unresolvable field types still
evaluate but skip conversion. A `#simd` wrapper resolves to its
array operand; a slice operand remains unresolved rather than being
mistaken for a valid SIMD type. Vector literals check with array rules;
simd-specific indexing and literal-arity rules stay with their
owning box. Bare literals elaborate against
the enclosing goal in declarations, assignments, returns, and
positional call arguments; binary comparisons elaborate a bare
side against the other side's typed value, while untyped sides
keep the missing-type shape. Matrix literals check flat
positional values toward the element type with per-entry
bounds, whole-literal short counts, and constant-integer
designators with entry-span bounds and repeats, answering the
matrix type when clean and poisoning when failed. Bare union
goals trial each variant in declaration order with rollback:
the unique clean fit answers the union, several fits report
the ambiguous shape, and no fit reports the no-variant shape.
Variable declarations report a type name used as a value with
the assign-a-type shape while aliases keep the established
behavior; call arguments carry the same mark into the existing
call assign-a-type shape. Type assertions evaluate their base
with call gating, then resolve typed destinations or check
inferred ones directly: clean assertions answer the asserted
type with a boolean second result for multi-value positions
(single-value positions take the asserted value, calls never
splice), while failed ones poison. Matrix subscripts evaluate
both bounds with the same gating and deferral as single
indexing, answering the element type with per-bound findings;
single indices on matrices answer a row array.
A valued return, or a bare
return in a void or all-named-results procedure (which fills the
named results), diverges the walk: the next statement reports
the unreachable diagnostic at the return span; direct literal assertion
statements are still checked, and other remaining statements stay unchecked.
Bare returns against unnamed results keep the arity path, which
concludes without completion.
Local variable declarations check each name expression as an identifier while
still checking initializers and retaining valid names from the same declaration.
Conditionals check their conditions and walk their branches. `if`
initializers declare in the statement scope for the condition and
both branches; branch blocks open child scopes while taken `when`
branches keep the enclosing one so their declarations stay visible.
Only the taken `when` branch walks; anything untaken stays
unchecked, and branch returns never diverge the outer walk. Loops
check headers in source order in the loop scope: initializers,
conditions, and posts, numeric-range bounds gated per bound with
integer names declared, stopping at the first failed bound, or
iteration bindings answered through the loop header with only
bound names declared (bit sets clamp to one binding with further
names reported and undeclared). Header diagnostics strip
parentheses for spans and spellings. Types never iterate:
non-enum type operands report the type-shape and abort. Three-part post statements must be simple:
declarations report there while anything else keeps its own path.
A lone binding that names a visible variable whose type matches
the membership-test operand reports the membership-ambiguity
shape. Void call iterables report once while
multi-result calls splat results into names; reported or poisoned
headers leave names undeclared while their bodies still walk. Bodies walk one scope
deeper with the loop depth held; unlabeled breaks and continues
validate against it and diverge, while anything labeled or
misplaced reports without diverging. Only unconditional loops
inherit completion. Switches check the header, unwrapped from
its value wrapper, in source order in a dedicated scope, then
walk each case body one scope deeper: absent bodies walk as
empty while present ones walk normally, case values convert
through the semantic switch entry with duplicates and extra
defaults reported there, and fallthrough keeps only non-final
cases open. Gated tags still check cases when the operand type
survived; typeless tags stay silent instead of cascading. A switch completes only with a default and every
case completing. Type switches check the header in source order
in a dedicated scope, then resolve each case item to a variant
type or `nil` through the semantic type-switch entry with
exactly one binding name before `in` and
unknown variants, repeats, and uncovered variants reported
there; each case body walks one scope deeper with the binding
declared at its clause type, `fallthrough` reports, and the
statement never completes. `#partial` over a type switch walks
with exhaustiveness suppressed; `#partial` over a value switch
requires an enum tag (other tags report at the tag, tagless
switches at the body open) and otherwise checks like a plain
switch. `#reverse` walks its loop with input and body checking
intact: range headers report at the `for` keyword over a clean
header only, and map iterables report there once classified.
Three-part loops and other control attachments keep the unchecked
path. Labeled statements
declare the label, report repeats and blank names, and walk the
attached loop, switch, type switch, conditional, or block with
the label pushed; other attachments keep the unchecked path. A labeled
block walks in a child scope, so its declarations stay inside,
and it never diverges the outer walk: statements after the block
always run again. Labeled breaks and continues resolve
against the enclosing labels first, then scope names, and
diverge on success; unresolved labeled branches report through
the ordinary use entry and still diverge, so later statements
report unreachable exactly like resolved ones. Branch statement trees accumulate in
walk-owned storage for completion. Optional-result exits
(`or_else`, `or_return`, `or_break`, `or_continue`) evaluate
through the or-exit entry: operands must be two-result calls
with a boolean (or, for `or_else`, nilable) last result,
`or_return` answers the enclosing result shape, and labeled
`or_break`/`or_continue` resolve against enclosing labels then
scope names. The walk mirrors loop, switch, defer, and inline
depths plus the result snapshot per procedure for containment;
`or_return` checks its operand and enclosing result shape before reporting
that it occurs in a defer statement.
Unlabeled `or_break` and `or_continue` in defer check their operand before
the defer finding and independently report a missing enclosing construct.
Labeled exits in defer report at the label after operand checking; poisoned
operands keep their own findings without a label finding.
An invalid optional-result type still checks branch containment or label
resolution; a void or poisoned operand stops before those checks.
An invalid optional-result type in `or_else` also checks its fallback, reporting
a void call, uncontextualized implicit selector, or a type used as a value but
not gating multi-result calls, without attempting conversion to an unavailable
result type. A diverging fallback does not produce a void-value finding.
An untyped boolean or typed boolean, pointer, raw pointer, cstring, slice, map,
procedure, any, typeid, enum, or bit-set operand checks that fallback before a
no-value finding.
Comparison and logical-negation results retain their flexible untyped-boolean
spelling in the no-value finding, including for runtime operands.
A distinct wrapper over those supported types preserves its declared name.
A failed fallback in a constant initializer retains its invalid-declaration finding.
Literal `nil` reports the untyped-nil optional-result diagnostic. For local
constants, a leading optional-result diagnostic suppresses the follow-on
invalid-declaration finding while nested failures retain it.
Single-value `or_else` statements with a clean diverging fallback conclude
without an unused-value finding; nondiverging fallbacks report no-value, and
failed fallbacks also report the unused expression. Valued pair forms report
unused in statement position, including when a fallback fails or diverges. A
nondiverging void fallback also reports its invalid value use, and failed
fallback conversions retain both findings. Assertion builtins check `or_else` fallbacks
through their own checker, so erroneous calls poison like any
other fallback while clean diverging calls answer the first
result type in value positions. These forms never diverge the
walk: the false branch exits while the true edge carries on, so
completion sees them as plain code.
Fallback conversions use `or_else`-specific typed mismatch wording and retain
the reference hint for an untyped false value converted to an integer. Eligible
addressable fallback values retain the address-taking suggestion. Numeric zero
fallbacks for pointer-like results suggest `nil`.
Constant equality and inequality fallback results use untyped union conversion,
with any enclosing parentheses excluded from conversion findings.
A type-valued fallback reports that it is not an expression; a multi-result
fallback reports its arity, and statement forms also report the unused exit.
An implicit selector directly used as a fallback for an integer, float, boolean,
string, pointer, slice, map, array, struct, any, typeid, or procedure first
result reports the invalid contextual type at its name.
Distinct wrappers preserve their own spelling for these findings, including
distinct bit sets, while distinct enums keep enum selector behavior.
An enum-valued optional result resolves direct implicit fallback members in that
enum, retaining their type and constant; unknown members report at the name with
close-name notes and an unused finding in statement context.
A union-valued result accepts a direct implicit selector only when exactly one
enum variant defines it; no match or an ambiguity reports the union's invalid
selector type at the member name. Distinct unions retain their declared spelling.
Its diagnostic spelling joins the dot and name even when whitespace separates them.
Uncontextualized selectors in invalid calls and fallbacks use the same dot/name
spelling while preserving the name's original source span.
Parenthesized failed `or_else` statements report the whole grouped expression as
unused, including in deferred statements.
Invalid nil or missing-cast operands in `or_else` statements also report unused;
their source spans preserve the leading caret and trailing assertion conventions.
The first statement outside the checked shapes aborts the walk with
no findings, so deeper control flow never misreports. Checking-policy
wrappers (`#bounds_check`, `#no_bounds_check`, `#type_assert`,
`#no_type_assert`) walk their attached statement instead: bounds
wrappers set the check state's bound policy around the walk so
nesting resolves innermost-first while siblings keep their own,
blocks walk in a child scope like bare blocks, and single
statements carry their completion; type-assertion wrappers walk
transparently. Calls,
indexing, slicing, and selection inside bodies answer through the
same file-level entry points, and forward file references resolve
across fixpoint passes. Unlisted shapes keep the silent unchecked
path.

Call-policy directives retain hash/name/call provenance as statement or value
wrappers with exact source/span/full-stream association. Decoded call literals
use authentic origins into independent caller buffers that survive source/tree/
scratch cleanup; literal findings remain independent of grammar success. Semantic
checking resolves convention validity, tail-call applicability, call identity,
and evaluation timing. Directive spelling alone decides no inlining, retention,
effect, or removal permission before lowering or default DCE.

Unroll bodies retain argument, binding, input, body, and nested-region roles as a
distinct iteration artifact. The driver associates it with its original body range
without sharing tree-local IDs or inferring an expansion schedule. Argument/bound/
body literals decode through authentic origins into independent caller buffers
that survive source/tree/scratch cleanup. Grammar and literal findings remain
separate from amount/argument policy, constant intervals, collection capability,
generic instantiation, and unroll-specific branch validation. Unroll headers
check like `for` headers with bindings declared from the same iteration entry,
except inputs restrict to arrays, strings, and enums (multi-result
calls take the single-value shape instead of splatting); rejected
inputs report at the input, then `for`-valid inputs continue so
names declare and bodies walk, while invalid ones skip the body;
amounts validate before the header with all findings preserved. Bodies walk
without holding loop depth under an inline marker, so unlabeled `break` and
`continue` report the inline restriction while labeled branches resolve to
enclosing labels. Required checking
of empty inputs/bodies, one-time input evaluation, iteration values/indices, defer
effects, traps, and roots must remain explicit before expansion or default DCE.

Foreign declarations and attributed attachments are retained in the file tree.
Import paths preserve ordered expression syntax and authentic origins for separate
literal decoding into caller-owned bytes. Literal success does not prove
constant-string or path-policy validity.
Required checking of unused signatures and library paths remains distinct from
emission reachability. Imports can be omitted from linking when their symbols
are unused under the selected policy; the spelling 'foreign' supplies neither
unconditional retention nor permission to skip validation. Library/path resolution,
scope, conventions, target ABI, symbol names, address escapes, effects/traps, and
roots/dependencies must be explicit before lowering or default reachability/DCE.
Named blocks match their library name against the file's foreign imports
(order-independent); missing libraries report the ordinary undeclared shape
at the name, and ordinary resolved values, types, and plain imports report the
cannot-be-used-as-a-library shape there. A procedure-local binding shadows a
file-level library import. Anonymous and blank blocks skip matching. Library
name findings do not suppress independent checking of the block's declarations
or cause later uses of those declarations to appear undeclared. File-scope block
headers are checked as fixpoint obligations after direct declarations and the
available selection attempts, so later foreign declarations can supply their names. Their
borrowed names and spans live only through the check; header obligations do not
increase declaration or checked-declaration counts. Procedure-local headers keep
their lexical walk scope. Direct foreign imports register during the declaration
scan before any block is matched. An evaluated identifier or unresolved type name
that denotes a foreign import reports its library-use error unless a local binding
shadows it; the operand is poisoned so enclosing checks do not invent a value.
An unannotated file-scope constant binding to a library or another such alias
records its symbol as a library alias without evaluating it as a value.
Parentheses are transparent; alias chains defer until their target is known. A
later value or unresolved type use reports at the written alias name, while a
foreign block can use the alias as its library. Alias bookkeeping is owned by one
check call and is not an output or a reachability proof.
An attributed unannotated file-scope procedure or library alias reports the
constant-alias attribute error at the last written attribute group, then
retains the alias for later checking. For this shape only, `private` entries
still validate and require a direct string literal when given a value; other
attribute entries do not add findings or evaluate their values. Literal
constants and type aliases keep their ordinary attribute policy. Once attribute
checking completes, a resolved alias binds through its previously resolved
symbol instead of reparsing its value; unresolved procedure types retain the
ordinary parse and retry path. The borrowed syntax does not outlive the check.
The same attribute rule applies to eligible unannotated local procedure and
library aliases, with an additional non-file `private` finding at the local
declaration. Local library alias hoisting includes attributed declarations,
so forward library aliases and foreign headers keep their lexical bindings.
An unannotated single-name local constant initialized by a resolved procedure
name binds the same procedure type, so later aliases and calls use ordinary
procedure checking. The existing constant-hoisting fixpoint resolves direct
forward chains when their ultimate procedure type is available, so earlier
calls receive the same checking. This records neither an executable dependency
nor an emission root; cycles and unresolved chains retain the ordinary path.
For a single-name unannotated local constant whose non-generic procedure literal
has a resolved signature, the existing nested-body walk still checks that body.
The resulting local binding retains procedure identity and its signature for
aliases and calls, including when independent body findings were reported. The
constant-hoisting fixpoint resolves eligible signatures before statement checks;
the declaration reuses that type rather than checking the signature again.
Unresolved signatures keep the declaration's ordinary checking path.
This does not establish a dependency or permit emission from that binding.
An unattributed single-name unannotated local constant whose procedure
expression has the `---` marker reports the declaration-level body requirement
at the name point. Polymorphic signatures use the polymorphic wording; an
unknown calling convention reports at the convention point instead. Resolved
non-generic signatures are eligible for the existing constant-hoisting fixpoint,
so earlier and later calls and direct aliases receive independent call checking.
An unknown convention is left to declaration checking without speculative
signature diagnostics; generic and attributed declarations retain their own paths.
In ordinary value positions the same marker reports the literal's signature,
or the tag-specific finding when suffix tags are present; non-generic signature
checking still reports independent findings. Constant declarations and foreign
procedure signatures retain their separate policies.
For a procedure body with at most 64 direct statements, unannotated,
unattributed single-name constant aliases use the same library binding.
Direct-body constants are hoisted before their alias chains are resolved. A
hoisted symbol is reused only by the declaration with the same source span and
scope; nested shadows and distinct redeclarations retain their own symbols.
Ordinary nested blocks use the same direct-constant hoist in their lexical scope;
selected `when` blocks use the enclosing scope after selection. Deferred blocks
keep their statement-order lookup. Inactive branches are not hoisted or checked.
Value- and type-switch case bodies use the same hoist in each case's own scope,
after any type-switch binding is installed. Cases inside deferred blocks retain
statement-order lookup; declarations never leak into sibling cases.
Constant lookup skips typed
same-scope runtime variables, but not outer variables. A pending file constant
defers this path only when its direct-name chain can be followed to a known
library; cycles and other expressions keep ordinary checking. Retained syntax is
used when available, and standalone parsing keeps its existing failure policy.
Duplicate named imports report at each repeated name with
the first as a label after import paths settle; a single-form invalid-path
syntax error suppresses those duplicate findings. Taken declarations check like ordinary ones: signature-only
procedures resolve their procedure type with no body walk (signatures check
even when unused), variables declare by type with no value, calls and other
non-declaration statements stay unchecked, and nested `when` selections
recurse. Rejected shapes report the reference wordings and conclude without
declaring: procedures with bodies, defaulted variables, bare procedure
types (with the `---` note), and non-procedure non-variable values. Brace-list
import paths check to constant strings with `when` conditionals selecting
structurally; header shapes remain file-parser findings. Single-form
paths validate like list slots; empty decoded paths report the invalid-path
wording at the whole import statement (with the `Syntax Error:` prefix only
in single form), while non-string slots keep the written-spelling finding
at the path. Attributed foreign declarations validate through the foreign
attribute policy before shape handling: signatures, bodies, and variables
recognize entries while rejected shapes report every entry unknown.
`linkage` validates its four kinds at the entry name (refusing `internal`
on foreign procedures at the declared name); `link_name` refuses empties
at its name; `export` is refused on foreign procedures at the procedure
type; `thread_local` checks its five models; `static` reports its
parameter and global findings; procedure-only names report unknown on
variables; `private`/`require` check their values; `init`/`fini`/`test`
follow file applicability with duplicate/private-test rules shared.
Signature-dependent rules run after the procedure type resolves:
empty-signature `init`/`fini` with contextless convention (rendering the
resolved signature with its suggestion note), and void
`require_results` (retracting the call-site flag so only the not-needed
finding reports). Foreign signatures default an absent convention to
`"c"`, matching the reference stored type. Procedure
bodies check foreign blocks inline in the walk scope: file imports match
across scopes, taken declarations declare through the body-name entry
with signature and variable checking but no body walks, taken calls
stay unchecked, and taken direct control statements report the
reference wording (whole single-line statements, one-byte points for
multiline ones). Nested selections recurse with pending-name
registration for later uses; deferred dependencies retry the walk.
Foreign regions nested under procedure bodies retain procedure placement.
File-level foreign signatures reuse their retained type subtree when eligible;
otherwise they and procedure-body foreign variables and signatures use the
same standalone type-parse path. It borrows the snapshot,
tokens, workspace and scratch nodes for the call, rejects parser errors,
ignores already-published warnings, and returns scratch nodes only until the next parse. Its fixed
eight-message buffer and existing failure behavior are unchanged.

The file tree retains the foreign body and its enclosing placement.
Direct-item grammar, placement findings, selected 'when' semantics, declaration
policy, literal values, nested procedure-body regions, and symbol/library/ABI
obligations remain distinct. All branches retain syntax; a literal condition grants
no pruning or diagnostic permission. The reference can leave non-declaration items
inside foreign 'when' unchecked, even in an active branch; do not impose ordinary
statement semantics or infer executable effects from written syntax alone.

Attribute and body literals decode through authentic raw origins into caller-owned
buffers. Tree-local IDs cannot cross artifact owners; decoded buffers have
independent lifetimes. Syntax cannot authorize semantic success, library retention,
root creation, or default DCE removal.

Procedure signatures retain their body syntax. A clean signature never
authorizes compilation of its body. Type-name resolution checks
visible declarations before falling back to builtin types; pending and non-type
bindings retain their ordinary retry and diagnostic obligations. Calling-convention strings
and parameter defaults retain raw origins for separate literal decoding into
caller-owned storage. Convention vocabulary validates at procedure-type
construction quoting the written literal at its token; bodies with the
`none` convention report at the body open and still walk. Every pure type
position (aliases, annotations, parameters, results, fields, composites,
casts, including nested and generic declarations) validates through a
shared subtree walk with the same message, span, and escape decoding;
literals decode before comparison and undecodable spellings stay silent.
The same walk validates matrix dimensions: row and column expressions
evaluate with diagnostics (constant-integer, negativity, width, and
range shapes at the dimension spans), the element checks its
integer/float/complex domain at the column span, the cell product
checks the 64-element cap at the whole type span, and valid shapes
cache their minted type by span so resolution stays pure; pending
dependencies replay through the ordinary undeclared protocol.
Convention findings do not suppress follow-on checking, so poisoned types
may report additional errors where the reference stops at the convention
(documented recovery delta shared with value positions). ABI/convention validity, file feature policy, constness,
foreign body requirements, and result/control-flow checks remain distinct
obligations before semantic use or liveness analysis. File `init`/`fini`
shape and convention rules run after the procedure type resolves (generic
signatures validate from syntactic parts); nested `$` traversal stays a
polymorphism-box obligation.

Parameter prefix entries retain written order, names/hash origins, and declaration
association across nested procedure types. 'using' is an entry in that same ordered
list; structure-field prefixes keep their separate field layout. The driver keeps
prefix diagnostics, literal defaults, body regions, and semantic obligations
independent. A direct dynamic-array `#any_int` parameter whose element is
already independently resolved, including through nested dynamic arrays,
reports its rendered type at the parameter name; other
resolution failures retain their separate recovery path. A prefix diagnostic on a single explicitly named parameter whose
name is not polymorphic spans its full name token in source bytes; shared, unnamed, and
polymorphic parameters retain the first UTF-8 scalar span. Source policy
controls 'using'; semantic checking establishes pointer/
capture constraints, constant arguments, conversions/broadcasting, explicit ABI,
C variadic rules, and required checking timing. Prefix spelling cannot establish
purity, no-capture, address-escape roots, or DCE removal permission. Decoded defaults
and body literals remain in caller storage after artifact/source/scratch cleanup.

Shared-name prefix wrappers retain the distinction between declaration-leading
prefixes, later binding metadata, and the binding itself. Consumers traverse the
documented wrapper roles instead of flattening all name leaves or propagating
every prefix to semantic flags. The selected reference can ignore a later-name
prefix in the first declaration while rejecting it in a subsequent declaration.
Preserve source findings, applicability/checking provenance, independent body
regions, and literal ownership before lowering or default reachability/DCE.

Body attributes retain ordered metadata separately from the attached declaration
and its binding names. Attribute values decode through authentic raw origins into
independent caller buffers. Body artifacts retain exact source/span/full-stream
association and their own IDs; releasing the outer tree cannot alter them.
Attribute checking (`SEM032`) unwraps attachment layers through checking
statements to the attached local declaration, then validates entries in
written order: unknown names report, duplicates report at the second
entry within one group and at the first entry across chained groups,
and each known name checks its value shape (string/boolean/none),
scope, and target applicability (procedure, file variable, constant,
or body local). `private` on locals and `test` combinations, file
`static` globals, `static`/`thread_local` combinations, `init`/`fini`
conventions and arities, `require_results` result presence, and
`link`/`deprecated`/`disabled` values all report at entry, value, or
declaration spans per the reference. Required-result and deprecation
policy records per procedure symbol: bare and deferred calls to
flagged procedures report the must-handle error or the deprecation
warning at the call, while handled positions (assignments,
conditions, arguments, returns) and procedure-valued variables stay
silent. Unused generic bodies skip instantiation-dependent attribute
findings until instantiation walks them. Context checks such as deferred-
declaration restrictions account for the attribute wrapper. Written metadata
cannot supply roots, retention, purity, or DCE permission. Custom
attributes stay rejected without configured `-custom-attribute` flags,
which the check command does not accept yet. File trees use the
same ordered metadata roles under an attachment wrapper, with ordinary
value/import declarations or a whole foreign region. File value and
import declarations validate with the same entry rules; import
attributes always report unknown, and foreign-region attribute
applicability stays with foreign policy. Attribute entry values remain
`Value_Region` children. A retained file tree supplies their parsed expression
children. The driver does not reuse IDs across trees, flatten metadata names
into bindings, or treat structural success as semantic success. Foreign and
complete file/package policy remain separate. Required diagnostics, literal
errors, nested bodies, effects/traps, and address escapes
remain independent of apparent declaration use and observation settings.

Polymorphic names/patterns, typeid specializations, and constraint lists retain
source roles without resolved bindings or instances. The driver preserves every
body region and separates syntax/declaration diagnostics from checks required
when a generic procedure is instantiated. Required checking cannot be inferred
from liveness alone, and unused bodies must not automatically receive every
instantiation-dependent semantic check. Constraint/default literals decode through
raw origins into caller storage. Discharging a body region creates a distinct
artifact associated by source/range; it does not establish a valid specialization,
clear prior findings, or authorize default DCE removal.

Record headers retain parameter defaults, specialization syntax, and constraints;
unnamed fields retain types without fabricated source names. The driver preserves
their findings, nested body regions, raw origins, and independently owned decoded
literal buffers. Required declaration/default checks and instantiated field/type/
constraint checks remain separate from liveness and layout. Unused record syntax
and all written initializer effects must remain available until semantic analysis
establishes valid specializations, dependencies, and retention decisions.

Specialized type artifacts distinguish matrix dimensions, bit-set domains/backing
types, and bit-field types/widths/tags. The driver retains omitted annotation
operands as semantic obligations, alongside all source findings and nested regions.
Literal leaves decode through authentic raw origins into independent caller
storage. Constant evaluation, permitted types, packing/layout, instantiated checks,
and required declaration checks remain separate from default liveness; initializer
effects and invalid unused ordinary types cannot be discarded by apparent usage.

Procedure groups retain the `proc` operator and ordered entry expressions with
exact source/span/full-stream association and authentic raw origins. Overload
identity, membership validity, call mapping, and declaration/instantiation
checking timing remain separate semantic obligations; spelling alone grants no
retention or removal permission before lowering or default DCE. A group
declaration additionally records its ordered entries (node kind, span,
identifier text, resolved symbol) and collapsed member symbols (first
occurrence wins; nothing concludes the group itself). Only constant
declarations are legal group positions: any other evaluated group
reports the illegal-use shape (`SEM030`) and skips member
validation, while empty groups always report the empty shape at
the `proc` keyword. A post-pass validation reports each entry in
source order: non-identifier entries report the entity shape with
the reference kind noun (calls, literals, parentheses, procedure
literals located zero-width, unary, binary; anything else keeps
the grammar's eager finding), boolean keywords and nil report the
procedure entity shape, undeclared names report through the
ordinary use path, generic and procedure members route, members
naming another legal group report the identifier shape, later
duplicate occurrences report the previous-use shape, variable
members report the got-type shape with the rendered member type
(unrenderable types keep the entity shape), shape-duplicated
overloads report the duplicate shapes with previous notes while
routing collapses to the first shape, and unknowable, selector,
and other entities stay on their existing paths. A call whose callee is untyped and resolves to
exactly one group member of a legal declaration remaps to that
member under the group name and falls through the unchanged
direct or generic call paths with inference, instantiation, and
body walks; anything else keeps the unchecked path. A call with
several members trials the concrete members with rendered
signatures (defaulted and composite members included) alongside
silently triaged generics (arity pre-checks block, lengthful
records stay blocked, length-free records infer into discard
buffers: clean, failed, or blocked), carrying the winning
procedure type for result fan-out exactly like a direct call;
generic winners finish through the shared inferred path with
instantiation walks. Generic signatures render from the record
(`$` patterns verbatim, polymorphic results by bare name). The
no-match diagnostic lists the display-filtered members while the
declaration error stays with validation.

File-level `when` selections retain conditions as `Value_Region` obligations
under `Condition` wrappers with exact source/span/full-stream association.
The driver borrows a condition expression from a complete retained file tree,
or discharges it through the ordinary expression entry without range permission
into a separate artifact with its own IDs and findings, decoding leaves through authentic raw origins into caller-owned
buffers. Selection evaluates the condition through the shared evaluator in
the file scope and checks only the taken branch's declarations (then, else,
chained `else when`, `do` bodies, and nested selections alike); untaken
branches contribute nothing, so same-name declarations across branches are
legal and uses of untaken names report the ordinary undeclared shape at the
use. Non-constant and non-boolean conditions report the shared checker
wordings and discard every branch. Conditions over untyped dependencies
defer for a later attempt; anything unselectable keeps the unchecked path
with no findings. Branch declaration regions, foreign regions, and nested
selections keep their existing entries and obligations. Required checking on
taken branches, selection, initialization, and retention remain distinct from
emission reachability.

Owned package inputs assemble caller-supplied files without filesystem
access. `assemble_package` borrows snapshots, token streams, and file-tree
nodes, decodes import paths into a caller text pool, and records imports,
internal edges, and findings in caller arrays with caller trail and path
scratch. Clause consistency is enforced per directory, duplicates only on
locally certain collisions (repeated explicit aliases, repeated unnamed
paths), and cycles by deterministic per-file depth-first search over
lexically resolved relative imports. Unused and external imports are never
errors; derived-name collisions across distinct paths, path existence, and
loading stay downstream. Lookup is pure string matching over supplied paths.
`inspect_package_file` borrows one parsed file and caller arrays for the
call, returns its borrowed package name and decoded imports in caller storage,
and does not diagnose duplicate imports or cycles. Its findings cover import
literal decoding; buffer exhaustion sets `capacity_exceeded`. It allocates
nothing, retains nothing, and is deterministic.

File and build-tag selection evaluates `#+build` constraints against an
injected target configuration with no filesystem access.
`select_source_filename` borrows a filename, configured suffix, and explicit
target words for the call and allocates nothing. It excludes hidden names
other than the suffix itself and applies recognized final OS or architecture
suffixes, plus an immediately preceding suffix of the other kind. Unknown
suffix words have no target meaning; test-suffixed files are selected.
`select_package_files` reads file-tag text through authentic token spans,
parses comma-separated alternatives with space-separated OS/architecture
conjunctions and all-lines-AND semantics, and records per-file decisions
with build-line counts and the first failing line. Empty alternatives before
a comma hold; a trailing comma adds no alternative. Words hold on equality
with the configured operating system or architecture, except `ignore`,
which never holds even negated, and `bedrock`, which matches the optional
explicit build-mode argument (default false);
unknown words and malformed lines are hard errors. Only tags before the package
clause participate in selection; tags starting with `#+ignore` or `#+test`
exclude the file. Unknown tags report their complete trimmed text and do not
themselves exclude the file. The optional caller-owned text pool retains
constructed messages; tag text, decisions, findings, and message strings live
through caller-buffer reuse, and exhaustion fails closed.
The graph supplies `Request.options.bedrock` to header selection. Selection
borrows these values for the call and retains no additional storage.

Source discovery routes one package directory through the injected
platform capability. `discover_sources` lists, canonicalizes, reads, and
digests regular files in deterministic identity order into caller buffers,
recording the canonical root, per-file identities/contents/digests, skip
counts, truncation, and the first platform failure. Lookup stays pure
string matching inside `assemble_package`; discovery never resolves
imports, crosses directories, or allocates, so cleanup is caller buffer
reuse and I/O failures stay distinguishable from source and configuration
failures. An optional explicit target applies `select_source_filename` before
opening files; without it discovery retains its suffix-only behavior.

`single_file_grammar_source_proven` borrows one `Package_File` and configured
source suffix for the call. It verifies authentic normalized tokens and the
same conservative filename and excluded-token facts as the package proof below,
without requiring a valid file tree or proving an entry or semantic completeness.
It allocates and retains nothing; invalid inputs answer false, deterministically.
Callers may use this result only for source selection, not to authorize checking
success or assume complete diagnostics.

`single_file_package_proven` borrows one `Package_File` with an authentic
file tree and a configured
source suffix for the call. It proves only a narrow set of source facts:
an unqualified filename, no file tags, polymorphic markers, bit-set or using
keywords, or import/foreign tokens, and a direct constant entry declaration
with an ordinary zero-argument, zero-result procedure body. Directive-free
files retain their previous path. For the assertion forms below, the entry must
be the only file declaration and every hash must belong to its body. One proven
form has only direct `#assert()` calls, single named boolean-literal calls,
or calls with `nil`, a boolean, integer, float, rune, string, or raw-string
literal as their first operand and an optional direct string or raw-string
literal as their second, including multiline literals whose contents contain
only printable ASCII, line feeds, carriage returns and tabs. When the first operand is non-boolean,
the ignored second operand may also be an identifier, integer, or rune. Literal
spellings contain no backslash and only printable ASCII except for those
multiline-message whitespace bytes. Call spans contain no non-ASCII bytes or
line breaks outside a multiline message; empty, named, and non-boolean calls
otherwise contain only printable ASCII. Non-boolean literal conditions have at most 1024
bytes of spelling, and float conditions contain no exponent marker.
It also admits a binary `==` or `!=` between single decimal digits separated
from the operator by exactly one space, with the same direct-message restriction.

Alternatively, an ASCII-only source with exactly one direct unannotated local
boolean literal constant and exactly one direct `#assert` of that name, in either
order, is proven. The name is not `_`, `true`, or `false`, is at most
1024 bytes, and the call spelling is printable ASCII. This proof allocates
nothing.

A further ASCII-only proof accepts one direct local variable initialized by a
single decimal digit followed by one `#assert` comparing that same name to a
single decimal digit with `==` or `!=`, separated by single spaces. An optional
message is a single identifier, integer, string, or raw-string token of at most
1024 bytes. The local name is at most 64 bytes, is not reserved, `main`, or
`assert`, and the assertion spelling is printable ASCII without backslashes.
Only semicolons may surround the two statements. This proof allocates nothing.

A separate ASCII-only proof accepts one `int` local initialized with a direct
`#assert(true)` and then used in a blank assignment. Its optional message is a
single printable-ASCII string or raw-string token of at most 1024 bytes with no
backslashes, and the local name has the same restrictions as the runtime
assertion proof. No other statements are accepted; the proof allocates nothing.

A single blank assignment of the bare `#assert` directive is also proven for
ASCII-only source, with optional trailing semicolons and no other statements.

A separate ASCII-only proof accepts an empty
ordinary `main :: proc() {}` and one single-name constant procedure literal
with an empty body and one named parameter. The parameter name is at most 64 bytes
and exactly one `#no_alias`, `#by_ptr`, `#no_capture`, or `#any_int` prefix;
its type is one of `int`, `i32`, `bool`, `b32`, `f32`, `string`, `rawptr`,
`uintptr`, `cstring`, `any`, `typeid`, `^int`, `[^]int`, `[]int`,
`[N]int` with a single decimal digit `N`, or `proc()`.
The same four prefixes accept `[dynamic]T`, `[dynamic]^T`, and
`[dynamic][dynamic]T` when `T` is one of the listed identifier-spelled builtin
types. Other dynamic element forms remain unproven.
The procedure name is at most
64 bytes; either name may match the other but neither may be `_`, `true`, `false`, `nil`,
`context`, or a listed builtin type, and the procedure spelling contains only
printable ASCII. Up to 16 further single-name constant type definitions may use
`^int`, `distinct ^int`, `distinct rawptr`, or `union {^int, rawptr}`. All
file declaration names must be distinct and the additional names obey the same
reserved-name and length restrictions. An unwrapped parameter type may also
name one of those definitions. A parameter type may instead name the enclosing
procedure directly or as the element of one of the listed pointer, slice, or
single-digit array forms. Its procedure name obeys the existing reserved-name
and length restrictions.
The same proof accepts a procedure type with no body instead of the empty
procedure literal, including a single unnamed parameter of the same proven
type forms. Procedure types cannot use the enclosing name as their
parameter type under this proof; recursive type obligations remain separate.
Declarations may appear in any order.
The named parameter of an empty procedure literal may instead infer its type
from a single decimal digit `0` through `9` or an unshadowed direct boolean
literal; no other default expression is covered by this proof, except unshadowed direct `nil` for `#no_alias`, `#by_ptr`,
`#no_capture`, and `#any_int`.
An explicitly typed named parameter of the same procedure literal may have
a direct single-digit integer, boolean, or nil default for any of the four
prefixes. The only proven type spellings for this form are `int`, `i32`,
`bool`, `b32`, `f32`, `string`, `rawptr`, `uintptr`, `cstring`, `any`,
`typeid`, `^int`, `[]int`, `[^]int`, `[2]int`, and `proc()`.
The same direct literal defaults are proven for a prefixed procedure type
declaration only when its named parameter is explicitly `typeid`.
The proof borrows its inputs, allocates nothing, and does not discharge later checking.

These proofs return false for an
invalid stream, incomplete file tree, or any unproven shape; false does not
mean that the source is invalid. The caller must separately establish that
the directory contains exactly one regular source and satisfy every grammar,
literal, semantic, and entry-point obligation before reporting success.

Import search-path resolution maps assembled spellings to directory
identities with no filesystem access. `resolve_imports` anchors relative
spellings at the importing package's canonical root and `collection:rest`
spellings at configured collection directories, cleaning `.`/`..`
lexically and failing absolute spellings, malformed rests, unconfigured
collections, and root escapes closed with findings on the import's own
span. Default names derive from the last path segment, never from the
target's package clause; visibility is not resolved here but checked where
selectors resolve. Existence is proven later by discovering the resolved
directory. Identities borrow the caller pool and names borrow alias or
identity bytes, so cleanup is caller buffer reuse.

Request validation checks injected identity and target policy before any
checking, loading, or lowering. `validate_request` requires display names
and a well-formed source suffix, a complete validated Windows amd64 target description,
and a nonempty set of distinct input
paths, reporting identity, target, and input problems under distinct codes.
Failures classify as configuration or source; I/O, cancellation, and
internal classes exist for the stages that own them. Empty versions stay
legal, output policy belongs to later commands, and validation allocates
nothing, so cleanup on every path is trivially deterministic.

`compose_package`, `compose_source`, and `compose_source_file` resolve their
injected `Build_Config` words to the configured target table and validate it
before source or target use. Empty, unknown, and unconfigured target words
produce a tool failure, not a source finding or success; `compose_source_file`
returns that failure in its `Source_Result` with no read error. The driver
passes the validated description to semantic checking and obtains primitive
extents from its basic-layout data. It never infers target widths from the
compiler host. Direct `check_unit` calls reject an invalid description with
`Bad_Input` before checking or creating a semantic artifact.

The driver walks retained literal leaves, decodes values using authentic raw
origins and caller-owned scratch, and publishes integer, float, text and
multiline literal findings separately from file grammar findings. Invalid
imaginary magnitudes are retained as invalid exact components without publishing
an integer or float finding. When literal findings are present, source-phase
findings are stably ordered by byte position before checking. Unpublished value errors do not
authorize semantic success. Import path validation remains package policy.
The development retained-program probe transfers invalid imaginary components
to semantic checking; the production checking path preserves its existing
failure behavior.
`Asm_Body_Region` and `Asm_Group` nodes remain counted checking obligations
and prevent a complete unit. No assembler is invoked.

Type directives retain ordered hash/name/operand wrappers, with '#type' as a
distinct helper boundary. They remain separate from parameter prefixes and from
resolved layout/ABI policy. The driver keeps constructor findings, nested body
regions, and literal-value findings independent. Bounds decode through authentic
raw origins into caller buffers that survive source/tree/scratch cleanup. Semantic
checking resolves nested policy replacement, constructor applicability, element
types, dimensions, and instantiation timing with an explicit target. Required
constructor checks cannot be skipped because a generic body or branch is unused;
element checks can depend on instantiation. Initializer evaluation and storage
order, effects/traps, address escapes, and roots require explicit semantic evidence
before lowering or default reachability/DCE. Written tags supply no retention or
removal permission.

Aggregate header tags retain names, arguments, source order, and syntax warnings.
The driver publishes every warning even when grammar has no errors, preserves
prior errors independently, and applies explicit warning promotion/presentation
policy. Diagnostic rendering resolves live snapshots into caller-owned bytes;
decoded tag literals have independent caller storage. Constant alignment, layout,
nil policy, declaration/instantiation checking, and default liveness remain distinct
obligations. Required warnings/errors and initializer effects cannot disappear
because the tagged type or a containing generic declaration appears unused.

The body entry point consumes an exact statement-context region into separate
caller-owned nodes/messages, which can form a distinct immutable syntax tree.
The driver associates the original region with the new result by source identity,
full-stream token range, and span. It never interchanges tree-local IDs or mutates
the source artifact/result. A discharged outer region can expose nested procedure
regions that must remain counted. Body source findings, literal values, semantic
scope/arity/effect checks, and remaining grammar obligations all participate in
success. Decoded body literals retain caller storage independently of every tree,
workspace, and source lifetime. Statements after exits remain available for
reference-required diagnostics and later explicit reachability analysis.

Procedure suffix tags stay on the original signature artifact when body grammar
is consumed into a separate tree. Associate policy with bodies through source
identity, full-stream range, and span; IDs remain artifact-local. Tag checking
(`SEM033`) validates optional-result arity (two expanded results), the boolean
second result for `#optional_ok`, the allocator-error second result for
`#optional_allocator_error`, and their mutual exclusion at procedure-type and
result spans; a `---` signature outside a foreign block reports the
foreign-body finding at the declaration. Optional-result calls take their
first result in single-value positions and fan out normally in multi-value
positions. Grammar still owns unknown/duplicate/conflict findings. Required
signature checking can precede generic instantiation even when nested body
checks are deferred: file-level generic signatures validate tags at
declaration, while nested tags in unused generic bodies validate on
instantiation walks. Default liveness
cannot suppress those diagnostics or discard effects/traps based on tag spelling.
Grammar workspace reuse never supplies hidden checking policy to body parsing.

Conditional body artifacts retain all written branches and nested grammar
obligations. A literal condition is not permission for the driver to discard a
branch. Required syntax checking, 'if' semantic checking, selected 'when' semantic
checking/visibility, configured style policy, and subsequent liveness remain
separate obligations. Header and branch literals decode through raw origins into
caller storage independently of artifact/source/scratch cleanup.

Loop body artifacts retain initializer, condition, post, iteration input/bindings,
and body roles without assigning an evaluation schedule. Nested procedure regions
and literal errors remain independent obligations. Numeric-range bound checking,
collection evaluation, defer/continue/post/break effects, branch targets, binding
scope/shadowing, and literal-false body checking require semantic validation before
lowering and default liveness. Decoded loop literals retain caller-owned buffers
independently of body artifacts, source snapshots, and grammar workspace reuse.

Switch artifacts retain all headers, bindings, cases/defaults, and written branch
statements. The driver keeps nested procedure-body regions and literal findings
independent of the outer body's grammar result. Duplicate/default/type-coverage
checks, unmatched-case checking, binding/scope rules, branch targets, case-value
evaluation, and fallthrough/defer/loop effects must be validated before lowering
and default liveness. A literal header or a written default does not authorize
discarding other cases. Switch and case literals decode through raw origins into
caller-owned buffers independently of artifact, source, and scratch lifetimes.

Labeled body artifacts retain declaration/attachment and branch-reference
provenance without binding names or creating control-flow edges. Label namespace,
scope/procedure boundaries, forward visibility, duplicate/blank names, use as a
value, break/continue applicability, and deferred effects require semantic
validation before lowering or default liveness. Nested body obligations remain
counted across labeled constructs. Immutable name/token queries survive source
and workspace release; resolving their bytes/raw origins still requires those
owners. Decoded literals retain independent caller-owned storage.

Reachability and dead-code elimination are default, first-class compiler capabilities in every normal build mode. The driver supplies explicit roots and sequences validated analyses before emission; debug output and optimization level cannot silently disable semantic liveness.

Resolution translates syntax trees into semantic type Handles without
invoking type checking. `resolve_type` matches reference operand spellings
for builtin, integer, and float widths, with `u128`, `i128`, and sized
floating-point forms supported, the sized boolean names `b8`, `b16`, `b32`,
and `b64` resolving to their matching semantic widths, plus the plain `any`, `cstring`, and
`typeid` builtins answering their semantic kinds with no storage. Poly bindings mint one fresh `Poly` per
`$` name per scope via `artifact_poly` and reuse it on later lookups, so
plain `T` and `$T` never collide and separately named variables stay
distinct. Composite spellings resolve recursively; fixed-array dimensions
come from literal `count` when direct, otherwise the resolution fails
closed. Procedure signatures resolve to procedure types with minted
parameter/result scopes holding a variable symbol per name: conventions
record opaquely, defaults never evaluate, results resolve in the
parameter scope, and generic signatures, where clauses, and tags stay
outside with unresolvable parts failing for the caller to defer or
report. Bit-set element domains resolve through the same path when
the parameter holder carries the domain alone or the domain plus
an explicit backing behind its separator: the domain must name a
declared enum type and the backing a sized integer type, while
range domains keep the unchecked path. Widths measure against the
caller's explicit target description (never the compiler host) with
transient bigint temporaries on the caller's scratch, both
borrowed in the resolver state for the call. Resolution is memoryless across invocations, allocates and owns
only its own scratch, and borrows the caller's syntax nodes for the call
duration only. The count binding is additionally answerable by
`resolve_poly_count`. Undeclared, unbound, and composite-expression
failures return typed errors — not findings — with the callee's nodes
outliving this package's return by policy. Child collection caps at
64 children per node; wider lists keep the unchecked path, while `$`
detection scans without a cap so wide lists never misreport as
polymorphic. Body walks append names, blocks, cases, and labels
through the walker's own headers, so cleanup frees the walker's
headers at return: the construction-time locals go stale on the
first reallocation.

Declaration checking owns one semantic artifact per `check_unit` call,
which is why this package imports `core:mem`: the artifact, its
declaration descriptors, and the checker scratch all allocate from the
caller allocator and destroy before return on every path, including
tool failures. The caller retains the file nodes and lends parse, decode, message, label, note,
and text pools; findings copy out in source order per the
diagnostics contract
and the pass never retains them. Checker scratch rides a
declaration-local 64KB stack arena rather than the shared heap:
constant folding runs `big` temporaries, and sharing the heap lets
those temporaries collide with checker-owned blocks (a use-after-free
that zeroes recorded symbols and crashes cleanup). One small rational
fold needs several kilobytes, so the budget covers roughly ten chained
folds; exhaustion fails the declaration as a capacity error, never as
corruption. Cleanup defers sit at `check_unit` function scope: a defer
inside the counting conditional would fire at block exit, freeing the
buffers before use. Names record with uninferred types before values
so forward references resolve across fixpoint passes; inferred types
assign back once values check. Stalled declarations (dependency
cycles, unknowable types), non-generic calls, selectors,
composites, and other unevaluated shapes stay unchecked with no
findings. The nil initializer travels as a value flag into the
semantic declaration checker, which owns the untyped, constant, and
conversion findings. Procedure literals whose signatures declare `$`
variables or `$` names record one generic each: ordered call
parameters with resolved patterns, declared variables in
first-appearance order, the single result type (0 for void;
multi-result keeps the unchecked path), the procedure type, and one
`$N` length dependency per dependent slot with a `[0]` placeholder
pattern, all allocated from
the caller allocator and freed with the unit. The signature-resolution scope
binds each ordinary parameter group after resolving its type, so later
parameter and result types observe earlier values. Polymorphic names and
array-length dependencies retain their separate resolution paths; the stored
procedure parameter scope owns its independently recorded call parameters.
Repeated polymorphic declaration findings use a zero-width primary span at
the repeated identifier and label the first declaration's identifier.
Calls resolving to a
recorded generic materialize `$N` lengths to their bound goals
first, reporting constness at the argument and domain failures at
the declaring length, then evaluate their arguments in order and
answer the instantiated result through the semantic poly call
checker, so arity and conversion findings surface at the call span.
The record also retains the enclosing scope, walked
instantiation hashes, and reported body spans. Each successful
call with evaluated arguments obtains the parsed declaration value
and walks the body inline once per
unique instantiation: slot patterns substitute with the call's
inferred types over the length-materialized parameters, type
variables bind to their inferred types, and findings drain at
the instantiation site. Parser failures remain latched and fail the
enclosing call. Reported spans suppress repeat findings
at already-reported spans across instantiations, first wording
wins; recursion and call retries never re-walk, and a bounded
walk count stops ever-growing instantiations silently.
Uncalled declarations and invalid calls never walk and keep
silent. Parameters, locals, and named results whose substituted
or annotated type still mentions a polymorphic variable declare
untyped, so instantiation-dependent operations defer instead of
misreporting. Calls whose
callee is still untyped defer to a later fixpoint pass. Calls
resolving to a concrete procedure type (including procedure values
held in variables and aliases) evaluate their arguments the same
way and answer the single result through the semantic call
checker; expanded arguments own scratch-stable folded spellings
because later literal decoding reuses the volatile buffers, and
trials recheck after expansion; each argument also carries whether
its expression is addressable (a variable identifier, or a
selector, index, or dereference chain bottoming at one, with no
constant or call result at the leaf; anything else answers false)
for the semantic address-taking hint, computed by a bounded
allocation-free shape walk; polymorphic and otherwise uncountable
callees keep the unchecked path. Failed direct calls keep the
declared result shape except for overflows, which collapse to an
undetermined single value: the driver classifies the failure
silently, keeps the result type and call identity otherwise, and
marks binding failures (missing, unknown, duplicate) so select
bases stay silent and void uses stay silent while `&` keeps its
taken shape and assignments still count. Clean and failed void
and multi-result calls gate through the shared result-use shapes
in value positions.
Direct calls whose callee resolves to a non-procedure type report
the callee finding at the callee span and conclude poisoned,
except type names (which convert) and procedure groups (which
trial); indirect calls do the same for non-procedure callee
values carrying a type or a constant, while type values and
constant-free untyped values keep the unchecked path.
Non-generic procedure literals record constant parameter defaults
evaluated in the parameter scope, so omitted arguments fill them;
each recorded default carries its written source spelling for
candidate signatures (unreadable spellings record empty and render
nothing); unevaluated and non-constant defaults record nothing and
keep the type. Reported conversion failures tombstone with a zero
value instead, so calls skip them silently and the finding stays
single at the declaration; gate, bare-parameter, and non-constant
failures record nothing and calls report the missing argument.
Untyped nil defaults on nilable parameters are recorded as nil defaults after
successful conversion, so omitted arguments fill them as well.
For a file-scope procedure type whose named parameters and optional single
result are `int`, `bool`, or `^int`, direct or grouped decimal integer,
unshadowed boolean, unshadowed nil, and earlier-parameter defaults are checked
and recorded by the same signature path. Calls through the resulting type use
recorded defaults. Other type and default shapes retain their existing handling.
Resolved file-scope names and builtin type names also use this path; type-valued
defaults report the ambiguous-expression finding at the innermost name.
Declared names awaiting evaluation and names pending file selection defer the
type declaration until they settle; invalid and self-referential dependencies
retain their existing handling.
The supported defaults also include bounded unary `+`, `-`, and `!`, and
supported binary expressions. Division and remainder are included only when
the entire default expression contains constant leaves. Other expressions may
also use parameter or resolved runtime value names; type-valued leaves within
operators and unresolved names remain outside this path. Expression traversal
accepts at most 128 nodes and depth 64.
Parameter and result defaults check against their binding types at
declaration with the signature rules, including void and
multi-result gates, bare-parameter and constant requirements, nil
conversion, and the aggregate-goal head.
For a procedure literal parameter whose resolved type is the directly written
`typeid`, including parenthesized spelling, the default is not evaluated or
recorded: the type-parameter default finding uses the inner type span. Prefix
findings, other defaults, and body checking remain independent. Result defaults
and nested `typeid` types use their ordinary rules.
The type-convention walk also reports this finding for direct, non-polymorphic
`typeid` parameters of procedure types, including nested types; repeated walks
do not duplicate the same finding. It does not evaluate their defaults.
Bare compound defaults evaluate with their binding type as the composite goal;
nonconstant-default diagnostics use the innermost compound's span and spelling.
For grouped scalar literal, scalar constant name, scalar constant unary,
binary or call expression, and untyped nil defaults, signature conversion
findings use the innermost expression's span and spelling;
recorded defaults retain their original written spelling. Grouped bare runtime
names also report at the innermost name, with conversion mismatches taking
priority over the parameter-reference error for parameters. Composite
expressions continue through their existing path.
For bounded expression trees of literal or name leaves, parentheses, single
positional-argument calls with identifier callees, pointer type prefixes, `+`, `-`, or `!`,
and supported binary operators, default diagnostic spelling
omits trivia around prefix operators and parentheses and uses one space on each
side of binary operators. Calls omit trivia around their callee and argument.
Traversal accepts at most 128 expression nodes and
depth 64 from the root; unsupported or over-limit shapes keep their source
spelling. Rendering uses call-scoped scratch storage, retains nothing, and
reports allocation exhaustion; the reported span remains the original source span.
For grouped runtime unary, binary, and call expressions, signature findings
and void or multi-result call gates use the innermost expression's span and
spelling; recording still uses the original written default.
Runtime dereference defaults report at the outermost dereference operator,
using the innermost ungrouped dereference expression as the spelling.
Constant division and remainder failures use the divisor expression's complete
source span, including grouping; remainder uses its operator-specific wording.
For constant declarations, a leading zero-divisor failure also retains the
invalid-declaration finding. Bounded operator spelling is normalized for that
finding; an earlier independently poisoned operand suppresses the follow-on.
When a unary operation's typeless operand contains a zero-divisor finding,
the undetermined-type diagnostic renders bounded operator spelling and remains
the leading failure for constant-declaration recovery.
An ordinary single-argument type conversion preserves a zero-divisor finding
from its argument for constant-declaration recovery, even when another argument
subexpression failed first. Named and excess conversion arguments retain their
own arity behavior.
File-scope pointer-type expressions containing a zero-divisor finding suppress
the additional ambiguous-type finding in constant declarations. Variable
declarations retain that finding and normalize the bounded pointer expression.
File-scope and local annotations and non-generic procedure parameters and
results, plus direct file-scope procedure-type aliases, also evaluate a pointer
chain whose grouped element is a decimal
integer divided or reduced by literal zero or the subtraction of identical
decimal literals. Independent signature parts
are checked before resolution, and repeated visits report the divisor once;
other annotation expressions keep their existing resolution behavior.
The type-convention walk also applies this bounded check to parameters without
defaults in nested procedure types, using call-scoped scratch storage.
It also checks an untagged struct field when it is the only field declaration
and has one name. Other struct-field shapes retain their existing handling.
File-scope zero-form annotations and direct array aliases check the same
bounded divisor in a fixed-array length when the element is the unshadowed
name `int` or `bool`. Other elements retain their existing handling; repeated
visits report the divisor once.
A diagnosed zero-form fixed-array declaration concludes without assigning a
type only when no other identifier token in the file spells its name. This
conservative proof counts shadowed names and selectors as uses; uses continue
to take the existing incomplete-package path.
An unused direct array alias with a diagnosed unsupported bound follows the
same proof and conclusion without assigning a type to its symbol.
An unused file-scope variable or constant with a bare empty composite
initializer, optionally parenthesized, also follows this conclusion. Nonempty
or typed composites and other initializers keep their existing handling.
For fixed-array lengths containing only decimal literals of at most nine
digits, grouping, unary `+` or `-`, and binary `+`, `-`, `*`, `/`, or `%`, the type walk
evaluates the bounded expression through the semantic constant checker. Successful counts
within semantic array limits are cached by source span for that check run and
used to construct the array type. Division and remainder by zero retain the
ordinary constant-checker findings rather than producing a count. Repeated
visits do not repeat an already reported bound failure. Expression depth is limited to
eight; other shapes, invalid counts, and deferred values retain their existing handling.
The cache borrows no evaluation scratch or syntax storage, and allocation
failures report as capacity failures.
Negative counts in that expression subset report once and recover as a
zero-length array when the element is the unshadowed direct name `int` or
`bool`, no other identifier token in the file spells that name, and the array
has no enclosing composite type. Other negative-count shapes retain their
existing behavior. For written arrays and pointer-, slice-, or map-wrapped
arrays containing cached counts, type diagnostic spellings use the resolved
semantic type.
For a file-scope zero-form declaration with such a diagnosed unsupported
annotation, the declaration concludes without assigning a type to its symbol.
The same applies to a variable initialized with unshadowed, possibly grouped
`nil`; its independent declaration checks still run.
Other declarations still check independently; later uses that require its type
remain subject to the existing incomplete-package guard.
A direct procedure-type alias with only one named, unprefixed parameter and
no results, or no parameters and one result with at most one name, likewise
concludes without a type when its sole part has this diagnosed shape and no
default. For a single named parameter, an unshadowed, possibly grouped `nil`
default also permits this conclusion when the parameter itself is not named
`nil`. Other signature parts and defaults retain their existing handling.
The same conclusion applies to multiple distinctly named, unprefixed
parameters without defaults or results when every parameter has this shape.
It also applies when the remaining parts are directly written `int`, `bool`,
or `^int` types that resolve successfully, provided no parameter is named
`int` or `bool` and at least one part has the diagnosed shape.
The driver checks addressability in the parameter scope and passes it only
for bare non-parameter names, enabling address suggestions without treating
parameters or constants as addressable.
The goal is scoped to the expression and restored before checking siblings.
An array default failing solely on literal structure retains a failed default
record, preventing a second missing-parameter error at calls; independent value
failures retain the ordinary missing-argument behavior. A poisoned or gated
array key with no independently failing value likewise retains a failed default
record.
Nested array value failures propagate independently of structural failures, so
the outer default retains its nonconstant diagnostic when its shape is complete.
Direct empty fixed-array defaults of integer, boolean, float, or string elements
use compact uniform zero constants, as do nested fixed arrays of those types or
zero-length arrays. The representation does not expand elements in memory.
Index expressions with a single subscript evaluate the base and
the index in order and answer through the semantic index checker,
so bounds and key findings surface at the subscript span; bound
findings (negativity, array limits) answer the check state's
`#bounds_check` policy while every other finding reports
regardless; matrix indices, slices, and other subscript shapes
stay unchecked, and deferred or poisoned sides propagate without
invoking the checker.
File-scope constant declarations preserve a binary expression's invalid untyped
nil-constant operand failure through nested binary expressions. Parenthesized
declaration roots use the innermost expression's span and spelling. An earlier
independent poisoned operand suppresses the later invalid-value finding.
Ordinary variable and statement uses retain their existing expression behavior.
Unary and address operations on an untyped nil constant report an
undetermined-type finding over the unary expression.
An untyped nil constant used directly in an untyped constant declaration
reports an invalid declaration value, in file scope and procedure bodies.
Indexing an untyped nil constant leaves an invalid value without evaluating
the index expression; slicing similarly leaves its bounds unchecked. Selector,
index, and slice chains preserve the invalid value; a constant declaration
reports the enclosing expression.
Type assertions of an invalid nil value likewise propagate it without checking
the asserted type. For assertion-terminated constant expressions, the reported
span excludes the closing parenthesis.
Single-positional type conversions propagate an untyped nil constant's invalid
value without an internal failure. Named conversion diagnostics retain their
precedence, while ordinary statement uses remain silent.
Resolved `cast` and `transmute` expressions propagate the same invalid value
without changing ordinary statement behavior.
An unresolved destination of a direct file-scope constant cast or transmute
reports both the invalid declaration and the undeclared type. Parentheses
around the whole cast are excluded from the declaration diagnostic.
Binary expressions carry that invalid value from either operand unless an
earlier poisoned left operand takes precedence; sibling findings remain visible.
Single-positional conversions and resolved casts or transmutes carry the same
invalid value, while named conversion diagnostics keep their precedence.
Dot selectors carry the invalid value and retain their complete spelling in
both file and local constant-declaration diagnostics.
Indexing, slicing, dereference, and type assertion chains carry it without
evaluating bounds or asserted types. Constant declarations use the same
caret and assertion-end span rules as other invalid values.
Indirect calls of invalid nil or missing-cast-type values check their argument
expressions without binding them; a mixed named/positional argument list
reports the first mixture instead. The call carries the invalid callee value.
Calls directly naming a bound indexed-nil constant follow the same rules.
Spread arguments check their inner expressions and locate mixture findings at
the inner value.
An implicit selector argument without a contextual type reports at its name,
including when parenthesized or spread, while other arguments still check.
Optional-result exit expressions propagate an invalid nil or missing-cast-type
operand without evaluating an `or_else` fallback. Constant declarations keep
the corresponding caret and assertion-end span rules.
Postfix dereferences propagate that value as well. Constant-declaration
diagnostics retain the full expression spelling but locate a leading postfix
dereference at its caret; parentheses inside an enclosing expression stop
that left-edge location rule. The same rule applies in procedure bodies.
Dereferencing literal `nil` additionally reports the dereference error, quoting
its operand as written, before the invalid value flows to its declaration.
For local constant declarations, a leading unary or address operation that
already diagnosed an undetermined bound indexed-nil value or a cast with an
undeclared destination suppresses the follow-on invalid-declaration finding.
Parentheses inside a larger expression, conversion calls, and failures on the
right do not move that leading position.
Zero-count arrays indexed inside a generic body walk are `$N`
placeholders whose bound no instantiation has fixed, so indexing
answers the element type without bounds findings; ordinary walks
keep the checking path.
Checker batches carrying error findings poison the value after
draining, while warnings keep it. Struct literals resolve to an
aggregate over one member scope holding a variable symbol per
named field, with field types resolved recursively; parameterized,
where-claused, and tagged aggregates, `using` and unnamed fields,
defaulted fields, duplicate names, and `$` variables fail the
shape without findings. Union literals resolve to an aggregate
over one member scope holding a blank variable symbol per
variant type, with variant types resolved recursively;
parameterized, where-claused, and tagged unions fail the shape
without findings. Dotted selections with one base and one
name answer through the semantic field checker, so missing-field
findings surface at the selection span; a base naming a type
answers through the type-position checker instead, so enum values
resolve with their constants and other types report the
type-position shape; a `->` selector outside the direct callee
of a call reports the outside-a-call shape with a dotted-spelling
suggestion at the selection span instead, while the direct callee
of a call checks exactly like `.`. Slices with one colon and at most one bound
per side evaluate the base and each written bound in order and
answer through the semantic slice checker, so bound findings
surface at the subscript span; array-limit and order findings
answer the check state's `#bounds_check` policy while every other
finding reports regardless; failed bases stop before the bounds
evaluate, both bounds gate in source order with reported bounds
continuing as zero for order checking, and poisoned bounds abandon
the slice; matrix indices and other subscript shapes stay
unchecked. A `::` value resolving cleanly as a type
rekindles its symbol to a type name and assigns the type, so named
aggregates and aliases declare usable types; a bare identifier,
selector, or parenthesized name marks the symbol as a transparent
alias so renderers prefer the nominal definition, while every other
type expression defines its own spelling. Annotated declarations
render alias goals by definition through the same marking, so a
`MyInt` goal reports as `int` and a `T2` goal as `S`. `enum {...}` values
resolve through the enum entry with an integer base (explicit, else
the default `int`), evaluated explicit values, duplicate-member
(`SEM028`) and non-integer-base (`SEM029`) findings, and checked
entries, deferring values that name sibling members; anything else
falls through to value checking. Body `::` enum values declare
through the same entry in the body scope. A resolved `distinct`
binding over `any` or `typeid` reports the `SEM031` formation
finding at the type-expression span and still records, so follow-on
uses stay quiet through the existing unwrapping paths; every other
base records silently. A directly written `any` or `typeid` base
reports `'any' cannot be aliased` (`SEM031`) at the base span
instead; aliased indirections stay silent. A colon between a typed
declaration's type and value regions binds a typed constant, which
checks with constant requirements. Bare procedure names conclude
as procedure bindings when untyped or when the typed goal matches
the procedure type, and otherwise check through the normal typed
paths with the signature rendered as the mismatch source.
Concluded constants record their value by
symbol, so later uses answer the constant (untyped ones staying
untyped), with shadowing safe through unique symbols. Undeclared type names defer when the
name is declared but still untyped, and report otherwise. Configuration
names (build identity enums like `ODIN_OS`, optimization mode,
Windows subsystem, build mode, platform subtarget, and error
position style; the boolean flags and string/int constants below)
resolve as a lookup fallback through the validated target description,
never as scope entries, so user declarations shadow them without duplicate
errors.
Member tables are reference-measured and must be re-measured when the
reference vocabulary changes. `==`/`!=` comparisons pairing a
configuration enum constant with an implicit `.Member` selector fold
through the shared comparison for conditions and ordinary values alike. Installation- and
host-CPU-determined names (`ODIN_VERSION`, `ODIN_VERSION_HASH`,
`ODIN_ROOT`, `ODIN_BUILD_PROJECT_NAME`, `ODIN_MICROARCH_STRING`,
`ODIN_COMPILE_TIMESTAMP`, sanitizer flags, calling-convention
introspection) stay undeclared by design: without injected build
metadata Thor cannot know them, and a guessed value would silently
check the wrong `when` branch where an undeclared name fails loud.
File-scope selection runs in phases around the declaration fixpoint:
literal conditions select before the first drive, constant-dependent
ones after it, and a settled drive reports uses of never-selected
names; uses of possibly-selected names defer until selection settles
in both declaration and body paths, while only the final drive
abandons stalled declarations. Non-final drives leave stalled work
for later phases with identical per-pass behavior.
Non-generic procedure literals record their procedure type over
parameter and result scopes, with results resolved with the
parameters in scope; up to 32 results read in order with distinct
member names, while polymorphic, unresolvable, and where-claused
shapes stay untyped without findings. Tagged shapes resolve
normally with tag policy validated separately, and optional-tagged
types record for single-value call mapping. Non-generic
procedure literals check return completion: valued
procedures with unnamed single results must return on every
straight-line path, while void, named-result, and multi-result
signatures conclude without examining the body, as do bodies
holding anything outside plain statements and returns. The
configured check target is supplied explicitly through the target table.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.

Declaration and plain-assignment values carry address-hint eligibility
through single-value expansion to semantic checking. The driver uses
evaluated address hops and the bounded address-of designator walk,
without reevaluation, allocation, or findings: variable/field/index/deref
chains qualify, including pointer/slice hops over parameters or calls;
constants, bare parameters, call results, composite literals, string
indices, poisoned values, and expanded call/assertion results do not.
File declarations use the same decision. Eligibility affects correction
notes only and never establishes conversion, effects, or retention.

A unary operator applied to a multi-result call reports the operator
violation at a zero-width UTF-8 byte span at the operator start.

The built-in `rawptr` name resolves to the semantic raw-pointer identity.
Conversion calls route `nil` through union conversion or the semantic
nil-cast entry, preserving source locations, errors, and non-constant
values. Resolution retains no borrowed syntax or source storage and
uses the existing caller-owned artifact and scratch lifetimes.

`type_of` rejects flexible boolean expression results as undetermined until a
declaration or other context gives the expression a fixed type. It reports at
the operand span and preserves the normal type-query diagnostic ordering.

Procedure parameter resolution preserves a leading `#no_alias` policy on
eligible parameter symbols, while later prefixes on shared names do not
change the shared declaration's policy. The driver composes semantic
pointer-like checks for explicit and inferred parameter types, including
procedure type expressions and generic declarations, before using the
signature. Non-pointer outer syntax can report independently of unresolved
inner names. Explicit casts of nil retain the nil operand's location for a
default mismatch and record a typed nil default separately from a failed
inference; a type-conversion call is checked independently for constantness.

Procedure parameter resolution also retains leading `#by_ptr` policy on
non-pointer-like parameters, independently of `#no_alias`. An unconstrained
polymorphic parameter is checked again against its inferred type when a generic
body is instantiated. Pointer-like outer syntax reports even if its element
name is unresolved. Source-order diagnostics remain separate from body checks;
later prefixes on shared names do not alter the shared declaration policy.

Parameter resolution preserves a deferred `#no_capture` policy when the
parameter type contains polymorphic variables and checks it at specialization.
Concrete parameter types report at declaration, with `#no_alias` and `#by_ptr`
violations taking precedence on the same parameter. Body checking continues
after the finding and later prefixes on shared names retain their existing role.

Parameter resolution validates a leading `#any_int` against integer and enum
parameter types and records it on the procedure type's parameter symbols.
Polymorphic parameter patterns report at declaration, including constrained
patterns. The driver preserves the policy for generic call checking and
procedure-valued variables; a later prefix on a shared name does not set it.
Earlier no-alias, by-pointer, and no-capture findings keep precedence on the
same parameter. The normal type resolver and diagnostic lifetimes apply.

An unresolved direct parameter type name with `#any_int` reports the invalid
type finding and the name finding at their respective spans, with no-capture
precedence; repeated walks do not duplicate either finding.

A single-file package entry proof accepts `[dynamic]T`, `[dynamic]^T`, and
`[dynamic][dynamic]T` parameters under `#any_int`, where `T` is an unshadowed
`int`, `i32`, `bool`, `b32`, `f32`, `string`, `rawptr`, `uintptr`, `cstring`,
or `any`. For an otherwise proven package with one named parameter and an
empty procedure body, the ordinary signature and body checks retain the
diagnostic without constructing a dynamic-array type. Other shapes retain
their existing handling.

For unresolved pointer, multi-pointer, slice, dynamic-array, decimal-bound
array, and map shapes, the driver renders the resolved structure around the
missing element for `#any_int` diagnostics, preserving earlier prefix
findings and the underlying name diagnostic. Rendering uses allocator-backed
caller-local scratch and a bounded spelling buffer; it does not retain the
diagnostic spelling.

Unresolved array element recovery also evaluates already-bound integer
constants and pure integer expressions through the ordinary expression
checker. It does not evaluate calls during diagnostic rendering; pending bindings
retain their existing deferred checking. Division and remainder by zero report at the divisor while the
invalid array shape retains a zero count. Existing target and scratch
lifetimes apply.

Unresolved array recovery validates evaluated integer counts against the
semantic array count policy. Negative and oversized counts report at their
expression span and render zero in the enclosing invalid type.

Unresolved array recovery accepts literal and named integral floating
constants and rune constants as counts. Checked non-integer constants report
the constant-integer requirement; checked non-constant values include their
expression spelling, while undeclared names retain their own finding. Invalid
counts render as zero.

Pure fractional constant expressions in unresolved array bounds use the
ordinary constant evaluator with allocator-backed scratch. Whole results
become counts; fractional results report the constant-integer requirement.
The scratch owner releases all allocations after diagnostic composition.

Unresolved procedure types in an `#any_int` parameter render their
parameter and result types in signature order, expanding shared names and
normalizing calling conventions. The unresolved member keeps its original
name diagnostic and repeated signature walks do not duplicate it. Recovery
borrows syntax and artifact values for the call, allocates its signature
workspace from caller-local scratch, and retains no borrowed storage.

For procedure types with multiple unresolved members, recovery retains each
member span and reports each distinct name once after rendering the signature.
The temporary list and signature workspace are owned by caller-local scratch;
allocation failures propagate as capacity errors.

A recovered implicit `context` type use follows the innermost enclosing
procedure convention. Repeated context findings at the same span retain the
first context finding, so separate signature walks do not duplicate it.

For an unresolved standalone map in an `#any_int` parameter, recovery renders
the key and value and retains their distinct name findings in source order.
It checks a recoverable key's eligibility and reports an invalid key at the
whole-map span before the name findings. Recovery borrows syntax and artifact
values for the call and owns temporary spellings and name lists in caller-local
scratch; allocation failures propagate as capacity errors.

The type-checking traversal validates resolved map keys in aliases,
annotations, signatures, fields, and nested types. It reports a key finding
at the whole map span and deduplicates repeated visits. Resolution borrows
syntax and artifact values for the call; temporary rendering is caller-owned
and released after the finding is copied. Forward type dependencies are
retried before a type alias is settled.

For an unresolved map without another map in its type subtree or enclosing
map, the ordinary type walk independently recovers key and value findings.
It retains source spans, renders recoverable invalid key shapes, avoids
reporting a pending declaration as undeclared, and releases its temporary
rendering and name list after the diagnostic buffers have copied the text.
`#any_int` parameter recovery retains its separate policy and ordering.

Type checking retains unresolved forward map-key dependencies even when the
map value also fails to resolve. File declarations and procedure signatures
retry through the declaration fixpoint; body annotations and local aliases
defer their containing body. A final settling pass permits remaining source
findings when no declaration advances. The walk borrows syntax and artifact
values and uses caller-local scratch; it retains no type-node storage.

Map recovery distinguishes a settled declaration with no type from a value
used as a type. It reports the former at its type-use span, except for the
immediate target of a pointer, and preserves the declaration's own finding.
Recovery borrows the artifact and syntax for the call and retains no storage.

Map-key recovery checks zero array counts even when their element type is
unresolved, using the ordinary constant-count checker and retaining its
findings. Invalid counts continue with the recovered zero count.

Fixed-array literals with checked constant entries preserve their converted
element values in the semantic artifact, including sparse designators and
nested arrays. The declaration keeps the array's type with its constant ID;
indexing uses the artifact's element lookup and preserves bounds findings.
The artifact owns copied entries; temporary checks use caller-local scratch.
Nonconstant entries do not become constant values.

Distinct fixed-array literal heads use their underlying array shape for
entry checks while preserving the written nominal type in the resulting
value. Assignment targets computed as constants are immutable; value and
operator findings remain independent. Type-valued assignment operands retain
their spelling for semantic checking. The walk borrows syntax and artifact
values for the call and retains no scratch storage.

Array and slice literal entries use caller-allocated, declaration-local scratch
sized to their syntax. The scratch arena grows with the expression and is
destroyed after the declaration; allocation failure is reported as capacity
failure. Element checks preserve source order and retain no scratch storage.

Array literal element conversion errors retain the array type so constant
declarations can report the independent whole-literal constant finding. Too
few positional elements retain the structural failure instead. Invalid keyed
values do not suppress checking later entries; invalid keys keep their own
findings. The checker borrows syntax and scratch for the call.

An array literal with a reported structural failure retains that state through
nested literals and declaration value expansion. Local constant declarations
do not add a redundant invalid-declaration finding for that value; separately
nonconstant elements still require their own whole-literal finding. State is
passed by value and borrows no storage.

Array and slice literal nil entries are checked against their element types.
Constant-capable nil elements use artifact-owned typed constants, so indexing
and nested constants retain their values; other nilable goals remain
nonconstant. The checker borrows syntax and scratch for the call.

Union type resolution records the default tagged nil policy or the written
`#no_nil` policy in the semantic artifact after resolving variants. The
resolver borrows syntax and scratch for the call; the artifact owns the
resulting policy. Other aggregate tags continue through their own checks.

Bare array and slice literals used as composite elements are checked against
their explicit element goal, including distinct and alias wrappers. Nested
values and diagnostics follow the same rules as headed literals. Syntax and
scratch are borrowed only for the call; results belong to the semantic artifact.

Bare array and slice literals in typed declarations, identifier assignments,
and return positions use the corresponding declared, target, or result type as
the element-checking goal. Each value is checked with its own goal and retains
no borrowed syntax or scratch after the call.

For a known concrete procedure, positional and named bare array and slice
arguments use their matched parameter types as goals. Named lookup stays within
the procedure parameter scope; unresolved or polymorphic goals are not inferred
from a guessed type. Arguments and scratch are borrowed only for the call.

Bare literals at unknown named direct-call parameters report missing type;
the remaining argument expressions still check, call binding is suppressed,
and the declared result shape remains available to enclosing expressions.

Parentheses preserve array and slice literal goals in the enclosing context;
the literal retains its own diagnostic span and the outer expression its spelling.

Generic procedure-group inference trials run on independent artifact forks.
The driver restores its original artifact after each trial and destroys the fork;
trial-created handles never escape. Fork failures report as internal failures.

Generic group inference trials copy the driver’s mutable checking state, including
its semantic artifact, parser workspace, diagnostic buffers, caches, declaration
and generic records, and enclosing walker data. Source text and tokens remain
borrowed read-only. Trial changes and handles are discarded with the trial arena;
resource failures propagate as internal failures. The original state remains the
owner of the final check and its published diagnostics.

Nonempty map literals read the leading file feature words from the source and
report the dynamic-literal policy diagnostic when `dynamic-literals` is absent.
Empty maps remain valid and all entries still check after a policy violation.
Feature words are per source file, borrowed only while checking; this does not
discharge the literal’s allocation and runtime-effect obligations.

Struct literal field checks follow distinct and alias chains while the result
keeps the written nominal type for subsequent checking.

For concrete procedure signatures with simple written type syntax, overload
candidate notes retain source type names, parentheses, and shared declaration
names. Input syntax and scratch remain borrowed only during checking; the
semantic artifact owns the resulting signature text.

Procedure-group calls with multiple results use the selected procedure handle
for value-list expansion and retain normal ambiguity and argument diagnostics.
