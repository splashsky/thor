package semantic

import "../syntax"

@(private="package", require_results)
retained_union_tags :: proc(input: Retained_Check_Input, tags: syntax.Node_ID, report: ^Uncovered_Report) -> (Nil_Policy, Error) {
	tag, error := syntax.first_child(input.tree, tags)
	if error != .None {return .Invalid, .Invalid_Value}
	policy := Nil_Policy.Tagged
	for tag != 0 {
		spelling, has_argument, tag_error := retained_aggregate_tag_name(input, tag)
		if tag_error != .None {return .Invalid, tag_error}
		uncovered := input
		uncovered.node = tag
		if has_argument || policy != .Tagged {return .Invalid, retained_uncovered_node(uncovered, report)}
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
