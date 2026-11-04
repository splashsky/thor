package semantic

import "../syntax"

@(require_results)
retained_check_foreign_block :: proc(input: Retained_Check_Input, pending: ^Retained_Pending_Foreign, report: ^Uncovered_Report) -> (bool, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return false, error}
	if node.kind != .Foreign_Block_Declaration || !retained_pending_foreign_valid(pending) {
		return false, .Invalid_Value
	}
	block := syntax.Node_Ref{input.node, node.span}
	found := false
	for entry in pending.blocks[:pending.block_count] {
		if entry.block != block || entry.scope != input.scope {continue}
		if found {return false, .Invalid_Value}
		found = true
	}
	if !found {return false, retained_uncovered_node(input, report)}
	body, matched, body_error := retained_foreign_block(input.tree, input.node)
	if body_error != .None {return false, body_error}
	if !matched {return false, .Invalid_Value}
	for member in pending.members[:pending.member_count] {
		if member.block != block {continue}
		uncovered := input
		uncovered.node = member.declaration.declaration
		return false, retained_uncovered_node(uncovered, report)
	}
	child, child_error := syntax.first_child(input.tree, body)
	if child_error != .None {return false, .Invalid_Value}
	for child != 0 {
		part, part_error := syntax.node(input.tree, child)
		if part_error != .None {return false, .Invalid_Value}
		if part.kind == .When_Statement {
			conditional := syntax.Node_Ref{child, part.span}
			matched_when := false
			for entry in pending.whens[:pending.when_count] {
				if entry.scope != input.scope || entry.block != block || entry.conditional != conditional {continue}
				if matched_when {return false, .Invalid_Value}
				matched_when = true
				if !entry.complete {
					uncovered := input
					uncovered.node = child
					return false, retained_uncovered_node(uncovered, report)
				}
			}
			if !matched_when {
				uncovered := input
				uncovered.node = child
				return false, retained_uncovered_node(uncovered, report)
			}
		} else if part.kind != .Empty_Statement {
			uncovered := input
			uncovered.node = child
			return false, retained_uncovered_node(uncovered, report)
		}
		child, child_error = syntax.next_sibling(input.tree, child)
		if child_error != .None {return false, .Invalid_Value}
	}
	_, valid, attributes_error := retained_check_foreign_block_attributes(input, report)
	return valid, attributes_error
}
