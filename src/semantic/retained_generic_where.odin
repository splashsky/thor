package semantic

import "../syntax"

@(private="package", require_results)
retained_generic_record_where :: proc(input: Retained_Check_Input, clause: syntax.Node_ID, report: ^Uncovered_Report) -> Error {
	operator, operator_error := syntax.first_child(input.tree, clause)
	if operator_error != .None || operator == 0 {return .Invalid_Value}
	operator_node, node_error := syntax.node(input.tree, operator)
	list, list_error := syntax.next_sibling(input.tree, operator)
	if node_error != .None || operator_node.kind != .Operator || list_error != .None || list == 0 ||
	   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {return .Invalid_Value}
	token, token_error := syntax.token(input.tree, operator_node.tokens.start)
	if token_error != .None || token.kind != .Kw_Where || token.span != operator_node.span {return .Invalid_Value}
	list_node, list_node_error := syntax.node(input.tree, list)
	after, after_error := syntax.next_sibling(input.tree, list)
	if list_node_error != .None || list_node.kind != .Expression_List || after_error != .None || after != 0 {
		return .Invalid_Value
	}
	condition, condition_error := syntax.first_child(input.tree, list)
	if condition_error != .None {return .Invalid_Value}
	if condition == 0 {return retained_uncovered_node(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	for condition != 0 {
		nested := input
		nested.node, nested.expected_type = condition, 0
		operand, error := check_retained_expression(nested, report)
		if error != .None {return error}
		if operand.mode != .Constant || operand.type == 0 || operand.exact == 0 ||
		   u64(operand.exact) > u64(len(data.values)) {return retained_uncovered_node(nested, report)}
		class, class_error := retained_value_class(data.artifact, operand.type)
		if class_error == .Invalid_Kind {return retained_uncovered_node(nested, report)}
		if class_error != .None {return class_error}
		value := data.values[int(operand.exact) - 1].value
		if class != .Bool || value.kind != .Bool || !value.boolean {
			return retained_uncovered_node(nested, report)
		}
		condition, condition_error = syntax.next_sibling(input.tree, condition)
		if condition_error != .None {return .Invalid_Value}
	}
	return .None
}
