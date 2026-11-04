package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:testing"

@(test)
retained_deferred_break_preserves_termination_evidence :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "break", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [2]syntax.Token{
		{kind = .Kw_Break, span = {1, 0, 5}},
		{kind = .EOF, span = {1, 5, 5}},
	}
	nodes := [8]syntax.Node{
		{kind = .File, span = {1, 0, 5}, tokens = {0, 2}},
		{kind = .Procedure_Expression, parent = 1, span = {1, 0, 5}, tokens = {0, 1}},
		{kind = .For_Statement, parent = 2, span = {1, 0, 5}, tokens = {0, 1}},
		{kind = .Block_Statement, parent = 3, span = {1, 0, 5}, tokens = {0, 1}},
		{kind = .Defer_Statement, parent = 4, span = {1, 0, 5}, tokens = {0, 1}},
		{kind = .Block_Statement, parent = 5, span = {1, 0, 5}, tokens = {0, 1}},
		{kind = .Branch_Statement, parent = 6, span = {1, 0, 5}, tokens = {0, 1}},
		{kind = .Operator, parent = 7, span = {1, 0, 5}, tokens = {0, 1}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	scope, _ := artifact_scope(artifact, 0, .Procedure)
	messages: [1]diagnostic.Message
	text: [96]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	breaks := make([dynamic]syntax.Node_ID, 0, 0, context.allocator)
	flow := Retained_Control_Flow_Data{break_targets = breaks}
	defer delete(flow.break_targets)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 7, snapshot = snapshot,
		diagnostics = &sink, scratch = context.allocator, control_flow = Retained_Control_Flow(&flow),
	}
	report: Uncovered_Report
	testing.expect_value(t, check_retained_statement(input, &report), Error.None)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, "'break' only allowed in non-inline loops or 'switch' statements")
	}
	if testing.expect_value(t, len(flow.break_targets), 1) {
		testing.expect_value(t, flow.break_targets[0], syntax.Node_ID(3))
	}
}
