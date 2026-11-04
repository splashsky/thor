package semantic

import "../source"
import "../syntax"
import "core:testing"

@(private="package")
Retained_Flow_Test_Node :: struct {
	kind: syntax.Kind,
	parent: syntax.Node_ID,
}

@(test)
retained_when_termination_uses_checked_selection :: proc(t: ^testing.T) {
	spec := [?]Retained_Flow_Test_Node{
		{.File, 0}, {.Block_Statement, 1}, {.When_Statement, 2},
		{.Operator, 3}, {.Condition, 3}, {.Identifier_Expression, 5},
		{.Block_Statement, 3}, {.Return_Statement, 7}, {.Operator, 8},
		{.Operator, 3}, {.Block_Statement, 3}, {.Assignment_Statement, 11}, {.Operator, 12},
	}
	snapshot, tree, valid := retained_flow_test_tree(spec[:])
	if !testing.expect(t, valid) {return}
	defer source.destroy_snapshot(&snapshot)
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	scope, _ := artifact_scope(artifact, 0, .Procedure)
	flow := Retained_Control_Flow_Data{}
	flow.selections = make([dynamic]Retained_Control_Flow_Selection, 0, 0, context.allocator)
	defer delete(flow.selections)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 3, snapshot = snapshot,
		scratch = context.allocator, control_flow = Retained_Control_Flow(&flow),
	}
	report: Uncovered_Report
	terminates, error := retained_statement_terminates(input, &report)
	testing.expect(t, !terminates)
	testing.expect_value(t, error, Error.Invalid_Value)
	flow.complete = true
	terminates, error = retained_statement_terminates(input, &report)
	testing.expect(t, !terminates)
	testing.expect_value(t, error, Error.Uncovered_Construct)
	append(&flow.selections, Retained_Control_Flow_Selection{3, 7})
	terminates, error = retained_statement_terminates(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, terminates)
	flow.selections[0].selected = 11
	terminates, error = retained_statement_terminates(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, !terminates)
	flow.selections[0].selected = 0
	terminates, error = retained_statement_terminates(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, !terminates)
}

// Reference: m3expr_exhaustive_enum_return_error.
@(test)
retained_switch_without_default_does_not_terminate :: proc(t: ^testing.T) {
	spec := [?]Retained_Flow_Test_Node{
		{.File, 0}, {.Block_Statement, 1}, {.Switch_Statement, 2}, {.Operator, 3},
		{.Switch_Body, 3}, {.Case_Clause, 5}, {.Operator, 6}, {.Expression_List, 6},
		{.Identifier_Expression, 8}, {.Operator, 6}, {.Case_Body, 6},
		{.Return_Statement, 11}, {.Operator, 12},
	}
	snapshot, tree, valid := retained_flow_test_tree(spec[:])
	if !testing.expect(t, valid) {return}
	defer source.destroy_snapshot(&snapshot)
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	scope, _ := artifact_scope(artifact, 0, .Procedure)
	flow := Retained_Control_Flow_Data{complete = true}
	input := Retained_Check_Input{checker = checker, tree = tree, scope = scope, node = 3,
	                              snapshot = snapshot, scratch = context.allocator,
	                              control_flow = Retained_Control_Flow(&flow)}
	report: Uncovered_Report
	terminates, error := retained_statement_terminates(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, !terminates)
}

@(private="package", require_results)
retained_flow_test_tree :: proc(spec: []Retained_Flow_Test_Node) -> (source.Snapshot, syntax.Tree, bool) {
	nodes: [32]syntax.Node
	tokens: [33]syntax.Token
	text: [32]u8
	if len(spec) < 2 || len(spec) > len(nodes) {return nil, nil, false}
	count := 0
	for item, index in spec {
		nodes[index].kind, nodes[index].parent = item.kind, item.parent
		if index == 0 {continue}
		has_child := index + 1 < len(spec) && spec[index + 1].parent == syntax.Node_ID(index + 1)
		if has_child {continue}
		text[count] = 'x'
		tokens[count] = {kind = .Identifier, span = {1, u64(count), u64(count + 1)}}
		if item.kind == .Operator && item.parent != 0 && spec[int(item.parent) - 1].kind == .Do_Body {
			tokens[count].kind = .Kw_Do
		}
		nodes[index].tokens = {syntax.Token_Index(count), syntax.Token_Index(count + 1)}
		count += 1
	}
	tokens[count] = {kind = .EOF, span = {1, u64(count), u64(count)}}
	for index := len(spec) - 1; index > 0; index -= 1 {
		if nodes[index].tokens.end == 0 {
			first, last := -1, -1
			for child in index + 1..<len(spec) {
				if nodes[child].parent != syntax.Node_ID(index + 1) {continue}
				if first < 0 {first = child}
				last = child
			}
			if first < 0 {return nil, nil, false}
			nodes[index].tokens = {nodes[first].tokens.start, nodes[last].tokens.end}
		}
		nodes[index].span = {1, u64(nodes[index].tokens.start), u64(nodes[index].tokens.end)}
	}
	nodes[0].span, nodes[0].tokens = {1, 0, u64(count)}, {0, syntax.Token_Index(count + 1)}
	snapshot, snapshot_error := source.create_snapshot(1, "input", string(text[:count]), context.allocator)
	if snapshot_error != .None {return nil, nil, false}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:count + 1], nodes[:len(spec)], context.allocator)
	if tree_error != .None {source.destroy_snapshot(&snapshot); return nil, nil, false}
	return snapshot, tree, true
}

