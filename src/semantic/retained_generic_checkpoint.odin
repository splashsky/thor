package semantic

@(private="package")
Retained_Generic_Checkpoint :: struct {
	scopes, symbols, types, named_types, constants, array_constants, array_elements: int,
	checked, obligations, usings, enum_values, bit_ranges, bit_fields, tuples, tuple_elements: int,
	field_tags, policies, defaults, group_members, proc_signatures: int,
	constant_returns, call_returns, empty_procedures, retention_roots, retention_dependencies: int,
	pointer_subtypes, proc_target_features, retained_procedures, generic_instances, generic_arguments, pool: int,
	values, imports, universe, intrinsics, declarations, lexical_operands, procedure_bodies: int,
	nested_procedures, generic_parameters, used_definitions, resolved_entities, parameter_defaults, type_cycles, require_results_types, inline_policies, deferred_procedures, procedure_links, procedure_instrumentation, procedure_optimizations, thread_local_variables: int,
	caller_expressions, type_path_frames: int,
	procedure_cold, entry_point_uses, procedure_deprecations, global_procedures: int,
	program_obligations: int,
}

@(private="package", require_results)
retained_generic_checkpoint :: proc(checker: Retained_Checker) -> Retained_Generic_Checkpoint {
	data := (^Retained_Checker_Data)(checker)
	artifact := (^Artifact_Data)(data.artifact)
	return {
		len(artifact.scopes), len(artifact.symbols), len(artifact.types), len(artifact.named_types), len(artifact.constants),
		len(artifact.array_constants), len(artifact.array_elements), len(artifact.checked), len(artifact.obligations),
		len(artifact.usings), len(artifact.enum_values), len(artifact.bit_ranges), len(artifact.bit_fields),
		len(artifact.tuples), len(artifact.tuple_elements), len(artifact.field_tags), len(artifact.policies),
		len(artifact.defaults), len(artifact.group_members), len(artifact.proc_signatures), len(artifact.constant_returns),
		len(artifact.call_returns), len(artifact.empty_procedures), len(artifact.retention_roots),
		len(artifact.retention_dependencies), len(artifact.pointer_subtypes), len(artifact.proc_target_features),
		len(artifact.retained_procedures), len(artifact.generic_instances), len(artifact.generic_arguments), len(artifact.pool),
		len(data.values), len(data.imports), len(data.universe), len(data.intrinsics), len(data.declarations),
		len(data.lexical_operands), len(data.procedure_bodies), len(data.nested_procedures), len(data.generic_parameters),
		len(data.used_definitions), len(data.resolved_entities), len(data.parameter_defaults), len(data.type_cycles), len(data.require_results_types), len(data.inline_policies), len(data.deferred_procedures), len(data.procedure_links), len(data.procedure_instrumentation), len(data.procedure_optimizations), len(data.thread_local_variables),
		len(data.caller_expressions), len(data.type_path_frames),
		len(data.procedure_cold), len(data.entry_point_uses), len(data.procedure_deprecations), len(data.global_procedures),
		len(data.program_obligations),
	}
}

