package semantic

import "../source"
import "../syntax"

@(private="package", require_results)
retained_aggregate_tag_name :: proc(input: Retained_Check_Input, tag: syntax.Node_ID) -> (string, bool, Error) {
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return "", false, .Invalid_Value}
	node, node_error := syntax.node(input.tree, tag)
	hash, hash_error := syntax.first_child(input.tree, tag)
	if node_error != .None || node.kind != .Aggregate_Tag || hash_error != .None || hash == 0 {
		return "", false, .Invalid_Value
	}
	hash_node, hash_node_error := syntax.node(input.tree, hash)
	name, name_error := syntax.next_sibling(input.tree, hash)
	if hash_node_error != .None || hash_node.kind != .Operator || name_error != .None || name == 0 {
		return "", false, .Invalid_Value
	}
	name_node, name_node_error := syntax.node(input.tree, name)
	after, after_error := syntax.next_sibling(input.tree, name)
	if name_node_error != .None || name_node.kind != .Name || after_error != .None ||
	   name_node.span.end < name_node.span.start || name_node.span.end > u64(len(view.text)) {
		return "", false, .Invalid_Value
	}
	return view.text[int(name_node.span.start):int(name_node.span.end)], after != 0, .None
}
