# linker contract

`Request` carries explicit object paths, library selections, and destination.

Paths and slices are immutable and borrowed for the adapter call. The driver supplies target policy and an injected platform process capability. Linking resolves objects, symbols, and library dependencies; no source parsing, machine instruction generation, or delegated compilation. Output publication must be atomic on success and leave no valid-looking artifact on failure. Linker status and raw diagnostics remain available to the driver.

Reachability and dead-code elimination are default, first-class compiler capabilities. Linking honors explicit entry/export/runtime roots, foreign references, and relocation requirements; it must not be the only owner of the compiler's reachability analysis.

`link_coff` links explicit object and library paths using an injected process
executor and output publisher. Its input target must be Windows AMD64, `msvc`,
64-bit little-endian COFF. Console executables require an explicit entry symbol;
shared libraries have no entry and require at least one explicit export. Export
and entry symbols are restricted to ASCII identifier spelling; other names fail
input validation. The caller supplies the linker executable, working directory,
complete nonempty environment, deadline and optional cancellation, library search
paths, destination, and root list. Objects and libraries cannot begin with `-`,
`/`, or `@`, preventing option/response-file reinterpretation. Inputs, destination,
and linker must be distinct by filesystem identity, including aliases; the caller
establishes that identity before the call. Default libraries are disabled, so all
libraries must be explicitly supplied. The linker resolves objects only and does
not perform language compilation or decide compiler liveness.

The adapter constructs an argument vector without a shell into caller-owned
argument and byte buffers, and uses the publisher's private staged path. The adapter
passes the destination, linker, working directory, object and library arguments,
library search paths and complete environment unchanged to `begin`. This supplies
search context, not proof of filesystem identity or a complete list of files read
by the linker; the publisher must fail if it cannot establish workspace safety.
The adapter
requires the staged filename to match the destination filename byte-for-byte,
considering both slash styles, because the linker embeds the output filename in
PE export metadata. Empty, `.` and `..` destination filenames are invalid; a
publisher returning a different filename fails before process launch and is
released. This does not publish linker-generated import libraries or other side
files. It publishes only after a normal zero exit with complete captured streams. Nonzero
exit, abnormal process outcome, timeout, cancellation, buffer exhaustion,
missing staged output and publication failure leave the prior destination intact;
the injected publisher is responsible for those atomicity guarantees. Process
status and raw stdout/stderr byte counts remain available in `Outcome`. Stream
counts from a malformed capability result are cleared before returning an error.
Workspace release happens after every successful begin, including after publication;
`cleanup_error` reports a separate cleanup failure even if publication succeeded.
Calls borrow all inputs and scratch for the duration, allocate nothing directly,
and require non-aliasing scratch and stream buffers. External process behavior is
not deterministic; argument construction and failure classification are.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
