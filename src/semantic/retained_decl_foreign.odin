package semantic

import "../source"
import "../syntax"

@(private="package", require_results)
retained_foreign_import :: proc(tree: syntax.Tree, item: syntax.Node_ID, text: string) -> (syntax.Node_ID, source.Span, bool, bool, Error) {
	node, error := syntax.node(tree, item)
	if error != .None {return 0, {}, false, false, .Invalid_Value}
	declaration := item
	list := syntax.Node_ID(0)
	if node.kind == .Attributed_Declaration {
		list, error = syntax.first_child(tree, item)
		if error != .None || list == 0 {return 0, {}, false, false, .Invalid_Value}
		declaration, error = syntax.next_sibling(tree, list)
		if error != .None || declaration == 0 {return 0, {}, false, false, .Invalid_Value}
		next, next_error := syntax.next_sibling(tree, declaration)
		if next_error != .None || next != 0 {return 0, {}, false, false, .Invalid_Value}
		node, error = syntax.node(tree, declaration)
		if error != .None {return 0, {}, false, false, .Invalid_Value}
	}
	if node.kind == .Region {
		declaration, error = syntax.first_child(tree, declaration)
		if error != .None || declaration == 0 {return 0, {}, false, false, .Invalid_Value}
		next, next_error := syntax.next_sibling(tree, declaration)
		if next_error != .None || next != 0 {return 0, {}, false, false, .Invalid_Value}
		node, error = syntax.node(tree, declaration)
		if error != .None {return 0, {}, false, false, .Invalid_Value}
	}
	if node.kind != .Foreign_Import_Declaration {return 0, {}, false, false, .None}
	child, child_error := syntax.first_child(tree, declaration)
	if child_error != .None {return 0, {}, false, false, .Invalid_Value}
	name := source.Span{}
	for child != 0 {
		part, part_error := syntax.node(tree, child)
		if part_error != .None {return 0, {}, false, false, .Invalid_Value}
		if part.kind == .Name {
			if name.file != 0 {return 0, {}, false, false, .Invalid_Value}
			name = part.span
		}
		child, child_error = syntax.next_sibling(tree, child)
		if child_error != .None {return 0, {}, false, false, .Invalid_Value}
	}
	if name.file == 0 {return 0, {}, false, false, .None}
	if name.end <= name.start || name.end > u64(len(text)) {return 0, {}, false, false, .Invalid_Value}
	exported := false
	if list != 0 {
		list_node, list_error := syntax.node(tree, list)
		if list_error != .None || list_node.kind != .Attribute_List {return 0, {}, false, false, .Invalid_Value}
		group, group_error := syntax.first_child(tree, list)
		if group_error != .None {return 0, {}, false, false, .Invalid_Value}
		for group != 0 {
			group_node, group_node_error := syntax.node(tree, group)
			operator, operator_error := syntax.first_child(tree, group)
			if group_node_error != .None || group_node.kind != .Attribute_Group ||
			   operator_error != .None || operator == 0 {return 0, {}, false, false, .Invalid_Value}
			contents, contents_error := syntax.next_sibling(tree, operator)
			if contents_error != .None || contents == 0 {return 0, {}, false, false, .Invalid_Value}
			contents_node, contents_node_error := syntax.node(tree, contents)
			if contents_node_error != .None {return 0, {}, false, false, .Invalid_Value}
			single := contents_node.kind == .Name
			entry := contents
			if !single {
				if contents_node.kind != .Attribute_Argument_List {return 0, {}, false, false, .Invalid_Value}
				entry, contents_error = syntax.first_child(tree, contents)
				if contents_error != .None {return 0, {}, false, false, .Invalid_Value}
			}
			for entry != 0 {
				attribute := entry
				if !single {
					entry_node, entry_error := syntax.node(tree, entry)
					if entry_error != .None || entry_node.kind != .Attribute_Entry {return 0, {}, false, false, .Invalid_Value}
					attribute, entry_error = syntax.first_child(tree, entry)
					if entry_error != .None || attribute == 0 {return 0, {}, false, false, .Invalid_Value}
				}
				attribute_node, attribute_error := syntax.node(tree, attribute)
				if attribute_error != .None || attribute_node.kind != .Name ||
				   attribute_node.span.end < attribute_node.span.start || attribute_node.span.end > u64(len(text)) {
					return 0, {}, false, false, .Invalid_Value
				}
				if text[int(attribute_node.span.start):int(attribute_node.span.end)] == "export" {exported = true}
				if single {break}
				entry, contents_error = syntax.next_sibling(tree, entry)
				if contents_error != .None {return 0, {}, false, false, .Invalid_Value}
			}
			group, group_error = syntax.next_sibling(tree, group)
			if group_error != .None {return 0, {}, false, false, .Invalid_Value}
		}
	}
	return declaration, name, exported, true, .None
}
