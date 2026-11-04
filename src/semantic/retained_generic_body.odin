package semantic

@(private="package", require_results)
retained_generic_value_parameter :: proc(input: Retained_Check_Input, scope: Scope_ID, parameter: Symbol_ID) -> (bool, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return false, artifact_error}
	if parameter == 0 || u64(parameter) > u64(len(artifact.symbols)) {return false, .Invalid_Symbol}
	symbol := artifact.symbols[int(parameter) - 1]
	name := member_name(artifact, symbol)
	for binding in input.polymorphic_bindings {
		if binding.name != name || binding.value.mode != .Constant {continue}
		generic := scope_member(artifact, scope, name, false)
		if generic == 0 {return false, .None}
		entry := artifact.symbols[int(generic) - 1]
		if entry.kind != .Constant || entry.span != symbol.span {return false, .None}
		equal, equal_error := types_equal(data.artifact, symbol.type, binding.value.type)
		if equal_error != .None {return false, equal_error}
		if !equal {return false, .None}
		value, value_error := retained_generic_parameter_operand(data, generic)
		if value_error != .None {return false, value_error}
		return value.mode == .Constant && value.type == binding.value.type && value.exact == binding.value.exact, .None
	}
	return false, .None
}
