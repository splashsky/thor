package semantic

import "core:mem"

// Copies every artifact-owned table into an independent writable artifact.
// Existing handles have the same numeric value in the returned artifact;
// handles created after the fork are scoped to the artifact that creates them.
@(require_results)
fork_artifact :: proc(original: Artifact, allocator: mem.Allocator) -> (Artifact, Error) {
	source, source_error := artifact_data(original)
	if source_error != .None { return nil, source_error }
	fork, fork_error := create_artifact(allocator)
	if fork_error != .None { return nil, fork_error }
	succeeded := false
	defer if !succeeded { destroy_artifact(&fork) }
	copy, copy_error := artifact_data(fork)
	if copy_error != .None { return nil, copy_error }
	if !fork_table(&copy.scopes, source.scopes[:]) ||
	   !fork_table(&copy.symbols, source.symbols[:]) ||
	   !fork_table(&copy.types, source.types[:]) ||
	   !fork_table(&copy.constants, source.constants[:]) ||
	   !fork_table(&copy.array_constants, source.array_constants[:]) ||
	   !fork_table(&copy.array_elements, source.array_elements[:]) ||
	   !fork_table(&copy.checked, source.checked[:]) ||
	   !fork_table(&copy.obligations, source.obligations[:]) ||
	   !fork_table(&copy.usings, source.usings[:]) ||
	   !fork_table(&copy.enum_values, source.enum_values[:]) ||
	   !fork_table(&copy.bit_ranges, source.bit_ranges[:]) ||
	   !fork_table(&copy.policies, source.policies[:]) ||
	   !fork_table(&copy.defaults, source.defaults[:]) ||
	   !fork_table(&copy.group_members, source.group_members[:]) ||
	   !fork_table(&copy.proc_signatures, source.proc_signatures[:]) ||
	   !fork_table(&copy.pool, source.pool[:]) {
		return nil, .Allocation_Failed
	}
	succeeded = true
	return fork, .None
}

@(private="package", require_results)
fork_table :: proc(destination: ^[dynamic]$T, entries: []T) -> bool {
	if reserve(destination, len(entries)) != nil { return false }
	for entry in entries { append(destination, entry) }
	return true
}
