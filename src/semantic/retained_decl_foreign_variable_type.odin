package semantic

import "../syntax"

@(require_results)
retained_prepare_foreign_variable_type :: proc(input: Retained_Check_Input, symbol: Symbol_ID, report: ^Uncovered_Report) -> (Type_ID, Error) {
	member, member_error := retained_foreign_registered_member(input, symbol, report)
	if member_error != .None {return 0, member_error}
	if member.kind != .Variable {return 0, .Invalid_Kind}
	names, names_error := syntax.first_child(input.tree, input.node)
	if names_error != .None || names == 0 {return 0, .Invalid_Value}
	colon, colon_error := syntax.next_sibling(input.tree, names)
	if colon_error != .None || colon == 0 {return 0, .Invalid_Value}
	type_node, type_error := syntax.next_sibling(input.tree, colon)
	if type_error != .None || type_node == 0 {return 0, .Invalid_Value}
	node, node_error := syntax.node(input.tree, type_node)
	if node_error != .None {return 0, .Invalid_Value}
	if node.kind == .Operator {return 0, retained_uncovered_node(input, report)}
	type_input := input
	type_input.node, type_input.expected_type = type_node, 0
	type_input.foreign_syntax = true
	type_input.foreign_proc_declaration = 0
	type_input.foreign_default_convention = ""
	return retained_resolve_type(type_input, report)
}
