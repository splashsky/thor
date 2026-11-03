package semantic

import "../syntax"

@(private="package", require_results)
retained_union_tags :: proc(input: Retained_Check_Input, tags: syntax.Node_ID, report: ^Uncovered_Report) -> (Nil_Policy, u64, Error) {
	tag, error := syntax.first_child(input.tree, tags)
	if error != .None {return .Invalid, 0, .Invalid_Value}
	policy := Nil_Policy.Tagged
	alignment: u64
	for tag != 0 {
		spelling, has_argument, tag_error := retained_aggregate_tag_name(input, tag)
		if tag_error != .None {return .Invalid, 0, tag_error}
		uncovered := input
		uncovered.node = tag
		switch spelling {
		case "no_nil", "shared_nil":
			if has_argument || policy != .Tagged {return .Invalid, 0, retained_uncovered_node(uncovered, report)}
			policy = .No_Nil if spelling == "no_nil" else .Shared_Nil
		case "align":
			if alignment != 0 || !has_argument {return .Invalid, 0, retained_uncovered_node(uncovered, report)}
			value, align_error := retained_aggregate_alignment(input, tag, report)
			if align_error != .None {return .Invalid, 0, align_error}
			alignment = value
		case: return .Invalid, 0, retained_uncovered_node(uncovered, report)
		}
		tag, error = syntax.next_sibling(input.tree, tag)
		if error != .None {return .Invalid, 0, .Invalid_Value}
	}
	return policy, alignment, .None
}
