package semantic

@(private="package", require_results)
retained_check_foreign_deferred :: proc(input: Retained_Check_Input, owner: Symbol_ID, source_type: Type_ID, target: Symbol_ID, kind: Retained_Foreign_Deferred_Kind, report: ^Uncovered_Report) -> Error {
	if kind == .None {
		if target != 0 {return .Invalid_Value}
		return .None
	}
	if target == 0 || target == owner {return retained_uncovered_node(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	target_operand, target_error := retained_deferred_target_operand(input, target)
	if target_error == .Unresolved {return retained_uncovered_node(input, report)}
	if target_error != .None {return target_error}
	if target_operand.mode != .Value {return retained_uncovered_node(input, report)}
	target_attributes, attributes_error := retained_foreign_entity_attributes(input.checker, target)
	if attributes_error == .Invalid_Kind || attributes_error == .Unresolved {
		free, free_error := retained_deferred_free_call(input, target_operand)
		if free_error != .None {return free_error}
		if !free {return retained_uncovered_node(input, report)}
	} else {
		if attributes_error != .None {return attributes_error}
		if target_attributes.deferred_kind != .None {return retained_uncovered_node(input, report)}
	}
	source_base, source_error := retained_underlying_type(data.artifact, source_type)
	if source_error != .None {return source_error}
	target_base, target_type_error := retained_underlying_type(data.artifact, target_operand.type)
	if target_type_error != .None {return target_type_error}
	source, source_info_error := type_info(data.artifact, source_base)
	destination, destination_error := type_info(data.artifact, target_base)
	if source_info_error != .None || destination_error != .None {return .Invalid_Type}
	if source.kind != .Proc || destination.kind != .Proc || !source.retained_proc || !destination.retained_proc ||
	   source.retained_proc_variadic || destination.retained_proc_variadic ||
	   source.retained_proc_optional || destination.retained_proc_optional {
		return retained_uncovered_node(input, report)
	}
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return artifact_error}
	path: [65]Type_ID
	if !retained_type_proven(artifact, source_base, &path, 0) ||
	   !retained_type_proven(artifact, target_base, &path, 0) {return retained_uncovered_node(input, report)}
	expected := make([]Type_ID, len(artifact.symbols), input.scratch)
	actual := make([]Type_ID, len(artifact.symbols), input.scratch)
	defer {
		if expected != nil {delete(expected, input.scratch)}
		if actual != nil {delete(actual, input.scratch)}
	}
	if len(expected) != len(artifact.symbols) || len(actual) != len(artifact.symbols) {return .Allocation_Failed}
	included_inputs := kind == .Inputs || kind == .Inputs_And_Outputs ||
	                   kind == .Inputs_By_Pointer || kind == .Inputs_And_Outputs_By_Pointer
	included_outputs := kind == .Outputs || kind == .Inputs_And_Outputs ||
	                    kind == .Outputs_By_Pointer || kind == .Inputs_And_Outputs_By_Pointer
	by_pointer := kind == .Inputs_By_Pointer || kind == .Outputs_By_Pointer ||
	              kind == .Inputs_And_Outputs_By_Pointer
	expected_count, actual_count := 0, 0
	for scope in ([?]Scope_ID{source.params, source.results}) {
		include := included_inputs if scope == source.params else included_outputs
		if !include {continue}
		for symbol in artifact.symbols {
			if symbol.scope != scope {continue}
			if symbol.type == 0 || symbol.by_ptr || symbol.no_alias || symbol.no_capture || symbol.any_int {
				return retained_uncovered_node(input, report)
			}
			parameter_type := symbol.type
			if by_pointer {
				pointer, pointer_error := artifact_pointer(data.artifact, parameter_type)
				if pointer_error != .None {return pointer_error}
				parameter_type = pointer
			}
			expected[expected_count] = parameter_type
			expected_count += 1
		}
	}
	for symbol in artifact.symbols {
		if symbol.scope != destination.params {continue}
		if symbol.type == 0 || symbol.by_ptr || symbol.no_alias || symbol.no_capture || symbol.any_int {
			return retained_uncovered_node(input, report)
		}
		actual[actual_count] = symbol.type
		actual_count += 1
	}
	if expected_count != actual_count {return retained_uncovered_node(input, report)}
	for index in 0..<expected_count {
		equal, equal_error := types_equal(data.artifact, expected[index], actual[index])
		if equal_error != .None {return equal_error}
		if !equal {return retained_uncovered_node(input, report)}
	}
	return .None
}
