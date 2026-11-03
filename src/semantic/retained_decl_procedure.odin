package semantic

import "../syntax"

@(private="package", require_results)
retained_declaration_is_procedure :: proc(tree: syntax.Tree, value_region: syntax.Node_ID, index: int) -> (bool, Error) {
	if value_region == 0 {return false, .None}
	list, list_error := syntax.first_child(tree, value_region)
	if list_error != .None || list == 0 {return false, .Invalid_Value}
	list_node, node_error := syntax.node(tree, list)
	list_next, list_next_error := syntax.next_sibling(tree, list)
	if node_error != .None || list_node.kind != .Expression_List || list_next_error != .None || list_next != 0 {
		return false, .Invalid_Value
	}
	return retained_declaration_list_is_procedure(tree, list, index)
}

@(private="package", require_results)
retained_declaration_list_is_procedure :: proc(tree: syntax.Tree, list: syntax.Node_ID, index: int) -> (bool, Error) {
	expression, expression_error := syntax.first_child(tree, list)
	if expression_error != .None {return false, .Invalid_Value}
	for ordinal := 0; expression != 0 && ordinal < index; ordinal += 1 {
		expression, expression_error = syntax.next_sibling(tree, expression)
		if expression_error != .None {return false, .Invalid_Value}
	}
	if expression == 0 {return false, .None}
	return retained_expression_is_procedure(tree, expression)
}

@(private="package", require_results)
retained_expression_is_procedure :: proc(tree: syntax.Tree, expression: syntax.Node_ID) -> (bool, Error) {
	current := expression
	for {
		node, error := syntax.node(tree, current)
		if error != .None {return false, .Invalid_Value}
		if node.kind == .Call_Policy_Expression {
			operator, operator_error := syntax.first_child(tree, current)
			if operator_error != .None || operator == 0 {return false, .Invalid_Value}
			name, name_error := syntax.next_sibling(tree, operator)
			if name_error != .None || name == 0 {return false, .Invalid_Value}
			value, value_error := syntax.next_sibling(tree, name)
			if value_error != .None || value == 0 {return false, .Invalid_Value}
			operator_node, operator_node_error := syntax.node(tree, operator)
			name_node, name_node_error := syntax.node(tree, name)
			policy_next, policy_next_error := syntax.next_sibling(tree, value)
			if operator_node_error != .None || operator_node.kind != .Operator ||
			   name_node_error != .None || name_node.kind != .Name ||
			   policy_next_error != .None || policy_next != 0 {return false, .Invalid_Value}
			current = value
			continue
		}
		if node.kind != .Parenthesized_Expression {return node.kind == .Procedure_Expression, .None}
		child, child_error := syntax.first_child(tree, current)
		if child_error != .None || child == 0 {return false, .Invalid_Value}
		child_next, child_next_error := syntax.next_sibling(tree, child)
		if child_next_error != .None || child_next != 0 {return false, .Invalid_Value}
		current = child
	}
}
