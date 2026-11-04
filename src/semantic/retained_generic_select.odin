package semantic

import "../syntax"

@(private="package", require_results)
retained_generic_group_select :: proc(input: Retained_Check_Input, callee: Retained_Operand, callee_id, args: syntax.Node_ID, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	if callee.mode != .Procedure_Group || callee.symbol == 0 {return {}, .Invalid_Value}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	if u64(callee.symbol) > u64(len(artifact.symbols)) ||
	   artifact.symbols[int(callee.symbol) - 1].kind != .Procedure_Group {return {}, .Invalid_Symbol}
	first, first_error := syntax.first_child(input.tree, args)
	if first_error != .None {return {}, .Invalid_Value}
	best: Retained_Operand
	best_score: i64
	tied_members: [8]Retained_Operand
	tied_count := 0
	matched_count := 0
	count := 0
	for entry, index in artifact.group_members {
		if entry.group != callee.symbol {continue}
		for earlier in artifact.group_members[:index] {
			if earlier.group == entry.group && earlier.member == entry.member {return {}, .Uncovered_Construct}
		}
		count += 1
		member, member_error := retained_resolved_entity(input.checker, entry.member)
		if member_error == .Unresolved {return {}, .Uncovered_Construct}
		if member_error != .None {return {}, member_error}
		if member.mode != .Value || member.type == 0 {return {}, .Uncovered_Construct}
		matched, score, trial_error := retained_generic_group_trial(input, member.type, first)
		if trial_error != .None {return {}, trial_error}
		if !matched {continue}
		matched_count += 1
		if best.symbol == 0 || score > best_score {
			best, best_score = member, score
			tied_members[0], tied_count = member, 1
		} else if score == best_score {
			if tied_count < len(tied_members) {tied_members[tied_count] = member}
			tied_count += 1
		}
	}
	if count > 1 && best.symbol == 0 {
		return retained_generic_group_no_match(input, callee, callee_id, first, report)
	}
	if matched_count <= len(tied_members) && tied_count > 1 {
		return retained_generic_group_ambiguous(input, tied_members[:tied_count], callee_id, first, report)
	}
	if count == 0 || best.symbol == 0 || tied_count != 1 {return {}, .Uncovered_Construct}
	return best, .None
}