@(private="package")
retained_generic_rollback :: proc(checker: Retained_Checker, saved: Retained_Generic_Checkpoint) {
	data := (^Retained_Checker_Data)(checker)
	artifact := (^Artifact_Data)(data.artifact)
	for value in data.values[max(saved.values, data.exact_bulk_count):] {
		if value.storage != nil {delete(value.storage, data.allocator)}
		if value.compound_elements != nil {delete(value.compound_elements, data.allocator)}
	}
	data.exact_bulk_count = min(data.exact_bulk_count, saved.values)
	for cycle in data.type_cycles[saved.type_cycles:] {
		delete(cycle.path, data.allocator)
	}
	for index in saved.declarations..<min(data.generic_declarations_indexed, len(data.declarations)) {
		owner := data.declarations[index].collected.symbol
		if owner != 0 && int(owner) <= len(data.generic_declaration_index) {
			data.generic_declaration_index[int(owner) - 1] = 0
		}
	}
	data.generic_declarations_indexed = min(data.generic_declarations_indexed, saved.declarations)
	resize(&data.values, saved.values)
	resize(&data.imports, saved.imports)
	resize(&data.universe, saved.universe)
	resize(&data.intrinsics, saved.intrinsics)
	resize(&data.declarations, saved.declarations)
	resize(&data.lexical_operands, saved.lexical_operands)
	resize(&data.procedure_bodies, saved.procedure_bodies)
	resize(&data.nested_procedures, saved.nested_procedures)
	resize(&data.generic_parameters, saved.generic_parameters)
	resize(&data.used_definitions, saved.used_definitions)
	resize(&data.resolved_entities, saved.resolved_entities)
	resize(&data.parameter_defaults, saved.parameter_defaults)
	resize(&data.caller_expressions, saved.caller_expressions)
	resize(&data.type_path_frames, saved.type_path_frames)
	resize(&data.type_cycles, saved.type_cycles)
	resize(&data.require_results_types, saved.require_results_types)
	resize(&data.inline_policies, saved.inline_policies)
	resize(&data.deferred_procedures, saved.deferred_procedures)
	resize(&data.procedure_links, saved.procedure_links)
	resize(&data.procedure_instrumentation, saved.procedure_instrumentation)
	resize(&data.procedure_optimizations, saved.procedure_optimizations)
	resize(&data.procedure_cold, saved.procedure_cold)
	resize(&data.entry_point_uses, saved.entry_point_uses)
	resize(&data.program_obligations, saved.program_obligations)
	resize(&data.procedure_deprecations, saved.procedure_deprecations)
	resize(&data.global_procedures, saved.global_procedures)
	resize(&data.thread_local_variables, saved.thread_local_variables)
	for i := len(artifact.symbols); i > saved.symbols; {
		i -= 1
		scope_name_remove(artifact, Symbol_ID(i + 1))
		scope := artifact.symbols[i].scope
		artifact.scope_last_symbol[int(scope) - 1] = artifact.previous_symbol[i]
	}
	resize(&artifact.scope_last_symbol, saved.scopes)
	resize(&artifact.previous_symbol, saved.symbols)
	resize(&artifact.scopes, saved.scopes)
	resize(&artifact.symbols, saved.symbols)
	resize(&artifact.types, saved.types)
	resize(&artifact.named_types, saved.named_types)
	resize(&artifact.constants, saved.constants)
	resize(&artifact.array_constants, saved.array_constants)
	resize(&artifact.array_elements, saved.array_elements)
	resize(&artifact.checked, saved.checked)
	resize(&artifact.obligations, saved.obligations)
	resize(&artifact.usings, saved.usings)
	resize(&artifact.enum_values, saved.enum_values)
	resize(&artifact.bit_ranges, saved.bit_ranges)
	resize(&artifact.bit_fields, saved.bit_fields)
	resize(&artifact.tuples, saved.tuples)
	resize(&artifact.tuple_elements, saved.tuple_elements)
	resize(&artifact.field_tags, saved.field_tags)
	resize(&artifact.policies, saved.policies)
	resize(&artifact.defaults, saved.defaults)
	resize(&artifact.group_members, saved.group_members)
	resize(&artifact.proc_signatures, saved.proc_signatures)
	resize(&artifact.constant_returns, saved.constant_returns)
	resize(&artifact.call_returns, saved.call_returns)
	resize(&artifact.empty_procedures, saved.empty_procedures)
	resize(&artifact.retention_roots, saved.retention_roots)
	resize(&artifact.retention_dependencies, saved.retention_dependencies)
	resize(&artifact.pointer_subtypes, saved.pointer_subtypes)
	resize(&artifact.proc_target_features, saved.proc_target_features)
	resize(&artifact.retained_procedures, saved.retained_procedures)
	resize(&artifact.generic_instances, saved.generic_instances)
	resize(&artifact.generic_arguments, saved.generic_arguments)
	resize(&artifact.pool, saved.pool)
}
