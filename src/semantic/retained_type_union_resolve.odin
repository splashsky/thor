package semantic

import "../syntax"

@(private="package", require_results)
retained_union_early_no_nil :: proc(input: Retained_Check_Input, tags, variant: syntax.Node_ID) -> (bool, Error) {
	if tags == 0 {return false, .None}
	if variant != 0 {
		next, next_error := syntax.next_sibling(input.tree, variant)
		if next_error != .None {return false, .Invalid_Value}
		if next != 0 {return false, .None}
	}
	tag, error := syntax.first_child(input.tree, tags)
	if error != .None {return false, .Invalid_Value}
	no_nil, aligned := false, false
	for tag != 0 {
		spelling, has_argument, tag_error := retained_aggregate_tag_name(input, tag)
		if tag_error != .None {return false, tag_error}
		switch spelling {
		case "no_nil":
			if no_nil || has_argument {return false, .None}
			no_nil = true
		case "align":
			if aligned || !has_argument {return false, .None}
			aligned = true
		case: return false, .None
		}
		tag, error = syntax.next_sibling(input.tree, tag)
		if error != .None {return false, .Invalid_Value}
	}
	return no_nil, .None
}

@(private="package", require_results)
retained_union_tags :: proc(input: Retained_Check_Input, tags: syntax.Node_ID, report: ^Uncovered_Report) -> (Nil_Policy, u64, syntax.Node_ID, Error) {
	tag, error := syntax.first_child(input.tree, tags)
	if error != .None {return .Invalid, 0, 0, .Invalid_Value}
	policy := Nil_Policy.Tagged
	alignment: u64
	align_argument: syntax.Node_ID
	for tag != 0 {
		spelling, has_argument, tag_error := retained_aggregate_tag_name(input, tag)
		if tag_error != .None {return .Invalid, 0, 0, tag_error}
		uncovered := input
		uncovered.node = tag
		switch spelling {
		case "no_nil", "shared_nil":
			if has_argument || policy != .Tagged {return .Invalid, 0, 0, retained_uncovered_node(uncovered, report)}
			policy = .No_Nil if spelling == "no_nil" else .Shared_Nil
		case "align":
			if align_argument != 0 || !has_argument {return .Invalid, 0, 0, retained_uncovered_node(uncovered, report)}
			hash, hash_error := syntax.first_child(input.tree, tag)
			name, name_error := syntax.next_sibling(input.tree, hash)
			argument, argument_error := syntax.next_sibling(input.tree, name)
			if hash_error != .None || name_error != .None || argument_error != .None || argument == 0 {
				return .Invalid, 0, 0, .Invalid_Value
			}
			align_argument = argument
			value, align_error := retained_aggregate_alignment(input, tag, report)
			if align_error != .None {return .Invalid, 0, 0, align_error}
			alignment = value
		case: return .Invalid, 0, 0, retained_uncovered_node(uncovered, report)
		}
		tag, error = syntax.next_sibling(input.tree, tag)
		if error != .None {return .Invalid, 0, 0, .Invalid_Value}
	}
	return policy, alignment, align_argument, .None
}