@(test)
retained_unroll_branch_boundaries :: proc(t: ^testing.T) {
	direct := [?]Retained_Flow_Test_Node{
		{.File, 0}, {.Procedure_Expression, 1}, {.For_Statement, 2}, {.Block_Statement, 3},
		{.Unroll_For_Statement, 4}, {.Block_Statement, 5}, {.Branch_Statement, 6},
	}
	inner := [?]Retained_Flow_Test_Node{
		{.File, 0}, {.Procedure_Expression, 1}, {.For_Statement, 2}, {.Block_Statement, 3},
		{.Unroll_For_Statement, 4}, {.Block_Statement, 5}, {.For_Statement, 6},
		{.Block_Statement, 7}, {.Branch_Statement, 8},
	}
	header := [?]Retained_Flow_Test_Node{
		{.File, 0}, {.Procedure_Expression, 1}, {.For_Statement, 2}, {.Block_Statement, 3},
		{.Unroll_For_Statement, 4}, {.Range_Expression, 5}, {.Branch_Statement, 6},
	}
	inner_switch := [?]Retained_Flow_Test_Node{
		{.File, 0}, {.Procedure_Expression, 1}, {.For_Statement, 2}, {.Block_Statement, 3},
		{.Unroll_For_Statement, 4}, {.Block_Statement, 5}, {.Switch_Statement, 6},
		{.Switch_Body, 7}, {.Case_Clause, 8}, {.Case_Body, 9}, {.Branch_Statement, 10},
	}
	for example in ([?]struct {spec: []Retained_Flow_Test_Node, target, continuation_target: syntax.Node_ID}{
		{direct[:], 0, 0}, {inner[:], 7, 7}, {header[:], 3, 3}, {inner_switch[:], 7, 0},
	}) {
		snapshot, tree, valid := retained_flow_test_tree(example.spec)
		if !testing.expect(t, valid) {return}
		defer source.destroy_snapshot(&snapshot)
		defer syntax.destroy_tree(&tree)
		input := Retained_Check_Input{tree = tree, node = syntax.Node_ID(len(example.spec))}
		for continuation in ([?]bool{false, true}) {
			resolution, error := retained_resolve_branch_target(input, true, continuation, true)
			testing.expect_value(t, error, Error.None)
			testing.expect(t, resolution.procedure_found && !resolution.uncovered_context)
			expected := example.continuation_target if continuation else example.target
			testing.expect_value(t, resolution.target, expected)
			testing.expect_value(t, resolution.termination_target, expected)
		}
	}
}

