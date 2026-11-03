package semantic

import "../syntax"

@(private="package", require_results)
retained_nonprivate_attributed_declaration :: proc(tree: syntax.Tree, item: syntax.Node_ID, text: string) -> (syntax.Node_ID, bool, Error) {
	list, list_error := syntax.first_child(tree, item)
	if list_error != .None || list == 0 {return 0, false, .Invalid_Value}
	declaration, declaration_error := syntax.next_sibling(tree, list)
	if declaration_error != .None || declaration == 0 {return 0, false, .Invalid_Value}
	next, next_error := syntax.next_sibling(tree, declaration)
	list_node, list_node_error := syntax.node(tree, list)
	declaration_node, declaration_node_error := syntax.node(tree, declaration)
	if next_error != .None || list_node_error != .None || declaration_node_error != .None {return 0, false, .Invalid_Value}
	if next != 0 || list_node.kind != .Attribute_List || declaration_node.kind != .Value_Declaration {
		return 0, false, .None
	}
	group, group_error := syntax.first_child(tree, list)
	if group_error != .None {return 0, false, .Invalid_Value}
	for group != 0 {
		group_node, group_node_error := syntax.node(tree, group)
		operator, operator_error := syntax.first_child(tree, group)
		if group_node_error != .None || operator_error != .None || operator == 0 {return 0, false, .Invalid_Value}
		if group_node.kind != .Attribute_Group {return 0, false, .None}
		operator_node, operator_node_error := syntax.node(tree, operator)
		contents, contents_error := syntax.next_sibling(tree, operator)
		if operator_node_error != .None || contents_error != .None || contents == 0 {return 0, false, .Invalid_Value}
		next, next_error = syntax.next_sibling(tree, contents)
		if next_error != .None {return 0, false, .Invalid_Value}
		if operator_node.kind != .Operator || next != 0 {return 0, false, .None}
		contents_node, contents_node_error := syntax.node(tree, contents)
		if contents_node_error != .None {return 0, false, .Invalid_Value}
		single := contents_node.kind == .Name
		entry := contents
		if !single {
			if contents_node.kind != .Attribute_Argument_List {return 0, false, .None}
			entry, contents_error = syntax.first_child(tree, contents)
			if contents_error != .None {return 0, false, .Invalid_Value}
		}
		for entry != 0 {
			entry_node, entry_node_error := syntax.node(tree, entry)
			if entry_node_error != .None {return 0, false, .Invalid_Value}
			name := entry
			if !single {
				if entry_node.kind != .Attribute_Entry {return 0, false, .None}
				name, contents_error = syntax.first_child(tree, entry)
				if contents_error != .None || name == 0 {return 0, false, .Invalid_Value}
			}
			name_node, name_error := syntax.node(tree, name)
			if name_error != .None || name_node.span.end < name_node.span.start ||
			   name_node.span.end > u64(len(text)) {return 0, false, .Invalid_Value}
			if name_node.kind != .Name {return 0, false, .None}
			if text[int(name_node.span.start):int(name_node.span.end)] == "private" {return 0, false, .None}
			if single {break}
			entry, contents_error = syntax.next_sibling(tree, entry)
			if contents_error != .None {return 0, false, .Invalid_Value}
		}
		group, group_error = syntax.next_sibling(tree, group)
		if group_error != .None {return 0, false, .Invalid_Value}
	}
	return declaration, true, .None
}
