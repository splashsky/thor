package semantic

import "../diagnostic"
import "../literal"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(private="package")
retained_struct_arity_test_number :: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (literal.Number, bool, Error) {
	if token.span.start >= 5 {return {}, false, .Invalid_Value}
	return retained_conditional_test_number(user_data, token, output)
}

// Reference: body_composite_arity.
@(test)
retained_struct_composite_reports_first_excess :: proc(t: ^testing.T) {
	for example in ([?]struct {default, nonliteral: bool}{
		{},
		{default = true},
		{nonliteral = true},
	}) {
		spelling := "{1,2,3,4}"
		if example.nonliteral {spelling = "{x,2,3,4}"}
		snapshot, snapshot_error := source.create_snapshot(1, "input", spelling, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [10]syntax.Token{
			{kind = .Open_Brace, span = {1, 0, 1}},
			{kind = .Integer, span = {1, 1, 2}, origin = 1},
			{kind = .Comma, span = {1, 2, 3}, origin = 2},
			{kind = .Integer, span = {1, 3, 4}, origin = 3},
			{kind = .Comma, span = {1, 4, 5}, origin = 4},
			{kind = .Integer, span = {1, 5, 6}, origin = 5},
			{kind = .Comma, span = {1, 6, 7}, origin = 6},
			{kind = .Integer, span = {1, 7, 8}, origin = 7},
			{kind = .Close_Brace, span = {1, 8, 9}, origin = 8},
			{kind = .EOF, span = {1, 9, 9}, origin = 9},
		}
		nodes := [7]syntax.Node{
			{kind = .File, span = {1, 0, 9}, tokens = {0, 10}},
			{kind = .Composite_Expression, parent = 1, span = {1, 0, 9}, tokens = {0, 9}},
			{kind = .Element_List, parent = 2, span = {1, 0, 9}, tokens = {0, 9}},
			{kind = .Literal_Expression, parent = 3, span = {1, 1, 2}, tokens = {1, 2}},
			{kind = .Literal_Expression, parent = 3, span = {1, 3, 4}, tokens = {3, 4}},
			{kind = .Literal_Expression, parent = 3, span = {1, 5, 6}, tokens = {5, 6}},
			{kind = .Literal_Expression, parent = 3, span = {1, 7, 8}, tokens = {7, 8}},
		}
		if example.nonliteral {
			tokens[1].kind = .Identifier
			nodes[3].kind = .Identifier_Expression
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
		universe, _ := artifact_scope(artifact, 0, .Universe)
		scope, _ := artifact_scope(artifact, universe, .Package)
		members, _ := artifact_scope(artifact, scope, .Block)
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		integer, _ := retained_typed_basic(artifact, .Int)
		first, first_error := artifact_symbol(artifact, "x", members, .Variable, integer, false, {})
		_, second_error := artifact_symbol(artifact, "y", members, .Variable, integer, false, {})
		if !testing.expect_value(t, first_error, Error.None) || !testing.expect_value(t, second_error, Error.None) {return}
		if example.default {
			if !testing.expect_value(t, artifact_param_default(artifact, first, 0, ""), Error.None) {return}
		}
		record, record_error := retained_struct_type(artifact, members)
		if !testing.expect_value(t, record_error, Error.None) {return}
		messages: [1]diagnostic.Message
		text: [128]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator, expected_type = record,
			diagnostics = &sink, number_reader = {user_data = &spelling, decode = retained_struct_arity_test_number},
		}
		report: Uncovered_Report
		result, error := check_retained_expression(input, &report)
		if example.default || example.nonliteral {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			testing.expect_value(t, sink.message_count, 0)
			continue
		}
		if !testing.expect_value(t, error, Error.None) {return}
		testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, "Too many values in structure literal, expected 2, got 3")
			testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
			testing.expect_value(t, messages[0].primary, source.Span{1, 5, 6})
		}
		input.diagnostics = nil
		_, error = check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.Uncovered_Construct)
	}
}
