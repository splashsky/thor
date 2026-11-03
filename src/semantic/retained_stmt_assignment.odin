package semantic

import "../source"
import "../syntax"

@(private="package")
retained_stmt_assignment :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	left, left_error := syntax.first_child(input.tree, input.node)
	if left_error != .None || left == 0 {return .Invalid_Value}
	left_node, left_node_error := syntax.node(input.tree, left)
	if left_node_error != .None || left_node.kind != .Expression_List {return .Invalid_Value}
	target, target_error := syntax.first_child(input.tree, left)
	if target_error != .None || target == 0 {return .Invalid_Value}
	next, next_error := syntax.next_sibling(input.tree, target)
	if next_error != .None {return .Invalid_Value}
	if next != 0 {return retained_uncovered_node(input, report)}
	target_node, target_node_error := syntax.node(input.tree, target)
	if target_node_error != .None {return .Invalid_Value}
	if target_node.kind != .Identifier_Expression {return retained_uncovered_node(input, report)}
	view, view_error := source.view(input.snapshot)
	if view_error != .None || target_node.span.end < target_node.span.start ||
	   target_node.span.end > u64(len(view.text)) {return .Invalid_Value}
	if view.text[int(target_node.span.start):int(target_node.span.end)] != "_" {
		return retained_uncovered_node(input, report)
	}
	operator_id, operator_error := syntax.next_sibling(input.tree, left)
	if operator_error != .None || operator_id == 0 {return .Invalid_Value}
	operator_node, operator_node_error := syntax.node(input.tree, operator_id)
	if operator_node_error != .None || operator_node.kind != .Operator ||
	   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {return .Invalid_Value}
	operator, token_error := syntax.token(input.tree, operator_node.tokens.start)
	if token_error != .None {return .Invalid_Value}
	if operator.kind != .Assign {return retained_uncovered_node(input, report)}
	right, right_error := syntax.next_sibling(input.tree, operator_id)
	if right_error != .None || right == 0 {return .Invalid_Value}
	right_node, right_node_error := syntax.node(input.tree, right)
	if right_node_error != .None || right_node.kind != .Expression_List {return .Invalid_Value}
	next, next_error = syntax.next_sibling(input.tree, right)
	if next_error != .None || next != 0 {return .Invalid_Value}
	expression, expression_error := syntax.first_child(input.tree, right)
	if expression_error != .None || expression == 0 {return .Invalid_Value}
	next, next_error = syntax.next_sibling(input.tree, expression)
	if next_error != .None {return .Invalid_Value}
	if next != 0 {return retained_uncovered_node(input, report)}
	scalar, scalar_error := retained_stmt_scalar_expression(input.tree, expression)
	if scalar_error != .None {return scalar_error}
	if !scalar {
		uncovered := input
		uncovered.node = expression
		return retained_uncovered_node(uncovered, report)
	}
	nested := input
	nested.node, nested.expected_type = expression, 0
	operand, check_error := check_retained_expression(nested, report)
	if check_error != .None {return check_error}
	if operand.mode == .Map_Index || operand.mode == .Optional_Ok || operand.mode == .Optional_Ok_Pointer {
		return retained_uncovered_node(nested, report)
	}
	_, assignment_error := retained_check_assignment(nested, operand, 0, "assignment to '_' identifier", false, report)
	return assignment_error
}
