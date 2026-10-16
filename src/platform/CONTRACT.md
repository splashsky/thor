# platform contract

`Process_Result` owns captured process status and output byte streams.

`File_System` exposes source discovery and loading behind an injectable
value: `list_directory` (one level, names sorted by bytes, caller entries
and name pool), `read_file` (exact bytes into a caller buffer), and
`canonicalize_path` (absolute identity with forward separators into a
caller buffer). `hash_bytes` is a deterministic FNV-1a 64 change-detection
hash, never a security or identity claim. Failures report `File_Error` and
fail closed: `Not_Found` for missing paths, `Too_Large`/`Too_Many` when
caller buffers fill, `Invalid_Path` for empty paths, and `IO` for every
other operating-system failure. End of file during reads is clean
termination, never an error. Symbolic links are never followed. The adapter
allocates internally for directory reads and path resolution and releases
everything before returning; names and paths borrow caller pools only for
the call duration.

The adapter owns returned buffers until explicitly transferred or released by its caller. Process launch failure, cancellation, and timeout are distinct from a process exit and must not be represented as a successful result. Operation APIs require explicit paths, environment, stdin, working directory, and deadlines. Only this adapter touches OS APIs; it contains no language or target semantics. Never print captured output implicitly.

Reachability and dead-code elimination are default, first-class compiler capabilities. Platform adapters expose explicit linking/runtime capabilities and do not infer language liveness, remove inputs, or hide externally observable effects.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
