package semantic

import "../syntax"

@(private="package")
retained_stmt_block :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	child, child_error := syntax.first_child(input.tree, input.node)
	if child_error != .None {return .Invalid_Value}
	for current := child; current != 0; {
		node, node_error := syntax.node(input.tree, current)
		if node_error != .None {return .Invalid_Value}
		if node.kind == .Return_Statement {
			block, block_error := syntax.node(input.tree, input.node)
			if block_error != .None {return .Invalid_Value}
			region, region_error := syntax.node(input.tree, block.parent)
			if region_error != .None {return .Invalid_Value}
			if region.kind != .Region {
				uncovered := input
				uncovered.node = current
				return retained_uncovered_node(uncovered, report)
			}
			procedure, procedure_error := syntax.node(input.tree, region.parent)
			if procedure_error != .None {return .Invalid_Value}
			if procedure.kind != .Procedure_Expression {
				uncovered := input
				uncovered.node = current
				return retained_uncovered_node(uncovered, report)
			}
			following, following_error := syntax.next_sibling(input.tree, current)
			if following_error != .None {return .Invalid_Value}
			for following != 0 {
				next_node, next_node_error := syntax.node(input.tree, following)
				if next_node_error != .None {return .Invalid_Value}
				if next_node.kind != .Empty_Statement {
					uncovered := input
					uncovered.node = current
					return retained_uncovered_node(uncovered, report)
				}
				following, following_error = syntax.next_sibling(input.tree, following)
				if following_error != .None {return .Invalid_Value}
			}
		}
		if node.kind != .Empty_Statement && node.kind != .Block_Statement &&
		   node.kind != .Expression_Statement && node.kind != .If_Statement &&
		   node.kind != .Assignment_Statement && node.kind != .Return_Statement {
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
