package semantic

import "../syntax"

@(private="package")
retained_stmt_block :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	child, child_error := syntax.first_child(input.tree, input.node)
	if child_error != .None {return .Invalid_Value}
	for current := child; current != 0; {
		node, node_error := syntax.node(input.tree, current)
		if node_error != .None {return .Invalid_Value}
		if node.kind != .Empty_Statement && node.kind != .Block_Statement &&
		   node.kind != .Expression_Statement && node.kind != .If_Statement &&
		   node.kind != .Assignment_Statement {
			uncovered := input
			uncovered.node = current
			return retained_uncovered_node(uncovered, report)
		}
		next, next_error := syntax.next_sibling(input.tree, current)
		if next_error != .None {return .Invalid_Value}
		current = next
	}
	data := (^Retained_Checker_Data)(input.checker)
	scope, scope_error := artifact_scope(data.artifact, input.scope, .Block)
	if scope_error != .None {return scope_error}
	nested := input
	nested.scope = scope
	nested.expected_type = 0
	for current := child; current != 0; {
		nested.node = current
		if error := check_retained_statement(nested, report); error != .None {return error}
		next, next_error := syntax.next_sibling(input.tree, current)
		if next_error != .None {return .Invalid_Value}
		current = next
	}
	return .None
}
