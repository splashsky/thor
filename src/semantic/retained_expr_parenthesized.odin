package semantic

import "../syntax"

@(private="package")
retained_expr_parenthesized :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	nested := input
	for {
		child, child_error := syntax.first_child(input.tree, nested.node)
		if child_error != .None || child == 0 {return {}, .Invalid_Value}
		next, next_error := syntax.next_sibling(input.tree, child)
		if next_error != .None || next != 0 {return {}, .Invalid_Value}
		nested.node = child
		child_node, node_error := syntax.node(input.tree, child)
		if node_error != .None {return {}, .Invalid_Value}
		if child_node.kind != .Parenthesized_Expression {break}
	}
	operand, check_error := check_retained_expression(nested, report)
	if check_error != .None {return {}, check_error}
	operand.provenance = {input.node, node.span}
	return operand, .None
}
