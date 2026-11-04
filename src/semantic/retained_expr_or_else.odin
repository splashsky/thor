package semantic

import "../syntax"

@(private="package")
retained_expr_or_else :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	left, left_error := syntax.first_child(input.tree, input.node)
	if left_error != .None || left == 0 {return {}, .Invalid_Value}
	operator, operator_error := syntax.next_sibling(input.tree, left)
	if operator_error != .None || operator == 0 {return {}, .Invalid_Value}
	right, right_error := syntax.next_sibling(input.tree, operator)
	if right_error != .None || right == 0 {return {}, .Invalid_Value}
	after, after_error := syntax.next_sibling(input.tree, right)
	operator_node, operator_node_error := syntax.node(input.tree, operator)
	if after_error != .None || after != 0 || operator_node_error != .None ||
	   operator_node.kind != .Operator || u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {
		return {}, .Invalid_Value
	}
	token, token_error := syntax.token(input.tree, operator_node.tokens.start)
	if token_error != .None || token.kind != .Kw_Or_Else || token.span != operator_node.span {
		return {}, .Invalid_Value
	}
	left_input := input
	left_input.node = left
	value, value_error := check_retained_expression(left_input, report)
	if value_error != .None {return {}, value_error}
	if value.type == 0 {return retained_expr_uncovered(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	result_type, status_type, split_error := retained_optional_split(input.checker, input.tree, value)
	if split_error == .Uncovered_Construct {return retained_expr_uncovered(input, report)}
	if split_error != .None {return {}, split_error}
	if result_type == 0 {return retained_expr_uncovered(input, report)}
	status_class, status_class_error := retained_value_class(data.artifact, status_type)
	if status_class_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if status_class_error != .None {return {}, status_class_error}
	if status_class != .Bool {return retained_expr_uncovered(input, report)}
	has_call, call_error := retained_expression_contains_call(input.tree, right)
	if call_error != .None {return {}, call_error}
	if has_call {return retained_expr_uncovered(input, report)}
	right_input := input
	right_input.node, right_input.expected_type = right, result_type
	fallback, fallback_error := check_retained_expression(right_input, report)
	if fallback_error != .None {return {}, fallback_error}
	if fallback.type == 0 || fallback.mode != .Value && fallback.mode != .Variable && fallback.mode != .Constant {
		return retained_expr_uncovered(input, report)
	}
	basic, basic_error := retained_basic_info(data.artifact, fallback.type)
	if basic_error != .None && basic_error != .Invalid_Kind {return {}, basic_error}
	if basic_error == .None && basic.untyped != .Invalid {
		fallback, fallback_error = retained_convert_to_typed(input, fallback, result_type)
		if fallback_error == .Invalid_Kind || fallback_error == .Invalid_Value ||
		   fallback_error == .Overflow || fallback_error == .Truncates {
			return retained_expr_uncovered(input, report)
		}
		if fallback_error != .None {return {}, fallback_error}
	}
	equal, equal_error := types_equal(data.artifact, fallback.type, result_type)
	if equal_error != .None {return {}, equal_error}
	if !equal {return retained_expr_uncovered(input, report)}
	return {mode = .Value, type = result_type, provenance = {input.node, node.span}}, .None
}