@(test)
retained_termination_checks_branches_and_loops :: proc(t: ^testing.T) {
	if_statement := [?]Retained_Flow_Test_Node{
		{.File, 0}, {.Block_Statement, 1}, {.If_Statement, 2},
		{.Operator, 3}, {.Condition, 3}, {.Identifier_Expression, 5},
		{.Block_Statement, 3}, {.Return_Statement, 7}, {.Operator, 8},
		{.Operator, 3}, {.Block_Statement, 3}, {.Return_Statement, 11}, {.Operator, 12},
	}
	if_do := [?]Retained_Flow_Test_Node{
		{.File, 0}, {.Block_Statement, 1}, {.If_Statement, 2},
		{.Operator, 3}, {.Condition, 3}, {.Identifier_Expression, 5},
		{.Do_Body, 3}, {.Operator, 7}, {.Return_Statement, 7}, {.Operator, 9},
		{.Operator, 3}, {.Do_Body, 3}, {.Operator, 12}, {.Return_Statement, 12}, {.Operator, 14},
	}

	@(test)
	retained_switch_termination_requires_complete_flow :: proc(t: ^testing.T) {
		spec := [?]Retained_Flow_Test_Node{
			{.File, 0}, {.Block_Statement, 1}, {.Switch_Statement, 2}, {.Operator, 3},
			{.Switch_Body, 3}, {.Case_Clause, 5}, {.Operator, 6}, {.Operator, 6},
			{.Case_Body, 6}, {.Return_Statement, 9}, {.Operator, 10},
		}
		snapshot, tree, valid := retained_flow_test_tree(spec[:])
		if !testing.expect(t, valid) {return}
		defer source.destroy_snapshot(&snapshot)
		defer syntax.destroy_tree(&tree)
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		scope, _ := artifact_scope(artifact, 0, .Procedure)
		input := Retained_Check_Input{checker = checker, tree = tree, scope = scope, node = 3,
		                              snapshot = snapshot, scratch = context.allocator}
		report: Uncovered_Report
		terminates, error := retained_statement_terminates(input, &report)
		testing.expect(t, !terminates)
		testing.expect_value(t, error, Error.Uncovered_Construct)
		flow := Retained_Control_Flow_Data{}
		input.control_flow = Retained_Control_Flow(&flow)
		terminates, error = retained_statement_terminates(input, &report)
		testing.expect(t, !terminates)
		testing.expect_value(t, error, Error.Invalid_Value)
	}

	@(test)
	retained_branch_resolution_preserves_inner_loop_target :: proc(t: ^testing.T) {
		spec := [?]Retained_Flow_Test_Node{
			{.File, 0}, {.Procedure_Expression, 1}, {.Type_Switch_Statement, 2},
			{.Switch_Body, 3}, {.Case_Clause, 4}, {.Case_Body, 5},
			{.For_Statement, 6}, {.Block_Statement, 7}, {.Branch_Statement, 8},
		}
		snapshot, tree, valid := retained_flow_test_tree(spec[:])
		if !testing.expect(t, valid) {return}
		defer source.destroy_snapshot(&snapshot)
		defer syntax.destroy_tree(&tree)
		input := Retained_Check_Input{tree = tree, node = 9}
		resolution, error := retained_resolve_branch_target(input, true, false, true)
		testing.expect_value(t, error, Error.None)
		testing.expect(t, resolution.procedure_found)
		testing.expect(t, !resolution.uncovered_context)
		testing.expect_value(t, resolution.target, syntax.Node_ID(7))
	}
	loop := [?]Retained_Flow_Test_Node{
		{.File, 0}, {.Block_Statement, 1}, {.For_Statement, 2},
		{.Operator, 3}, {.Block_Statement, 3},
	}
	do_loop := [?]Retained_Flow_Test_Node{
		{.File, 0}, {.Block_Statement, 1}, {.For_Statement, 2},
		{.Operator, 3}, {.Do_Body, 3}, {.Operator, 5}, {.Branch_Statement, 5},
	}
	conditional_loop := [?]Retained_Flow_Test_Node{
		{.File, 0}, {.Block_Statement, 1}, {.For_Statement, 2},
		{.Operator, 3}, {.Condition, 3}, {.Identifier_Expression, 5}, {.Block_Statement, 3},
	}
	header_loop := [?]Retained_Flow_Test_Node{
		{.File, 0}, {.Block_Statement, 1}, {.For_Statement, 2}, {.Operator, 3},
		{.Assignment_Statement, 3}, {.Operator, 3}, {.Operator, 3},
		{.Assignment_Statement, 3}, {.Block_Statement, 3},
	}
	conditional_header_loop := [?]Retained_Flow_Test_Node{
		{.File, 0}, {.Block_Statement, 1}, {.For_Statement, 2}, {.Operator, 3},
		{.Assignment_Statement, 3}, {.Operator, 3}, {.Condition, 3}, {.Identifier_Expression, 7},
		{.Operator, 3}, {.Assignment_Statement, 3}, {.Block_Statement, 3},
	}
	loop_with_break := [?]Retained_Flow_Test_Node{
		{.File, 0}, {.Block_Statement, 1}, {.For_Statement, 2},
		{.Operator, 3}, {.Block_Statement, 3}, {.Branch_Statement, 5},
	}
	nested_loop_with_break := [?]Retained_Flow_Test_Node{
		{.File, 0}, {.Block_Statement, 1}, {.For_Statement, 2},
		{.Operator, 3}, {.Block_Statement, 3}, {.For_Statement, 5},
		{.Operator, 6}, {.Block_Statement, 6}, {.Branch_Statement, 8},
	}
	switch_default := [?]Retained_Flow_Test_Node{
		{.File, 0}, {.Block_Statement, 1}, {.Switch_Statement, 2}, {.Operator, 3},
		{.Switch_Body, 3}, {.Case_Clause, 5}, {.Operator, 6}, {.Expression_List, 6},
		{.Identifier_Expression, 8}, {.Operator, 6}, {.Case_Body, 6},
		{.Return_Statement, 11}, {.Operator, 12}, {.Case_Clause, 5},
		{.Operator, 14}, {.Operator, 14}, {.Case_Body, 14}, {.Return_Statement, 17}, {.Operator, 18},
	}
	switch_with_break := [?]Retained_Flow_Test_Node{
		{.File, 0}, {.Block_Statement, 1}, {.Switch_Statement, 2}, {.Operator, 3},
		{.Switch_Body, 3}, {.Case_Clause, 5}, {.Operator, 6}, {.Operator, 6}, {.Case_Body, 6},
		{.If_Statement, 9}, {.Operator, 10}, {.Condition, 10}, {.Identifier_Expression, 12},
		{.Block_Statement, 10}, {.Branch_Statement, 14}, {.Return_Statement, 9}, {.Operator, 16},
	}
	switch_with_nested_break := [?]Retained_Flow_Test_Node{
		{.File, 0}, {.Block_Statement, 1}, {.Switch_Statement, 2}, {.Operator, 3},
		{.Switch_Body, 3}, {.Case_Clause, 5}, {.Operator, 6}, {.Operator, 6}, {.Case_Body, 6},
		{.Switch_Statement, 9}, {.Operator, 10}, {.Switch_Body, 10}, {.Case_Clause, 12},
		{.Operator, 13}, {.Operator, 13}, {.Case_Body, 13}, {.Branch_Statement, 16},
		{.Return_Statement, 9}, {.Operator, 18},
	}
	switch_no_default := [?]Retained_Flow_Test_Node{
		{.File, 0}, {.Block_Statement, 1}, {.Switch_Statement, 2}, {.Operator, 3},
		{.Switch_Body, 3}, {.Case_Clause, 5}, {.Operator, 6}, {.Expression_List, 6},
		{.Identifier_Expression, 8}, {.Operator, 6}, {.Case_Body, 6},
		{.Return_Statement, 11}, {.Operator, 12}, {.Case_Clause, 5}, {.Operator, 14},
		{.Expression_List, 14}, {.Identifier_Expression, 16}, {.Operator, 14}, {.Case_Body, 14},
		{.Return_Statement, 19}, {.Operator, 20},
	}
	for example in ([?]struct {spec: []Retained_Flow_Test_Node, terminates: bool, break_target: syntax.Node_ID, error: Error}{
		{if_statement[:], true, 0, .None},
		{if_statement[:9], false, 0, .None},
		{if_do[:], true, 0, .None},
		{loop[:], true, 0, .None},
		{do_loop[:], true, 0, .None},
		{do_loop[:], false, 3, .None},
		{conditional_loop[:], false, 0, .None},
		{header_loop[:], true, 0, .None},
		{header_loop[:], false, 3, .None},
		{conditional_header_loop[:], false, 0, .None},
		{loop_with_break[:], false, 3, .None},
		{nested_loop_with_break[:], true, 6, .None},
		{switch_default[:], true, 0, .None},
		{switch_with_break[:], false, 3, .None},
		{switch_with_nested_break[:], true, 10, .None},
		{switch_no_default[:], false, 0, .None},
	}) {
		snapshot, tree, valid := retained_flow_test_tree(example.spec)
		if !testing.expect(t, valid) {return}
		defer source.destroy_snapshot(&snapshot)
		defer syntax.destroy_tree(&tree)
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		scope, _ := artifact_scope(artifact, 0, .Procedure)
		breaks := make([dynamic]syntax.Node_ID, 0, 0, context.allocator)
		defer delete(breaks)
		if example.break_target != 0 {append(&breaks, example.break_target)}
		flow := Retained_Control_Flow_Data{break_targets = breaks, complete = true}
		input := Retained_Check_Input{checker = checker, tree = tree, scope = scope, node = 2,
		                              snapshot = snapshot, scratch = context.allocator,
		                              control_flow = Retained_Control_Flow(&flow)}
		report: Uncovered_Report
		terminates, error := retained_statement_terminates(input, &report)
		testing.expect_value(t, error, example.error)
		testing.expect_value(t, terminates, example.terminates)
	}
}
