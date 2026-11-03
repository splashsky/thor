# platform contract

`Process_Result` owns captured process status and output byte streams.

`Console` injects synchronous `write` and `exit` operations with provider-owned
callback data. Each write borrows its bytes only for the call, preserves their
order and stream, performs no newline conversion or allocation, and does not
buffer them. The default provider performs one `core:os` write per call and
discards the returned count and error, matching the command's previous behavior.
Its `exit` delegates the integer status to the process runtime and does not
return. Calls are sequenced by the consumer; no cross-thread ordering is promised.
Cancellation is between calls. External stream failures and process exit make no
determinism guarantee.

`File_System` exposes source discovery and loading behind an injectable
value: `list_directory` (one level, names sorted by bytes, caller entries
and name pool), `read_file` (exact bytes into a caller buffer), and
`canonicalize_path` (absolute identity with forward separators into a
caller buffer). `hash_bytes` is a deterministic FNV-1a 64 change-detection
hash, never a security or identity claim. Failures report `File_Error` and
fail closed: `Not_Found` for missing paths, `Too_Large`/`Too_Many` when
caller buffers fill, and `IO` for unclassified operating-system and allocation
failures. Empty paths return `Invalid_Path`. Windows directory lookup resolves
the path using the native full-path operation and classifies attribute errors:
file-not-found as `Not_Found`, access-denied as `Not_Directory`, and other
attribute failures as `Invalid_Path`; a non-directory is `Not_Directory`.
When an otherwise classified directory cannot be opened or read, a failed native
enumeration returns `Directory_Unreadable`; other failures remain `IO`.
Other hosts report `Not_Directory` when directory reading identifies a
non-directory. End of file during reads is clean
termination, never an error. Symbolic links are never followed. The adapter
allocates internally for directory reads and path resolution and releases
everything before returning; names and paths borrow caller pools only for
the call duration.

`Environment` is an injected capability whose `read` copies the value of one
named variable into a caller-owned byte buffer and returns its byte count.
The default provider reports missing variables as `Not_Found`, insufficient
capacity as `Too_Large`, an empty name as `Invalid_Path`, and other failures
as `IO`; on Windows the underlying operating-system adapter limits names and
values to 512 UTF-16 units. It borrows the name and buffer only during the call,
retains no state, and reads the current process environment without printing.
An empty or missing value does not provide a library root.

The adapter owns returned buffers until explicitly transferred or released by its caller. Process launch failure, cancellation, and timeout are distinct from a process exit and must not be represented as a successful result. Operation APIs require explicit paths, environment, stdin, working directory, and deadlines. Only this adapter touches OS APIs; it contains no language or target semantics. Never print captured output implicitly.

`current_process_arguments` copies the current process argument vector using the
supplied `core:mem` allocator; the caller owns the array and strings and releases
them with `destroy_process_arguments` and the same allocator. Empty arguments
remain empty. On Windows it parses the current UTF-16 command line with the
operating-system argument parser and converts each argument strictly to UTF-8;
invalid UTF-16, allocation failure and OS failure are distinct errors and release
partial copies. On other hosts it copies `os.args` byte-for-byte. The function
does not print or access source files. Arguments are a snapshot of process state;
only the returned copies remain valid until destruction, and cancellation is
between calls. `core:mem` is needed for explicit ownership and `core:sys/windows`
for the native Windows command-line and UTF conversion APIs.

`Process_Executor` is an injected synchronous capability. Its `run` receives
an argument vector including the executable, an explicit working directory,
complete `KEY=VALUE` environment, stdin bytes, a deadline duration in
nanoseconds (zero means wait without a deadline), and an optional cancellation
callback. It must not invoke a shell or infer a host environment. It drains both
output streams and supplies exact bytes in the separate caller buffers; returned
counts are byte lengths bounded by those buffers. Overflow, launch failure,
timeout, cancellation, abnormal termination, and I/O failure are distinct from
normal exit. On failure captured bytes may be prefixes, and overflow cannot be
reported as success. The provider owns and cleans process resources, does not
leave a running child after failure, and never prints streams implicitly. Request
strings, callback data, and buffers are borrowed for the call and must not alias
one another; the provider retains none after return. Cancellation data must be
safe for its provider's concurrency. The capability itself makes no determinism
claim about an external process.

`windows_unlimited_process_executor` supplies a Windows process capability
for requests with an absolute executable and working directory, a nonempty
explicit environment, empty stdin, deadline zero and no cancellation. Other
requests return `Invalid_Request` before launching; non-Windows hosts also
return `Invalid_Request`. Argument strings, environment values and paths must
be valid UTF-8 without NUL. Empty non-executable arguments are preserved.
Environment keys are nonempty ASCII and case-insensitively unique; values may be
UTF-8. Keys are sorted for the Windows environment block without importing the
parent environment. Process exit codes through `max(i32)` are reported exactly;
larger Windows status values are classified as `Abnormal_Exit`, so this
capability is not a general runtime runner for arbitrary exit statuses.

The provider uses `core:sys/windows` to create the process without a shell,
restrict child handle inheritance to its own standard handles, concurrently
drain both byte streams, and wait for process completion without polling. Other
concurrent launchers in the same process must also restrict inherited handles;
unmanaged launchers that inherit every handle can otherwise retain these
transient pipe handles. It closes the process, thread, pipe, and attribute-list
resources it owns. A detected handle or wait cleanup failure reports `IO`,
including when it accompanies a launch failure. Allocations use `context.allocator` for the duration of the
call; caller buffers and requests are not retained. Truncated streams report
`Output_Too_Large`. The provider does not implement deadline, cancellation, or
nonempty-stdin handling and must not be used where those capabilities are needed.

`Output_Publisher` is an injected transaction capability. `begin` receives an
`Output_Request` with the destination, linker, working directory, ordered object
and library arguments, library search paths and complete process environment.
It reserves an
exclusive private workspace on the destination filesystem, returns an opaque
transaction and writes a nonempty staged output path into the caller's byte
buffer; it must not alter the destination or leave a workspace on failure.
The staged filename matches the destination filename byte-for-byte, so consumers
that embed the output filename produce the requested metadata.
The provider guarantees the staged path and side files cannot alias the linker,
inputs, libraries, or destination, including aliases and files found by linker
searches or directives. The request supplies the original path spellings and
search context, not proof of identity or an exhaustive list of files the linker
may access. A provider must fail before launch if it cannot establish these
guarantees; forwarding the request alone is not proof of safe publication.
`publish` verifies a regular staged file and
atomically replaces the requested destination; failure leaves the destination
unchanged and the transaction valid. `release` consumes the transaction and
cleans only its private workspace after either success or failure. Cleanup
failure is reported separately because publication may already have succeeded.
Callbacks borrow arguments and all request slices only for each call and own any
provider allocations; a provider retaining information must copy it;
they do not expose mutable storage. Cancellation is between transaction calls.

Reachability and dead-code elimination are default, first-class compiler capabilities. Platform adapters expose explicit linking/runtime capabilities and do not infer language liveness, remove inputs, or hide externally observable effects.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
