package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: call_too_many_arguments.
@(test)
retained_call_reports_too_many_literal_arguments :: proc(t: ^testing.T) {
	for has_default in ([?]bool{false, true}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", "add(1,2,3)", context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		tokens := [9]syntax.Token{
			{kind = .Identifier, span = {1, 0, 3}},
			{kind = .Open_Paren, span = {1, 3, 4}, origin = 1},
			{kind = .Integer, span = {1, 4, 5}, origin = 2},
			{kind = .Comma, span = {1, 5, 6}, origin = 3},
			{kind = .Integer, span = {1, 6, 7}, origin = 4},
			{kind = .Comma, span = {1, 7, 8}, origin = 5},
			{kind = .Integer, span = {1, 8, 9}, origin = 6},
			{kind = .Close_Paren, span = {1, 9, 10}, origin = 7},
			{kind = .EOF, span = {1, 10, 10}, origin = 8},
		}
		nodes := [7]syntax.Node{
			{kind = .File, span = {1, 0, 10}, tokens = {0, 9}},
			{kind = .Call_Expression, parent = 1, span = {1, 0, 10}, tokens = {0, 8}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 0, 3}, tokens = {0, 1}},
			{kind = .Argument_List, parent = 2, span = {1, 3, 10}, tokens = {1, 8}},
			{kind = .Literal_Expression, parent = 4, span = {1, 4, 5}, tokens = {2, 3}},
			{kind = .Literal_Expression, parent = 4, span = {1, 6, 7}, tokens = {4, 5}},
			{kind = .Literal_Expression, parent = 4, span = {1, 8, 9}, tokens = {6, 7}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		universe, _ := artifact_scope(artifact, 0, .Universe)
		scope, _ := artifact_scope(artifact, universe, .Package)
		params, _ := artifact_scope(artifact, scope, .Block)
		results, _ := artifact_scope(artifact, scope, .Block)
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		integer, _ := retained_typed_basic(artifact, .Int)
		testing.expect_value(t, retained_proc_add(artifact, params, results, false, "a", integer, {}), Error.None)
		testing.expect_value(t, retained_proc_add(artifact, params, results, false, "b", integer, {}), Error.None)
		if has_default {
			artifact_state := (^Artifact_Data)(artifact)
			testing.expect_value(t, artifact_param_default(artifact, Symbol_ID(len(artifact_state.symbols)), 0, ""), Error.None)
		}
		testing.expect_value(t, retained_proc_add(artifact, params, results, true, "", integer, {}), Error.None)
		procedure, procedure_error := retained_proc_type(artifact, params, results, "contextless")
		if !testing.expect_value(t, procedure_error, Error.None) {return}
		data := (^Retained_Checker_Data)(checker)
		_, add_error := retained_universe_add(data, "add", .Variable, {mode = .Value, type = procedure})
		if !testing.expect_value(t, add_error, Error.None) {return}
		messages: [1]diagnostic.Message
		text: [128]u8
		spelling := "add(1,2,3)"
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator, diagnostics = &sink,
			number_reader = {user_data = &spelling, decode = retained_conditional_test_number},
		}
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		if has_default {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			testing.expect_value(t, sink.message_count, 0)
		} else {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, "Too many arguments for 'add', expected 2 arguments, got 3")
				testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
				testing.expect_value(t, messages[0].primary, source.Span{1, 0, 10})
			}
			input.diagnostics = nil
			_, error = check_retained_expression(input, &report)
			testing.expect_value(t, error, Error.Uncovered_Construct)
		}
		destroy_retained_checker(&checker)
		destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		source.destroy_snapshot(&snapshot)
	}
}
