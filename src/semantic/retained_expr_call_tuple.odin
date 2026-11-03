package semantic

import "../syntax"

@(private="package")
retained_expr_tuple_call :: proc(
	input: Retained_Check_Input, report: ^Uncovered_Report, procedure: Type_ID,
	parameters: Scope_ID, argument: syntax.Node_ID, parameter_count: int, node: syntax.Node,
) -> (Retained_Operand, Error) {
	arg_node, node_error := syntax.node(input.tree, argument)
	if node_error != .None {return {}, .Invalid_Value}
	if arg_node.kind == .Named_Argument {return retained_expr_uncovered(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	first_type: Type_ID
	for symbol in artifact.symbols {
		if symbol.scope == parameters {
			first_type = symbol.type
			break
		}
	}
	if first_type == 0 {return {}, .Invalid_Type}
	argument_input := input
	argument_input.node = argument
	argument_input.expected_type = first_type
	value, value_error := check_retained_expression(argument_input, report)
	if value_error != .None {return {}, value_error}
	if value.mode != .Value || value.type == 0 {return retained_expr_uncovered(input, report)}
	count, count_error := tuple_count(data.artifact, value.type)
	if count_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if count_error != .None {return {}, count_error}
	if count != parameter_count {return retained_expr_uncovered(input, report)}
	index := 0
	for symbol in artifact.symbols {
		if symbol.scope != parameters {continue}
		element, element_error := tuple_element(data.artifact, value.type, index)
		if element_error != .None {return {}, element_error}
		equal, equal_error := types_equal(data.artifact, element, symbol.type)
		if equal_error != .None {return {}, equal_error}
		if !equal {return retained_expr_uncovered(input, report)}
		index += 1
	}
	result, result_error := procedure_result_type(data.artifact, procedure)
	if result_error != .None {return {}, result_error}
	if result == 0 {return {mode = .No_Value, provenance = {input.node, node.span}}, .None}
	return {mode = .Value, type = result, provenance = {input.node, node.span}}, .None
}
