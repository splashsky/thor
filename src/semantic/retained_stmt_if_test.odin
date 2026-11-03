package semantic

import "../diagnostic"
import "../literal"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_if_checks_both_branches :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "if 1==1 {} else {1}", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [11]syntax.Token{
		{kind = .Kw_If, span = {1, 0, 2}},
		{kind = .Integer, span = {1, 3, 4}, origin = 1},
		{kind = .Equal, span = {1, 4, 6}, origin = 2},
		{kind = .Integer, span = {1, 6, 7}, origin = 3},
		{kind = .Open_Brace, span = {1, 8, 9}, origin = 4},
		{kind = .Close_Brace, span = {1, 9, 10}, origin = 5},
		{kind = .Kw_Else, span = {1, 11, 15}, origin = 6},
		{kind = .Open_Brace, span = {1, 16, 17}, origin = 7},
		{kind = .Integer, span = {1, 17, 18}, origin = 8},
		{kind = .Close_Brace, span = {1, 18, 19}, origin = 9},
		{kind = .EOF, span = {1, 19, 19}, origin = 10},
	}
	nodes := [14]syntax.Node{
		{kind = .File, span = {1, 0, 19}, tokens = {0, 11}},
		{kind = .If_Statement, parent = 1, span = {1, 0, 19}, tokens = {0, 10}},
		{kind = .Operator, parent = 2, span = {1, 0, 2}, tokens = {0, 1}},
		{kind = .Condition, parent = 2, span = {1, 3, 7}, tokens = {1, 4}},
		{kind = .Binary_Expression, parent = 4, span = {1, 3, 7}, tokens = {1, 4}},
		{kind = .Literal_Expression, parent = 5, span = {1, 3, 4}, tokens = {1, 2}},
		{kind = .Operator, parent = 5, span = {1, 4, 6}, tokens = {2, 3}},
		{kind = .Literal_Expression, parent = 5, span = {1, 6, 7}, tokens = {3, 4}},
		{kind = .Block_Statement, parent = 2, span = {1, 8, 10}, tokens = {4, 6}},
		{kind = .Operator, parent = 2, span = {1, 11, 15}, tokens = {6, 7}},
		{kind = .Block_Statement, parent = 2, span = {1, 16, 19}, tokens = {7, 10}},
		{kind = .Expression_Statement, parent = 11, span = {1, 17, 18}, tokens = {8, 9}},
		{kind = .Expression_List, parent = 12, span = {1, 17, 18}, tokens = {8, 9}},
		{kind = .Literal_Expression, parent = 13, span = {1, 17, 18}, tokens = {8, 9}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .Procedure)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	messages: [2]diagnostic.Message
	text: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	digits := [1]u8{1}
	number := literal.Number{kind = .Integer, base = 10, digits = digits[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), diagnostics = &sink,
		number_reader = {user_data = &number, decode = retained_literal_test_operand_number}, scratch = context.allocator,
	}
	report: Uncovered_Report
	testing.expect_value(t, check_retained_statement(input, &report), Error.None)
	testing.expect_value(t, report.node_total, u64(0))
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, nodes[11].span)
		testing.expect_value(t, messages[0].message, "Expression is not used: '1'")
	}
	data := (^Artifact_Data)(artifact)
	if testing.expect_value(t, len(data.scopes), 4) {
		testing.expect_value(t, data.scopes[1].parent, scope)
		testing.expect_value(t, data.scopes[2].parent, Scope_ID(2))
		testing.expect_value(t, data.scopes[3].parent, Scope_ID(2))
	}
}

@(test)
retained_if_reports_nonboolean_condition :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "{if 1 {} else {}}", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [10]syntax.Token{
		{kind = .Open_Brace, span = {1, 0, 1}},
		{kind = .Kw_If, span = {1, 1, 3}, origin = 1},
		{kind = .Integer, span = {1, 4, 5}, origin = 2},
		{kind = .Open_Brace, span = {1, 6, 7}, origin = 3},
		{kind = .Close_Brace, span = {1, 7, 8}, origin = 4},
		{kind = .Kw_Else, span = {1, 9, 13}, origin = 5},
		{kind = .Open_Brace, span = {1, 14, 15}, origin = 6},
		{kind = .Close_Brace, span = {1, 15, 16}, origin = 7},
		{kind = .Close_Brace, span = {1, 16, 17}, origin = 8},
		{kind = .EOF, span = {1, 17, 17}, origin = 9},
	}
	nodes := [9]syntax.Node{
		{kind = .File, span = {1, 0, 17}, tokens = {0, 10}},
		{kind = .Block_Statement, parent = 1, span = {1, 0, 17}, tokens = {0, 9}},
		{kind = .If_Statement, parent = 2, span = {1, 1, 16}, tokens = {1, 8}},
		{kind = .Operator, parent = 3, span = {1, 1, 3}, tokens = {1, 2}},
		{kind = .Condition, parent = 3, span = {1, 4, 5}, tokens = {2, 3}},
		{kind = .Literal_Expression, parent = 5, span = {1, 4, 5}, tokens = {2, 3}},
		{kind = .Block_Statement, parent = 3, span = {1, 6, 8}, tokens = {3, 5}},
		{kind = .Operator, parent = 3, span = {1, 9, 13}, tokens = {5, 6}},
		{kind = .Block_Statement, parent = 3, span = {1, 14, 16}, tokens = {6, 8}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .Procedure)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	messages: [1]diagnostic.Message
	text: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	digits := [1]u8{1}
	number := literal.Number{kind = .Integer, base = 10, digits = digits[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), diagnostics = &sink,
		number_reader = {user_data = &number, decode = retained_literal_test_operand_number}, scratch = context.allocator,
	}
	report: Uncovered_Report
	testing.expect_value(t, check_retained_statement(input, &report), Error.None)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, nodes[5].span)
		testing.expect_value(t, messages[0].message, "Non-boolean condition in 'if' statement")
	}
	input.node, input.diagnostics = 3, nil
	testing.expect_value(t, check_retained_statement(input, &report), Error.Uncovered_Construct)
	testing.expect_value(t, report.node_counts[int(syntax.Kind.If_Statement)], u64(1))
}
