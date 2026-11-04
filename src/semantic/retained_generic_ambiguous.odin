package semantic

import "../diagnostic"
import "../syntax"
import "core:mem"

@(private="package", require_results)
retained_generic_group_ambiguous :: proc(input: Retained_Check_Input, callee: Retained_Operand, callee_id, first: syntax.Node_ID, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return {}, .Uncovered_Construct}
	node, node_error := syntax.node(input.tree, callee_id)
	if node_error != .None || node.span.end < node.span.start ||
	   node.span.end - node.span.start > u64((max(int) - 64) / 3) {return {}, .Invalid_Value}
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	spelling := make([]u8, int(node.span.end - node.span.start) * 3 + 64, scratch)
	if spelling == nil {return {}, .Allocation_Failed}
	length, spelling_error := retained_generic_where_spelling(input, callee_id, spelling)
	if spelling_error != .None {return {}, .Uncovered_Construct}
	checker := (^Retained_Checker_Data)(input.checker)
	data, data_error := artifact_data(checker.artifact)
	if data_error != .None {return {}, data_error}
	members: [2]Call_Group_Member
	count := 0
	for entry in data.group_members {
		if entry.group != callee.symbol {continue}
		if count == len(members) {return {}, .Uncovered_Construct}
		member, member_error := retained_resolved_entity(input.checker, entry.member)
		if member_error != .None {return {}, member_error}
		candidate, candidate_error := retained_generic_candidate(input, member, scratch, report)
		if candidate_error != .None {return {}, candidate_error}
		members[count] = candidate
		count += 1
	}
	if count != len(members) {return {}, .Uncovered_Construct}
	fork, fork_error := fork_artifact(checker.artifact, scratch)
	if fork_error != .None {return {}, fork_error}
	defer destroy_artifact(&fork)
	trial_checker, checker_error := retained_generic_trial_checker(input.checker, fork, scratch)
	if checker_error != .None {return {}, checker_error}
	defer destroy_retained_checker(&trial_checker)
	trial := input
	trial.checker, trial.diagnostics, trial.expected_type = trial_checker, nil, 0
	trial_report: Uncovered_Report
	types := make([dynamic]string, 0, 0, scratch)
	need := length + 256
	for argument := first; argument != 0; {
		value, value_error := retained_generic_trial_operand(trial, argument, &trial_report)
		if value_error != .None {return {}, value_error}
		basic, basic_error := retained_basic_info(fork, value.type)
		if basic_error != .None {return {}, .Uncovered_Construct}
		type_text := retained_basic_spelling(basic)
		if type_text == "" {return {}, .Uncovered_Construct}
		if len(type_text) > max(int) - need - 16 {return {}, .Too_Large}
		need += len(type_text) + 16
		if append(&types, type_text) != 1 {return {}, .Allocation_Failed}
		next, next_error := syntax.next_sibling(input.tree, argument)
		if next_error != .None {return {}, .Invalid_Value}
		argument = next
	}
	if len(types) == 0 {return {}, .Uncovered_Construct}
	for member in members {
		if len(member.name) > max(int) - need - 16 {return {}, .Too_Large}
		need += len(member.name) + 16
		if len(member.signature) > max(int) - need {return {}, .Too_Large}
		need += len(member.signature)
		if len(member.location) > max(int) - need {return {}, .Too_Large}
		need += len(member.location)
	}
	if len(types) > max(int) - len(members) - 1 {return {}, .Too_Large}
	text := make([]u8, need, scratch)
	notes := make([]string, len(types) + len(members) + 1, scratch)
	if text == nil || notes == nil {return {}, .Allocation_Failed}
	messages: [1]diagnostic.Message
	state := name_check_state{messages = messages[:], text = text}
	message, message_ok := compose_message(&state, "Ambiguous procedure group call '", string(spelling[:length]), "' that match with the given arguments")
	if !message_ok {return {}, .Uncovered_Construct}
	notes[0] = "\tGiven argument types:"
	at := 1
	for type_text in types {
		bullet, bullet_ok := compose_message(&state, "\t • ", type_text, "")
		if !bullet_ok {return {}, .Uncovered_Construct}
		notes[at], at = bullet, at + 1
	}
	for member in members {
		line, line_ok := compose_candidate_line(&state, member.name, member.signature, member.location, 0, 0)
		if !line_ok {return {}, .Uncovered_Construct}
		notes[at], at = line, at + 1
	}
	recheck := input
	recheck.diagnostics, recheck.expected_type = nil, 0
	for argument := first; argument != 0; {
		_, argument_error := retained_generic_trial_operand(recheck, argument, report)
		if argument_error != .None {return {}, argument_error}
		next, next_error := syntax.next_sibling(input.tree, argument)
		if next_error != .None {return {}, .Invalid_Value}
		argument = next
	}
	if error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM015", severity = .Error, primary = node.span, message = message, notes = notes,
	}); error != .None {return {}, error}
	return {mode = .Invalid, provenance = {input.node, node.span}}, .None
}
