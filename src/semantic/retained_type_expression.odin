package semantic

import "../syntax"

@(private="package", require_results)
retained_expr_type :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := syntax.node(input.tree, input.node)
	if error != .None {return {}, .Invalid_Value}
	if node.kind == .Helper_Type {
		hash, hash_error := syntax.first_child(input.tree, input.node)
		if hash_error != .None || hash == 0 {return {}, .Invalid_Value}
		hash_node, hash_node_error := syntax.node(input.tree, hash)
		name, name_error := syntax.next_sibling(input.tree, hash)
		if hash_node_error != .None || hash_node.kind != .Operator || name_error != .None || name == 0 {return {}, .Invalid_Value}
		name_node, name_node_error := syntax.node(input.tree, name)
		child, child_error := syntax.next_sibling(input.tree, name)
		if name_node_error != .None || name_node.kind != .Name || child_error != .None || child == 0 {return {}, .Invalid_Value}
		next, next_error := syntax.next_sibling(input.tree, child)
		if next_error != .None || next != 0 {return {}, .Invalid_Value}
		nested := input
		nested.node, nested.expected_type = child, 0
		operand, expression_error := check_retained_expression(nested, report)
		if expression_error != .None {return {}, expression_error}
		if operand.mode != .Type {return retained_expr_uncovered(input, report)}
		operand.provenance = {input.node, node.span}
		return operand, .None
	}
	type, type_error := retained_resolve_type(input, report)
	if type_error != .None {return {}, type_error}
	return {mode = .Type, type = type, provenance = {input.node, node.span}}, .None
}
