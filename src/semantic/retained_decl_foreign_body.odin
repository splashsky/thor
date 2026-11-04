package semantic

import "../diagnostic"
import "../syntax"

@(require_results)
retained_check_foreign_procedure_body :: proc(input: Retained_Check_Input, symbol: Symbol_ID, report: ^Uncovered_Report) -> (bool, Error) {
	member, member_error := retained_foreign_registered_member(input, symbol, report)
	if member_error != .None {return false, member_error}
	if member.kind != .Procedure {return false, .Invalid_Kind}
	part, part_error := syntax.first_child(input.tree, input.node)
	if part_error != .None {return false, .Invalid_Value}
	values := syntax.Node_ID(0)
	for part != 0 {
		node, node_error := syntax.node(input.tree, part)
		if node_error != .None {return false, .Invalid_Value}
		if node.kind == .Expression_List {
			if values != 0 {return false, .Invalid_Value}
			values = part
		}
		part, part_error = syntax.next_sibling(input.tree, part)
		if part_error != .None {return false, .Invalid_Value}
	}
	if values == 0 {return false, .Invalid_Value}
	expression, expression_error := syntax.first_child(input.tree, values)
	if expression_error != .None {return false, .Invalid_Value}
	for ordinal := 0; expression != 0 && ordinal < member.declaration.collected.value_index; ordinal += 1 {
		expression, expression_error = syntax.next_sibling(input.tree, expression)
		if expression_error != .None {return false, .Invalid_Value}
	}
	if expression == 0 {return false, .Invalid_Value}
	unwrapped, expression_node, unparen_error := retained_builtin_unparen(input.tree, expression)
	if unparen_error != .None {return false, unparen_error}
	if expression_node.kind != .Procedure_Expression {return false, retained_uncovered_node(input, report)}
	signature, signature_error := syntax.first_child(input.tree, unwrapped)
	if signature_error != .None || signature == 0 {return false, .Invalid_Value}
	body, body_error := syntax.next_sibling(input.tree, signature)
	if body_error != .None || body == 0 {return false, .Invalid_Value}
	body_node, body_node_error := syntax.node(input.tree, body)
	after, after_error := syntax.next_sibling(input.tree, body)
	if body_node_error != .None || after_error != .None || after != 0 {return false, .Invalid_Value}
	if body_node.kind == .Operator && body_node.tokens.end == body_node.tokens.start + 1 {
		token, token_error := syntax.token(input.tree, body_node.tokens.start)
		if token_error != .None {return false, .Invalid_Value}
		if token.kind == .Undefined {return true, .None}
	}
	blocked := input
	blocked.node = body
	if body_node.kind != .Region {return false, retained_uncovered_node(blocked, report)}
	block, block_error := syntax.first_child(input.tree, body)
	if block_error != .None || block == 0 {return false, .Invalid_Value}
	block_node, block_node_error := syntax.node(input.tree, block)
	after_block, after_block_error := syntax.next_sibling(input.tree, block)
	if block_node_error != .None || after_block_error != .None || after_block != 0 {
		return false, .Invalid_Value
	}
	if block_node.kind != .Block_Statement {return false, retained_uncovered_node(blocked, report)}
	if input.diagnostics == nil {return false, retained_uncovered_node(blocked, report)}
	diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM070", severity = .Error, primary = block_node.span,
		message = "A foreign procedure cannot have a body",
	})
	if diagnostic_error != .None {return false, diagnostic_error}
	return false, .None
}
