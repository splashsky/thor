package semantic

import "../syntax"

@(private="package", require_results)
retained_generic_record_where_invalid :: proc(input: Retained_Check_Input, condition: syntax.Node_ID, report: ^Uncovered_Report) -> Error {
	operator, operator_error := syntax.first_child(input.tree, input.node)
	if operator_error != .None || operator == 0 {return .Invalid_Value}
	node, node_error := syntax.node(input.tree, operator)
	if node_error != .None || node.kind != .Operator {return .Invalid_Value}
	return retained_generic_where_invalid(input, condition, input.snapshot, node.span, report)
}

@(private="package", require_results)
retained_generic_record_where :: proc(input: Retained_Check_Input, clause: syntax.Node_ID, report: ^Uncovered_Report, parameters: []Retained_Generic_Record_Parameter, arguments: []Retained_Operand) -> (bool, Error) {
	operator, operator_error := syntax.first_child(input.tree, clause)
	if operator_error != .None || operator == 0 {return false, .Invalid_Value}
	operator_node, node_error := syntax.node(input.tree, operator)
	list, list_error := syntax.next_sibling(input.tree, operator)
	if node_error != .None || operator_node.kind != .Operator || list_error != .None || list == 0 ||
	   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {return false, .Invalid_Value}
	token, token_error := syntax.token(input.tree, operator_node.tokens.start)
	if token_error != .None || token.kind != .Kw_Where || token.span != operator_node.span {return false, .Invalid_Value}
	list_node, list_node_error := syntax.node(input.tree, list)
	after, after_error := syntax.next_sibling(input.tree, list)
	if list_node_error != .None || list_node.kind != .Expression_List || after_error != .None || after != 0 {
		return false, .Invalid_Value
	}
	condition, condition_error := syntax.first_child(input.tree, list)
	if condition_error != .None {return false, .Invalid_Value}
	if condition == 0 {return false, retained_uncovered_node(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	for condition != 0 {
		nested := input
		nested.node, nested.expected_type = condition, 0
		operand, error := check_retained_expression(nested, report)
		if error != .None {return false, error}
		if operand.type == 0 {return false, retained_uncovered_node(nested, report)}
		class, class_error := retained_value_class(data.artifact, operand.type)
		if class_error == .Invalid_Kind {return false, retained_uncovered_node(nested, report)}
		if class_error != .None {return false, class_error}
		if operand.mode == .Value || operand.mode == .Variable {
			return false, retained_generic_record_where_invalid(input, condition, report)
		}
		if operand.mode != .Constant || operand.exact == 0 ||
		   u64(operand.exact) > u64(len(data.values)) {return false, retained_uncovered_node(nested, report)}
		value := data.values[int(operand.exact) - 1].value
		if class != .Bool {return false, retained_generic_record_where_invalid(input, condition, report)}
		if value.kind != .Bool {return false, retained_uncovered_node(nested, report)}
		if !value.boolean {return false, retained_generic_where_false(input, report, condition, parameters, arguments)}
		condition, condition_error = syntax.next_sibling(input.tree, condition)
		if condition_error != .None {return false, .Invalid_Value}
	}
	return true, .None
}
