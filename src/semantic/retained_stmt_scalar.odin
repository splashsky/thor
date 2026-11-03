package semantic

import "../syntax"

@(private="package", require_results)
retained_stmt_scalar_expression :: proc(tree: syntax.Tree, expression: syntax.Node_ID) -> (bool, Error) {
	current := expression
	for {
		node, node_error := syntax.node(tree, current)
		if node_error != .None {return false, .Invalid_Value}
		#partial switch node.kind {
		case .Identifier_Expression, .Literal_Expression, .Unary_Expression, .Binary_Expression:
			return true, .None
		case .Parenthesized_Expression:
			child, child_error := syntax.first_child(tree, current)
			if child_error != .None || child == 0 {return false, .Invalid_Value}
			next, next_error := syntax.next_sibling(tree, child)
			if next_error != .None || next != 0 {return false, .Invalid_Value}
			current = child
		case:
			return false, .None
		}
	}
}
