package semantic

import "../syntax"

@(private="package")
retained_expr_or_return :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	if input.enclosing_procedure == 0 {return retained_optional_exit_expression(input, report)}
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	child, child_error := syntax.first_child(input.tree, input.node)
	if child_error != .None || child == 0 {return {}, .Invalid_Value}
	nested := input
	nested.node = child
	value, value_error := check_retained_expression(nested, report)
	if value_error != .None {return {}, value_error}
	if value.mode != .Invalid {return retained_check_optional_exit(input, report, value)}
	operator, operator_error := syntax.next_sibling(input.tree, child)
	if operator_error != .None || operator == 0 {return {}, .Invalid_Value}
	operator_node, node_error := syntax.node(input.tree, operator)
	next, next_error := syntax.next_sibling(input.tree, operator)
	if node_error != .None || next_error != .None || next != 0 ||
	   operator_node.kind != .Operator || u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {
		return {}, .Invalid_Value
	}
	token, token_error := syntax.token(input.tree, operator_node.tokens.start)
	if token_error != .None || token.span != operator_node.span || token.kind != .Kw_Or_Return {
		return {}, .Invalid_Value
	}
	value.provenance = {input.node, node.span}
	return value, .None
}
