package semantic

import "../syntax"

@(private="package", require_results)
retained_group_common_hints :: proc(input: Retained_Check_Input, group: Symbol_ID, first: syntax.Node_ID) -> ([]Type_ID, bool, Error) {
	count := 0
	unbounded := false
	for argument := first; argument != 0; {
		inner, node, shape_error := retained_builtin_unparen(input.tree, argument)
		if shape_error != .None {return nil, false, shape_error}
		if node.kind == .Named_Argument || node.kind == .Spread_Argument {
			return nil, false, .None
		}
		for node.kind == .Or_Return_Expression || node.kind == .Or_Branch_Expression {
			child, child_error := syntax.first_child(input.tree, inner)
			if child_error != .None || child == 0 {return nil, false, .Invalid_Value}
			inner, node, shape_error = retained_builtin_unparen(input.tree, child)
			if shape_error != .None {return nil, false, shape_error}
		}
		if node.kind == .Call_Expression {unbounded = true}
		count += 1
		next, next_error := syntax.next_sibling(input.tree, argument)
		if next_error != .None {return nil, false, .Invalid_Value}
		argument = next
	}
	if count == 0 {return nil, false, .None}
	original := (^Retained_Checker_Data)(input.checker)
	original_data, original_error := artifact_data(original.artifact)
	if original_error != .None {return nil, false, original_error}
	type_count := len(original_data.types)
	members := make([dynamic]Symbol_ID, 0, 0, input.scratch)
	defer delete(members)
	for entry in original_data.group_members {
		if entry.group == group && append(&members, entry.member) != 1 {return nil, false, .Allocation_Failed}
	}
	if len(members) == 0 {return nil, false, .None}
	fork, fork_error := fork_artifact(original.artifact, input.scratch)
	if fork_error != .None {return nil, false, fork_error}
	defer destroy_artifact(&fork)
	checker, checker_error := retained_generic_trial_checker(input.checker, fork, input.scratch)
	if checker_error != .None {return nil, false, checker_error}
	defer destroy_retained_checker(&checker)
	trial := input
	trial.checker, trial.diagnostics, trial.file_reader, trial.retention_owner = checker, nil, {}, 0
	trial.lexical_body, trial.control_flow = nil, nil
	patterns := make([dynamic]Retained_Group_Pattern, 0, 0, input.scratch)
	defer {
		for pattern in patterns {delete(pattern.nodes); delete(pattern.bindings); delete(pattern.parameters)}
		delete(patterns)
	}
	for member in members {
		pattern := Retained_Group_Pattern{
			nodes = make([dynamic]Retained_Group_Pattern_Node, 0, 0, input.scratch),
			bindings = make([dynamic]Retained_Group_Pattern_Binding, 0, 0, input.scratch),
			parameters = make([dynamic]int, 0, 0, input.scratch),
		}
		keep := false
		defer if !keep {delete(pattern.nodes); delete(pattern.bindings); delete(pattern.parameters)}
		value, member_error := retained_generic_group_resolved_member(checker, member)
		if member_error == .Unresolved {
			adjustment: i64
			default_free: bool
			arity, bounded, arity_error := retained_generic_group_max_arity(trial, member, &adjustment, &default_free)
			if arity_error == .Uncovered_Construct {return nil, false, .None}
			if arity_error != .None {return nil, false, arity_error}
			if !bounded || !default_free {return nil, false, .None}
			if !unbounded && len(members) > 1 && arity != count {continue}
			pattern_error := retained_group_pattern_build(trial, member, &pattern)
			if pattern_error == .Uncovered_Construct {return nil, false, .None}
			if pattern_error != .None {return nil, false, pattern_error}
		} else {
			if member_error != .None {return nil, false, member_error}
			base, base_error := type_identity(fork, value.type)
			if base_error != .None {return nil, false, base_error}
			info, info_error := type_info(fork, base)
			if info_error != .None {return nil, false, info_error}
			if info.kind != .Proc || !info.retained_proc || info.retained_proc_variadic {return nil, false, .None}
			supported, signature_error := retained_call_signature_supported(trial, info.params, info.results, true)
			if signature_error != .None {return nil, false, signature_error}
			if !supported {return nil, false, .None}
			data, data_error := artifact_data(fork)
			if data_error != .None {return nil, false, data_error}
			for parameter in data.symbols {
				if parameter.scope != info.params {continue}
				index, append_error := retained_group_pattern_append(&pattern, {.Concrete, 0, parameter.type, 0, 0})
				if append_error != .None {return nil, false, append_error}
				if append(&pattern.parameters, index) != 1 {return nil, false, .Allocation_Failed}
			}
			if !unbounded && len(members) > 1 && len(pattern.parameters) != count {continue}
		}
		if append(&patterns, pattern) != 1 {return nil, false, .Allocation_Failed}
		keep = true
	}
	if len(patterns) == 0 {return nil, false, .None}
	hints := make([]Type_ID, count, input.scratch)
	if hints == nil {return nil, false, .Allocation_Failed}
	keep := false
	defer if !keep {delete(hints, input.scratch)}
	for index in 0..<count {
		first_pattern := &patterns[0]
		if index >= len(first_pattern.parameters) {continue}
		common := true
		for other_index in 1..<len(patterns) {
			if index >= len(patterns[other_index].parameters) {common = false; break}
			equal, known, equal_error := retained_group_pattern_equal(fork, first_pattern, first_pattern.parameters[index], &patterns[other_index], patterns[other_index].parameters[index], 0)
			if equal_error == .Uncovered_Construct {return nil, false, .None}
			if equal_error != .None {return nil, false, equal_error}
			if !known {return nil, false, .None}
			if !equal {common = false; break}
		}
		if !common {continue}
		entry := first_pattern.nodes[first_pattern.parameters[index] - 1]
		if entry.kind != .Concrete || entry.type == 0 || u64(entry.type) > u64(type_count) {
			return nil, false, .None
		}
		hints[index] = entry.type
	}
	keep = true
	return hints, true, .None
}
