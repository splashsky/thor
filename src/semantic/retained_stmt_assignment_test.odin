package semantic

import "../diagnostic"
import "../literal"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_blank_assignment_checks_value_in_block :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, value: type_of((syntax.Token{}).kind)}{
		{"{_ = 1}", .Integer},
		{"{_ = _}", .Identifier},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", example.text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [6]syntax.Token{
			{kind = .Open_Brace, span = {1, 0, 1}},
			{kind = .Identifier, span = {1, 1, 2}, origin = 1},
			{kind = .Assign, span = {1, 3, 4}, origin = 2},
			{kind = example.value, span = {1, 5, 6}, origin = 3},
			{kind = .Close_Brace, span = {1, 6, 7}, origin = 4},
			{kind = .EOF, span = {1, 7, 7}, origin = 5},
		}
		nodes := [8]syntax.Node{
			{kind = .File, span = {1, 0, 7}, tokens = {0, 6}},
			{kind = .Block_Statement, parent = 1, span = {1, 0, 7}, tokens = {0, 5}},
			{kind = .Assignment_Statement, parent = 2, span = {1, 1, 6}, tokens = {1, 4}},
			{kind = .Expression_List, parent = 3, span = {1, 1, 2}, tokens = {1, 2}},
			{kind = .Identifier_Expression, parent = 4, span = {1, 1, 2}, tokens = {1, 2}},
			{kind = .Operator, parent = 3, span = {1, 3, 4}, tokens = {2, 3}},
			{kind = .Expression_List, parent = 3, span = {1, 5, 6}, tokens = {3, 4}},
			{kind = .Literal_Expression, parent = 7, span = {1, 5, 6}, tokens = {3, 4}},
		}
		if example.value == .Identifier {nodes[7].kind = .Identifier_Expression}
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
		if example.value == .Identifier {
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].primary, nodes[7].span)
				testing.expect_value(t, messages[0].message, "'_' cannot be used as a value")
			}
			input.node, input.diagnostics = 3, nil
			testing.expect_value(t, check_retained_statement(input, &report), Error.Uncovered_Construct)
		} else {
			testing.expect_value(t, sink.message_count, 0)
			testing.expect_value(t, report.node_total, u64(0))
		}
	}
}
