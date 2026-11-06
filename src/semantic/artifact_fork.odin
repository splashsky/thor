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
	copy.retained_layout = source.retained_layout
	copy.retained_layout_bound = source.retained_layout_bound
	copy.scope_name_count = source.scope_name_count
	if len(source.scope_names) > 0 {
		slots, allocation_error := make([dynamic]Scope_Name_Slot, 0, len(source.scope_names), allocator)
		copy.scope_names = slots
		if allocation_error != nil || cap(slots) < len(source.scope_names) {return nil, .Allocation_Failed}
	}
	if len(source.constant_returns) > 0 {
		items, allocation_error := make([dynamic]Constant_Return, 0, len(source.constant_returns), allocator)
		copy.constant_returns = items
		if allocation_error != nil || cap(items) < len(source.constant_returns) {return nil, .Allocation_Failed}
	}
	if len(source.call_returns) > 0 {
		items, allocation_error := make([dynamic]Call_Return, 0, len(source.call_returns), allocator)
		copy.call_returns = items
		if allocation_error != nil || cap(items) < len(source.call_returns) {return nil, .Allocation_Failed}
	}
	if len(source.empty_procedures) > 0 {
		items, allocation_error := make([dynamic]Empty_Procedure, 0, len(source.empty_procedures), allocator)
		copy.empty_procedures = items
		if allocation_error != nil || cap(items) < len(source.empty_procedures) {return nil, .Allocation_Failed}
	}
	if len(source.retention_roots) > 0 {
		items, allocation_error := make([dynamic]Retention_Root, 0, len(source.retention_roots), allocator)
		copy.retention_roots = items
		if allocation_error != nil || cap(items) < len(source.retention_roots) {return nil, .Allocation_Failed}
	}
	if len(source.retention_dependencies) > 0 {
		items, allocation_error := make([dynamic]Retention_Dependency, 0, len(source.retention_dependencies), allocator)
		copy.retention_dependencies = items
		if allocation_error != nil || cap(items) < len(source.retention_dependencies) {return nil, .Allocation_Failed}
	}
	if len(source.pointer_subtypes) > 0 {
		items, allocation_error := make([dynamic]Retained_Pointer_Subtype, 0, len(source.pointer_subtypes), allocator)
		copy.pointer_subtypes = items
		if allocation_error != nil || cap(items) < len(source.pointer_subtypes) {return nil, .Allocation_Failed}
	}
	if len(source.proc_target_features) > 0 {
		items, allocation_error := make([dynamic]Retained_Proc_Target_Features, 0, len(source.proc_target_features), allocator)
		copy.proc_target_features = items
		if allocation_error != nil || cap(items) < len(source.proc_target_features) {return nil, .Allocation_Failed}
	}
	if len(source.retained_procedures) > 0 {
		items, allocation_error := make([dynamic]Retained_Procedure_Info, 0, len(source.retained_procedures), allocator)
		copy.retained_procedures = items
		if allocation_error != nil || cap(items) < len(source.retained_procedures) {return nil, .Allocation_Failed}
	}
	if len(source.generic_instances) > 0 {
		items, allocation_error := make([dynamic]Retained_Generic_Instance, 0, len(source.generic_instances), allocator)
		copy.generic_instances = items
		if allocation_error != nil || cap(items) < len(source.generic_instances) {return nil, .Allocation_Failed}
	}
	if len(source.generic_arguments) > 0 {
		items, allocation_error := make([dynamic]Retained_Generic_Argument, 0, len(source.generic_arguments), allocator)
		copy.generic_arguments = items
		if allocation_error != nil || cap(items) < len(source.generic_arguments) {return nil, .Allocation_Failed}
	}
	if !fork_table(&copy.scopes, source.scopes[:]) ||
	   !fork_table(&copy.symbols, source.symbols[:]) ||
	   !fork_table(&copy.scope_last_symbol, source.scope_last_symbol[:]) ||
	   !fork_table(&copy.previous_symbol, source.previous_symbol[:]) ||
	   !fork_table(&copy.scope_names, source.scope_names[:]) ||
	   !fork_table(&copy.types, source.types[:]) ||
	   !fork_table(&copy.named_types, source.named_types[:]) ||
	   !fork_table(&copy.constants, source.constants[:]) ||
	   !fork_table(&copy.array_constants, source.array_constants[:]) ||
	   !fork_table(&copy.array_elements, source.array_elements[:]) ||
	   !fork_table(&copy.checked, source.checked[:]) ||
	   !fork_table(&copy.obligations, source.obligations[:]) ||
	   !fork_table(&copy.usings, source.usings[:]) ||
	   !fork_table(&copy.enum_values, source.enum_values[:]) ||
	   !fork_table(&copy.bit_ranges, source.bit_ranges[:]) ||
	   !fork_table(&copy.bit_fields, source.bit_fields[:]) ||
	   !fork_table(&copy.tuple_elements, source.tuple_elements[:]) ||
	   !fork_table(&copy.tuples, source.tuples[:]) ||
	   !fork_table(&copy.field_tags, source.field_tags[:]) ||
	   !fork_table(&copy.policies, source.policies[:]) ||
	   !fork_table(&copy.defaults, source.defaults[:]) ||
	   !fork_table(&copy.group_members, source.group_members[:]) ||
	   !fork_table(&copy.proc_signatures, source.proc_signatures[:]) ||
	   !fork_table(&copy.constant_returns, source.constant_returns[:]) ||
	   !fork_table(&copy.call_returns, source.call_returns[:]) ||
	   !fork_table(&copy.empty_procedures, source.empty_procedures[:]) ||
	   !fork_table(&copy.retention_roots, source.retention_roots[:]) ||
	   !fork_table(&copy.retention_dependencies, source.retention_dependencies[:]) ||
	   !fork_table(&copy.pointer_subtypes, source.pointer_subtypes[:]) ||
	   !fork_table(&copy.proc_target_features, source.proc_target_features[:]) ||
	   !fork_table(&copy.retained_procedures, source.retained_procedures[:]) ||
	   !fork_table(&copy.generic_instances, source.generic_instances[:]) ||
	   !fork_table(&copy.generic_arguments, source.generic_arguments[:]) ||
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
