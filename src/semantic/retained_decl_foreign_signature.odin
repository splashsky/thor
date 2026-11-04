package semantic

import "../syntax"

@(private="package", require_results)
retained_foreign_procedure_signature :: proc(input: Retained_Check_Input, member: Retained_Foreign_Member, report: ^Uncovered_Report) -> (syntax.Node_ID, Error) {
	part, part_error := syntax.first_child(input.tree, input.node)
	if part_error != .None {return 0, .Invalid_Value}
	values := syntax.Node_ID(0)
	for part != 0 {
		node, node_error := syntax.node(input.tree, part)
		if node_error != .None {return 0, .Invalid_Value}
		if node.kind == .Expression_List {
			if values != 0 {return 0, .Invalid_Value}
			values = part
		}
		part, part_error = syntax.next_sibling(input.tree, part)
		if part_error != .None {return 0, .Invalid_Value}
	}
	if values == 0 {return 0, .Invalid_Value}
	expression, expression_error := syntax.first_child(input.tree, values)
	if expression_error != .None {return 0, .Invalid_Value}
	for ordinal := 0; expression != 0 && ordinal < member.declaration.collected.value_index; ordinal += 1 {
		expression, expression_error = syntax.next_sibling(input.tree, expression)
		if expression_error != .None {return 0, .Invalid_Value}
	}
	if expression == 0 {return 0, .Invalid_Value}
	unwrapped, expression_node, unparen_error := retained_builtin_unparen(input.tree, expression)
	if unparen_error != .None {return 0, unparen_error}
	if expression_node.kind != .Procedure_Expression {return 0, retained_uncovered_node(input, report)}
	signature, signature_error := syntax.first_child(input.tree, unwrapped)
	if signature_error != .None || signature == 0 {return 0, .Invalid_Value}
	signature_node, signature_node_error := syntax.node(input.tree, signature)
	if signature_node_error != .None {return 0, .Invalid_Value}
	if signature_node.kind != .Procedure_Type {return 0, retained_uncovered_node(input, report)}
	return signature, .None
}

@(require_results)
retained_prepare_foreign_procedure :: proc(input: Retained_Check_Input, symbol: Symbol_ID, attributes: Retained_Foreign_Block_Attributes, report: ^Uncovered_Report) -> (Type_ID, Error) {
	member, member_error := retained_foreign_registered_member(input, symbol, report)
	if member_error != .None {return 0, member_error}
	if member.kind != .Procedure {return 0, .Invalid_Kind}
	signature, signature_error := retained_foreign_procedure_signature(input, member, report)
	if signature_error != .None {return 0, signature_error}
	signature_input := input
	signature_input.node = signature
	signature_input.expected_type = 0
	signature_input.foreign_syntax = true
	signature_input.foreign_proc_declaration = signature
	signature_input.foreign_default_convention = attributes.default_convention
	return retained_resolve_type(signature_input, report)
}
