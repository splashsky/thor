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
	ranks, allocation_error := make([dynamic]Retained_Generic_Rank, 0, 0, input.scratch)
	if allocation_error != nil {return {}, .Allocation_Failed}
	defer delete(ranks)
	count := 0
	deferred_failure := false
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
		matched, score, trial_error := retained_generic_group_trial(input, member.type, first, &deferred_failure)
		if trial_error != .None {return {}, trial_error}
		if !matched {continue}
		if len(ranks) == max(int) {return {}, .Too_Large}
		if append(&ranks, {member, score}) != 1 {return {}, .Allocation_Failed}
	}
	if count > 1 && len(ranks) == 0 {
		if deferred_failure {return {}, .Uncovered_Construct}
		return retained_generic_group_no_match(input, callee, callee_id, first, report)
	}
	if len(ranks) == 0 {return {}, .Uncovered_Construct}
	if deferred_failure && first != 0 {
		second, second_error := syntax.next_sibling(input.tree, first)
		if second_error != .None {return {}, .Invalid_Value}
		if second != 0 {return {}, .Uncovered_Construct}
	}
	retained_generic_order(ranks[:])
	tied_count := 1
	for tied_count < len(ranks) && ranks[tied_count].score == ranks[0].score {
		tied_count += 1
	}
	if tied_count > 1 {
		tied_members := make([]Retained_Operand, tied_count, input.scratch)
		if tied_members == nil {return {}, .Allocation_Failed}
		defer delete(tied_members, input.scratch)
		for i in 0..<tied_count {tied_members[i] = ranks[i].member}
		return retained_generic_group_ambiguous(input, tied_members, callee_id, first, report)
	}
	return ranks[0].member, .None
}
