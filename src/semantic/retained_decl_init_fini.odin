package semantic

import "../source"
import "../syntax"

@(private="package", require_results)
retained_single_init_fini_attribute :: proc(input: Retained_Check_Input, declaration_id: syntax.Node_ID, declaration: syntax.Node) -> (bool, Error) {
	parent, parent_error := syntax.node(input.tree, declaration.parent)
	if parent_error != .None {return false, .Invalid_Value}
	if parent.kind != .Attributed_Declaration || parent.parent != 1 {return false, .None}
	list, list_error := syntax.first_child(input.tree, declaration.parent)
	if list_error != .None || list == 0 {return false, .Invalid_Value}
	list_node, node_error := syntax.node(input.tree, list)
	after, after_error := syntax.next_sibling(input.tree, list)
	if node_error != .None || after_error != .None {return false, .Invalid_Value}
	if list_node.kind != .Attribute_List || after != declaration_id {return false, .None}
	group, group_error := syntax.first_child(input.tree, list)
	if group_error != .None || group == 0 {return false, .Invalid_Value}
	next_group, next_error := syntax.next_sibling(input.tree, group)
	if next_error != .None {return false, .Invalid_Value}
	if next_group != 0 {return false, .None}
	group_node, group_node_error := syntax.node(input.tree, group)
	operator, operator_error := syntax.first_child(input.tree, group)
	if group_node_error != .None || operator_error != .None || operator == 0 {return false, .Invalid_Value}
	if group_node.kind != .Attribute_Group {return false, .None}
	operator_node, operator_node_error := syntax.node(input.tree, operator)
	contents, contents_error := syntax.next_sibling(input.tree, operator)
	if operator_node_error != .None || contents_error != .None || contents == 0 {return false, .Invalid_Value}
	if operator_node.kind != .Operator || u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {
		return false, .None
	}
	operator_token, token_error := syntax.token(input.tree, operator_node.tokens.start)
	if token_error != .None {return false, .Invalid_Value}
	if operator_token.kind != .At || operator_token.span != operator_node.span {return false, .None}
	after_contents, after_contents_error := syntax.next_sibling(input.tree, contents)
	if after_contents_error != .None {return false, .Invalid_Value}
	if after_contents != 0 {return false, .None}
	contents_node, contents_node_error := syntax.node(input.tree, contents)
	if contents_node_error != .None {return false, .Invalid_Value}
	name := contents
	if contents_node.kind == .Attribute_Argument_List {
		entry, entry_error := syntax.first_child(input.tree, contents)
		if entry_error != .None || entry == 0 {return false, .Invalid_Value}
		after_entry, after_entry_error := syntax.next_sibling(input.tree, entry)
		if after_entry_error != .None {return false, .Invalid_Value}
		if after_entry != 0 {return false, .None}
		entry_node, entry_node_error := syntax.node(input.tree, entry)
		if entry_node_error != .None {return false, .Invalid_Value}
		if entry_node.kind != .Attribute_Entry {return false, .None}
		name, entry_error = syntax.first_child(input.tree, entry)
		if entry_error != .None || name == 0 {return false, .Invalid_Value}
		after_name, after_name_error := syntax.next_sibling(input.tree, name)
		if after_name_error != .None {return false, .Invalid_Value}
		if after_name != 0 {return false, .None}
	}
	name_node, name_error := syntax.node(input.tree, name)
	if name_error != .None {return false, .Invalid_Value}
	if name_node.kind != .Name || u64(name_node.tokens.end) != u64(name_node.tokens.start) + 1 {
		return false, .None
	}
	name_token, name_token_error := syntax.token(input.tree, name_node.tokens.start)
	if name_token_error != .None {return false, .Invalid_Value}
	if name_token.kind != .Identifier || name_token.span != name_node.span {return false, .None}
	view, view_error := source.view(input.snapshot)
	if view_error != .None || name_node.span.file != view.file ||
	   name_node.span.end < name_node.span.start || name_node.span.end > u64(len(view.text)) {
		return false, .Invalid_Value
	}
	spelling := view.text[int(name_node.span.start):int(name_node.span.end)]
	return spelling == "init" || spelling == "fini", .None
}
