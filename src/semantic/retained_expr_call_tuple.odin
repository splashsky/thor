package semantic

import "../syntax"

@(private="package")
retained_partial_call :: proc(
	input: Retained_Check_Input, report: ^Uncovered_Report, procedure: Type_ID,
	params, results: Scope_ID, argument: syntax.Node_ID, parameter_count: int, node: syntax.Node,
) -> (Retained_Operand, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	Parameter :: struct {symbol: Symbol_ID, type: Type_ID, bound: bool}
	parameters := make([]Parameter, parameter_count, input.scratch)
	if parameters == nil {return {}, .Allocation_Failed}
	defer delete(parameters, input.scratch)
	at := 0
	for symbol, index in artifact.symbols {
		if symbol.scope != params {continue}
		if at >= len(parameters) || symbol.type == 0 {return {}, .Invalid_Value}
		parameters[at] = {Symbol_ID(index + 1), symbol.type, false}
		at += 1
	}
	if at != parameter_count {return {}, .Invalid_Value}
	at = 0
	for current := argument; current != 0; {
		arg_node, node_error := syntax.node(input.tree, current)
		if node_error != .None {return {}, .Invalid_Value}
		named := arg_node.kind == .Named_Argument
		slot := at
		value_id := current
		if named {
			name, named_value, name_error := retained_named_call_argument(input, current)
			if name_error == .Uncovered_Construct {return retained_expr_uncovered(input, report)}
			if name_error != .None {return {}, name_error}
			if len(name) == 0 || name == "_" {return retained_expr_uncovered(input, report)}
			slot = -1
			for parameter, index in parameters {
				if member_name(artifact, artifact.symbols[int(parameter.symbol) - 1]) == name {
					slot = index
					break
				}
			}
			if slot < 0 {return retained_expr_uncovered(input, report)}
			value_id = named_value
		} else if !retained_is_expression(arg_node.kind) || at >= len(parameters) {
			return retained_expr_uncovered(input, report)
		}
		if parameters[slot].bound {return retained_expr_uncovered(input, report)}
		nested := input
		nested.node, nested.expected_type = value_id, parameters[slot].type
		before := 0
		if input.diagnostics != nil {before = input.diagnostics.message_count}
		value, value_error := check_retained_expression(nested, report)
		if value_error != .None {return {}, value_error}
		if (input.diagnostics != nil && input.diagnostics.message_count != before) ||
		   (value.mode != .Value && value.mode != .Variable && value.mode != .Constant) || value.type == 0 {
			return retained_expr_uncovered(input, report)
		}
		is_tuple, tuple_error := retained_operand_is_tuple(data.artifact, value)
		if tuple_error != .None {return {}, tuple_error}
		if is_tuple {
			if named || value.mode != .Value {return retained_expr_uncovered(input, report)}
			tuple_size, size_error := tuple_count(data.artifact, value.type)
			if size_error != .None {return {}, size_error}
			if tuple_size < 1 || tuple_size > len(parameters) - at {return retained_expr_uncovered(input, report)}
			for i in 0..<tuple_size {
				element, element_error := tuple_element(data.artifact, value.type, i)
				if element_error != .None {return {}, element_error}
				equal, equal_error := types_equal(data.artifact, element, parameters[at].type)
				if equal_error != .None {return {}, equal_error}
				if !equal || parameters[at].bound {return retained_expr_uncovered(input, report)}
				parameters[at].bound = true
				at += 1
			}
		} else {
			basic, basic_error := retained_basic_info(data.artifact, value.type)
			if basic_error != .None && basic_error != .Invalid_Kind {return {}, basic_error}
			if basic_error == .None && basic.untyped != .Invalid {
				value, value_error = retained_convert_to_typed(input, value, parameters[slot].type)
				if value_error == .Invalid_Kind || value_error == .Invalid_Value || value_error == .Overflow || value_error == .Truncates {
					return retained_expr_uncovered(input, report)
				}
				if value_error != .None {return {}, value_error}
			}
			equal, equal_error := types_equal(data.artifact, value.type, parameters[slot].type)
			if equal_error != .None {return {}, equal_error}
			if !equal {return retained_expr_uncovered(input, report)}
			parameters[slot].bound = true
			if !named {at += 1}
		}
		next, next_error := syntax.next_sibling(input.tree, current)
		if next_error != .None {return {}, .Invalid_Value}
		current = next
	}
	for parameter in parameters {
		if !parameter.bound {
			return retained_call_missing(input, report, params, results, parameter.symbol, node)
		}
	}
	result, result_error := procedure_result_type(data.artifact, procedure)
	if result_error != .None {return {}, result_error}
	if result == 0 {return {mode = .No_Value, provenance = {input.node, node.span}}, .None}
	return {mode = .Value, type = result, provenance = {input.node, node.span}}, .None
}
