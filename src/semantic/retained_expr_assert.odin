package semantic

import "../syntax"

@(private="package")
retained_expr_assert :: proc(input: Retained_Check_Input, arguments: syntax.Node_ID, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	condition, condition_error := syntax.first_child(input.tree, arguments)
	if condition_error != .None {return {}, .Invalid_Value}
	if condition == 0 {return retained_expr_uncovered(input, report)}
	message, message_error := syntax.next_sibling(input.tree, condition)
	if message_error != .None {return {}, .Invalid_Value}
	if message != 0 {
		next, next_error := syntax.next_sibling(input.tree, message)
		if next_error != .None {return {}, .Invalid_Value}
		if next != 0 {return retained_expr_uncovered(input, report)}
		message_node, node_error := syntax.node(input.tree, message)
		if node_error != .None {return {}, .Invalid_Value}
		for message_node.kind == .Parenthesized_Expression {
			child, child_error := syntax.first_child(input.tree, message)
			if child_error != .None || child == 0 {return {}, .Invalid_Value}
			after, after_error := syntax.next_sibling(input.tree, child)
			if after_error != .None || after != 0 {return {}, .Invalid_Value}
			message = child
			message_node, node_error = syntax.node(input.tree, message)
			if node_error != .None {return {}, .Invalid_Value}
		}
		if message_node.kind != .Literal_Expression ||
		   u64(message_node.tokens.end) != u64(message_node.tokens.start) + 1 {
			return retained_expr_uncovered(input, report)
		}
		token, token_error := syntax.token(input.tree, message_node.tokens.start)
		if token_error != .None || token.span != message_node.span {return {}, .Invalid_Value}
		if token.kind != .String {return retained_expr_uncovered(input, report)}
	}
	condition_input := input
	condition_input.node, condition_input.expected_type = condition, 0
	operand, expression_error := check_retained_expression(condition_input, report)
	if expression_error != .None {return {}, expression_error}
	if operand.mode != .Constant || operand.type == 0 {return retained_expr_uncovered(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	class, class_error := retained_value_class(data.artifact, operand.type)
	if class_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if class_error != .None {return {}, class_error}
	if class != .Bool {return retained_expr_uncovered(input, report)}
	if operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {return {}, .Invalid_Value}
	value := data.values[int(operand.exact) - 1].value
	if value.kind != .Bool {return {}, .Invalid_Value}
	if !value.boolean {return retained_expr_uncovered(input, report)}
	result_type, type_error := retained_untyped_basic(data.artifact, .Bool)
	if type_error != .None {return {}, type_error}
	return {
		mode = .Constant, type = result_type, exact = operand.exact, provenance = {input.node, node.span},
	}, .None
}
