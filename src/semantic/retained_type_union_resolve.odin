package semantic

import "../source"
import "../syntax"

@(private="package", require_results)
retained_union_tags :: proc(input: Retained_Check_Input, tags: syntax.Node_ID, report: ^Uncovered_Report) -> (Nil_Policy, Error) {
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return .Invalid, .Invalid_Value}
	tag, error := syntax.first_child(input.tree, tags)
	if error != .None {return .Invalid, .Invalid_Value}
	policy := Nil_Policy.Tagged
	for tag != 0 {
		node, node_error := syntax.node(input.tree, tag)
		hash, hash_error := syntax.first_child(input.tree, tag)
		if node_error != .None || node.kind != .Aggregate_Tag || hash_error != .None || hash == 0 {
			return .Invalid, .Invalid_Value
		}
		hash_node, hash_node_error := syntax.node(input.tree, hash)
		name, name_error := syntax.next_sibling(input.tree, hash)
		if hash_node_error != .None || hash_node.kind != .Operator || name_error != .None || name == 0 {
			return .Invalid, .Invalid_Value
		}
		name_node, name_node_error := syntax.node(input.tree, name)
		after, after_error := syntax.next_sibling(input.tree, name)
		if name_node_error != .None || name_node.kind != .Name || after_error != .None ||
		   name_node.span.end < name_node.span.start || name_node.span.end > u64(len(view.text)) {
			return .Invalid, .Invalid_Value
		}
		uncovered := input
		uncovered.node = tag
		if after != 0 || policy != .Tagged {return .Invalid, retained_uncovered_node(uncovered, report)}
		spelling := view.text[int(name_node.span.start):int(name_node.span.end)]
		switch spelling {
		case "no_nil": policy = .No_Nil
		case "shared_nil": policy = .Shared_Nil
		case: return .Invalid, retained_uncovered_node(uncovered, report)
		}
		tag, error = syntax.next_sibling(input.tree, tag)
		if error != .None {return .Invalid, .Invalid_Value}
	}
	return policy, .None
}
