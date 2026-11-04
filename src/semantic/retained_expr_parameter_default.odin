package semantic

import "../source"

@(private="package")
Retained_Parameter_Default :: struct {
	symbol: Symbol_ID,
	type: Type_ID,
	value: Constant_ID,
}

@(private="package")
retained_checked_parameter_default :: proc(input: Retained_Check_Input, destination: Type_ID, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	value, error := check_retained_expression(input, report)
	if error != .None {return {}, error}
	data := (^Retained_Checker_Data)(input.checker)
	if value.mode != .Constant || value.type == 0 || value.exact == 0 ||
	   u64(value.exact) > u64(len(data.values)) {return retained_expr_uncovered(input, report)}
	basic, basic_error := retained_basic_info(data.artifact, value.type)
	if basic_error != .None && basic_error != .Invalid_Kind {return {}, basic_error}
	if basic_error == .None && basic.untyped != .Invalid {
		value, error = retained_convert_to_typed(input, value, destination)
		if error == .Invalid_Kind || error == .Invalid_Value || error == .Overflow || error == .Truncates {
			return retained_expr_uncovered(input, report)
		}
		if error != .None {return {}, error}
	}
	equal, equal_error := types_equal(data.artifact, value.type, destination)
	if equal_error != .None {return {}, equal_error}
	if !equal || value.exact == 0 || u64(value.exact) > u64(len(data.values)) {
		return retained_expr_uncovered(input, report)
	}
	value.type = destination
	exact := data.values[int(value.exact) - 1].value
	if exact.kind != .Integer && exact.kind != .Bool && exact.kind != .String {
		return retained_expr_uncovered(input, report)
	}
	return value, .None
}

@(private="package")
retained_record_parameter_default :: proc(input: Retained_Check_Input, symbol: Symbol_ID, value: Retained_Operand, report: ^Uncovered_Report) -> Error {
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return artifact_error}
	if symbol == 0 || u64(symbol) > u64(len(artifact.symbols)) || value.mode != .Constant ||
	   value.exact == 0 || u64(value.exact) > u64(len(data.values)) {return .Invalid_Value}
	entry := artifact.symbols[int(symbol) - 1]
	if entry.kind != .Variable || entry.type != value.type {return .Invalid_Value}
	_, _, found, default_error := parameter_default_value(data.artifact, symbol)
	if default_error != .None {return default_error}
	if found {return .Invalid_Value}
	node, node_error := retained_check_node(input, report)
	if node_error != .None {return node_error}
	view, view_error := source.view(input.snapshot)
	if view_error != .None || node.span.file != view.file || node.span.end < node.span.start ||
	   node.span.end > u64(len(view.text)) {return .Invalid_Value}
	written := view.text[int(node.span.start):int(node.span.end)]
	if len(data.parameter_defaults) == max(int) {return .Too_Large}
	if data.parameter_defaults == nil {
		items, allocation_error := make([dynamic]Retained_Parameter_Default, 0, 4, data.allocator)
		if allocation_error != nil {delete(items); return .Allocation_Failed}
		data.parameter_defaults = items
	}
	if reserve(&data.parameter_defaults, len(data.parameter_defaults) + 1) != nil {return .Allocation_Failed}
	exact := data.values[int(value.exact) - 1].value
	constant: Constant_ID
	#partial switch exact.kind {
	case .Integer: constant, default_error = artifact_constant_integer(data.artifact, value.type, exact.components[0].text)
	case .Bool: constant, default_error = artifact_constant_boolean(data.artifact, value.type, "true" if exact.boolean else "false")
	case .String: constant, default_error = artifact_constant_string(data.artifact, value.type, exact.string_value)
	case: return retained_uncovered_node(input, report)
	}
	if default_error != .None {return default_error}
	if default_error = artifact_param_default(data.artifact, symbol, constant, written); default_error != .None {
		return default_error
	}
	append(&data.parameter_defaults, Retained_Parameter_Default{symbol, value.type, constant})
	return .None
}

@(private="package")
retained_proven_parameter_default :: proc(input: Retained_Check_Input, symbol: Symbol_ID) -> (present, proven: bool, error: Error) {
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return false, false, artifact_error}
	if symbol == 0 || u64(symbol) > u64(len(artifact.symbols)) {return false, false, .Invalid_Symbol}
	value, is_nil, found, default_error := parameter_default_value(data.artifact, symbol)
	if default_error != .None {return false, false, default_error}
	matched := false
	proof := Retained_Parameter_Default{}
	for entry in data.parameter_defaults {
		if entry.symbol != symbol {continue}
		if matched {return true, false, .Invalid_Value}
		proof, matched = entry, true
	}
	if !found && !matched {return false, false, .None}
	if !found || !matched || is_nil || value == 0 || value != proof.value {return true, false, .None}
	parameter := artifact.symbols[int(symbol) - 1]
	if parameter.kind != .Variable || parameter.type != proof.type ||
	   u64(value) > u64(len(artifact.constants)) || artifact.constants[int(value) - 1].type != proof.type {
		return true, false, .None
	}
	return true, true, .None
}
