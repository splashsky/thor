# target contract

`Byte_Order`, `Description`, `Layout`, `Basic_Layouts`, `Basic_Kind`, and
`Extent` describe explicit target properties. `windows_amd64`, `linux_arm64`,
`js_wasm32`, and `freestanding_amd64_win64` return their explicit target tables
without consulting the host. `valid_description` accepts these complete tables
with validated target-specific feature overrides and rejects unknown, incomplete,
or inconsistent descriptions. The driver validates before use; production
driver requests retain their separately documented target restriction.

Every `Extent.size` and `Extent.align`, and each `Layout` metric, is in bytes.
An extent has positive size and power-of-two alignment. `word_size` is the
architecture's machine word in bytes; `pointer_size` and `int_size` are the
pointer and language `int`/`uint` sizes. `pointer_bits` is in bits and equals
eight times `pointer_size`. `max_align` is the reference's scalar-alignment
cap, not a limit on explicit aggregate alignment; `max_simd_align` is the
alignment cap used for SIMD vectors. For Windows amd64 these are 16 and 512
bytes respectively. `basic_layout` returns a basic kind's size and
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
strings in the configured description have static immutable lifetime;
caller-supplied strings, including feature overrides, remain immutable and
live through every operation that consumes the description.
These procedures allocate nothing, retain nothing, perform no I/O, cannot be
cancelled during a call, and produce deterministic results for equal inputs.
No target width, alignment, or ABI is inferred from the compiler host.

`target_feature_valid_globally(features)` checks every nonempty comma-separated
item against the union of feature names advertised by the recorded reference
across its target architectures. Each item may have one leading `+` or `-`;
a bare sign, whitespace, unknown name, or extra sign is invalid. Matching is
case-sensitive and empty items are ignored. It returns the first invalid item
as written, including its sign, or `true, ""` when all items are valid. The
invalid string borrows the corresponding bytes of `features` and has the same
lifetime. The generated data records its reference version, binary digest, and
generation command. The generator uses the configured source suffix for its
target data file.

`Description.feature_overrides` is an optional comma-separated, lowercase
sequence of feature names, each optionally preceded by `+` or `-`. The selected
target inventory validates each nonempty item; unknown names and bare signs
invalidate the description. Empty items are ignored. Overrides apply in order,
so the last selection of a feature wins; omitted features retain the selected
target's default microarchitecture value. The generated inventories include the
default microarchitecture for each supported target and record the
same reference version, digest and command as the default list.
`feature_defaults_known` optionally attests that `feature_defaults` is the
complete comma-separated set of enabled, unsigned feature names for the selected
microarchitecture. The provider must establish this from the selected compiler
and environment; an empty set is meaningful. Unknown defaults use the recorded
default microarchitecture and require an empty `feature_defaults` string.
Names must belong to the selected target inventory, and overrides apply on top.
The description borrows this string through each consuming call.
`TARGET_FEATURE_REFERENCE_SHA256` is the generated lowercase hexadecimal
binary digest for that profile. Comparing it does not itself establish the
selected microarchitecture or invocation options.

`target_feature_enabled(description, features)` tests every nonempty
comma-separated item against those effective features. An unsigned or `+` item requires the feature to
be enabled; a `-` item requires it to be disabled. A bare sign returns false;
empty items are ignored. For a valid description, an empty list returns true.
This operation does not validate names: callers requiring the intrinsic's
diagnostic must call `target_feature_valid_globally` separately. It does not
infer a nondefault microarchitecture; its effective features must be injected.
An invalid description returns false. Both calls borrow their input strings for
the call, allocate and retain nothing, perform no I/O, are deterministic, and
allow cancellation between calls.

`target_feature_valid_for_target(description, features)` validates each item
against the selected architecture's feature inventory and returns the first
invalid item as written. `target_feature_enabled_detail` applies the same
effective-feature rule as `target_feature_enabled` and returns the first item
whose requested state is not satisfied. An invalid description returns false
with an empty detail. `target_feature_contains_all(superset, features)` compares
comma-separated items exactly, including their signs, and returns the first
missing item. Returned detail strings borrow the corresponding input bytes.
All three calls allocate and retain nothing, perform no I/O, are deterministic,
and permit cancellation between calls.

Reachability and dead-code elimination are default, first-class compiler
capabilities. Retention uses explicitly injected ABI, runtime, entry, export,
and relocation policy; liveness must not assume the host ABI.

Allowed dependencies are defined in `config/architecture.json`. Public additions
must update this contract, declare allocation and lifetime rules, and include
focused producer/consumer tests. Internal declarations are package-private.
