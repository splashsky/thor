package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3generics_group_bool_rank_conversion and m3generics_group_bool_rank_valid.
@(test)
retained_generic_group_scores_untyped_boolean_before_conversion :: proc(t: ^testing.T) {
	text := "g(true,1)"
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
		{kind = .Identifier, span = {1, 2, 6}}, {kind = .Comma, span = {1, 6, 7}},
		{kind = .Integer, span = {1, 7, 8}}, {kind = .Close_Paren, span = {1, 8, 9}},
		{kind = .EOF, span = {1, 9, 9}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 9}, {0, 7}},
		{.Call_Expression, 1, {1, 0, 9}, {0, 6}},
		{.Identifier_Expression, 2, {1, 0, 1}, {0, 1}},
		{.Argument_List, 2, {1, 1, 9}, {1, 6}},
		{.Identifier_Expression, 4, {1, 2, 6}, {2, 3}},
		{.Literal_Expression, 4, {1, 7, 8}, {4, 5}},
	}
	for invalid in ([?]bool{false, true}) {
		fixture, ok := retained_generic_syntax_test_open(t, text, tokens[:], nodes[:])
		if !ok {return}
		defer retained_generic_syntax_test_close(&fixture)
		file, _ := artifact_scope(fixture.artifact, fixture.scope, .File)
		data := (^Retained_Checker_Data)(fixture.checker)
		group, group_error := retained_universe_add(data, "g", .Procedure_Group, {mode = .Procedure_Group})
		if !testing.expect_value(t, group_error, Error.None) {return}
		i32_type, _ := retained_typed_basic(fixture.artifact, .I32)
		int_type, _ := retained_typed_basic(fixture.artifact, .Int)
		bool_type, _ := retained_typed_basic(fixture.artifact, .Bool)
		b32_type, _ := retained_typed_basic(fixture.artifact, .B32)
		f32_type, _ := retained_typed_basic(fixture.artifact, .F32)
		second_bool, second_number := bool_type, int_type
		if invalid {second_bool, second_number = b32_type, f32_type}
		for candidate in ([?]struct {name: string, first, second, result: Type_ID}{
			{"a", i32_type, int_type, int_type},
			{"b", second_bool, second_number, bool_type},
		}) {
			params, _ := artifact_scope(fixture.artifact, file, .Block)
			results, _ := artifact_scope(fixture.artifact, file, .Block)
			testing.expect_value(t, retained_proc_add(fixture.artifact, params, results, false, "x", candidate.first, {}), Error.None)
			testing.expect_value(t, retained_proc_add(fixture.artifact, params, results, false, "y", candidate.second, {}), Error.None)
			testing.expect_value(t, retained_proc_add(fixture.artifact, params, results, true, "", candidate.result, {}), Error.None)
			procedure, _ := retained_proc_type(fixture.artifact, params, results, "contextless")
			symbol, _ := artifact_symbol(fixture.artifact, candidate.name, file, .Procedure, procedure, false, {})
			testing.expect_value(t, retained_register_resolved_entity(fixture.checker, symbol, .Value), Error.None)
			testing.expect_value(t, artifact_proc_group_member(fixture.artifact, group, symbol), Error.None)
		}
		messages: [2]diagnostic.Message
		storage: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
		input := retained_generic_syntax_test_input(fixture)
		input.node, input.diagnostics = 2, &sink
		input.number_reader = {user_data = &text, decode = retained_conditional_test_number}
		report: Uncovered_Report
		result, error := check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, result.mode, Addressing_Mode.Value)
		testing.expect_value(t, result.type, int_type if invalid else bool_type)
		testing.expect_value(t, sink.message_count, 1 if invalid else 0)
		if invalid && sink.message_count == 1 {
			testing.expect_value(t, messages[0].primary, source.Span{1, 2, 6})
			testing.expect_value(t, messages[0].message, "Cannot convert untyped value 'true' to 'i32' from 'untyped bool'")
		}
		if !invalid {
			sink = Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
			handled, mismatch_error := retained_generic_value_bool_mismatch(input, 5, int_type, group, {1, 0, 1}, &report)
			testing.expect_value(t, mismatch_error, Error.None)
			testing.expect(t, handled)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].primary, source.Span{1, 2, 6})
				testing.expect_value(t, messages[0].message, "Cannot convert untyped value 'true' to 'int' from 'untyped bool'")
			}
		}
	}
}
