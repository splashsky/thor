package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3generics_record_where_nonboolean and its wrapped form.
@(test)
retained_generic_record_where_nonboolean_reports_keyword :: proc(t: ^testing.T) {
	text := "struct where 1"
	tokens := [?]syntax.Token{
		{kind = .Kw_Struct, span = {1, 0, 6}}, {kind = .Kw_Where, span = {1, 7, 12}},
		{kind = .Integer, span = {1, 13, 14}}, {kind = .EOF, span = {1, 14, 14}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 14}, {0, 4}}, {.Struct_Type, 1, {1, 0, 14}, {0, 3}},
		{.Operator, 2, {1, 0, 6}, {0, 1}}, {.Where_Clause, 2, {1, 7, 14}, {1, 3}},
		{.Operator, 4, {1, 7, 12}, {1, 2}}, {.Expression_List, 4, {1, 13, 14}, {2, 3}},
		{.Literal_Expression, 6, {1, 13, 14}, {2, 3}},
	}
	wrapped_text := "struct where (1)"
	wrapped_tokens := [?]syntax.Token{
		{kind = .Kw_Struct, span = {1, 0, 6}}, {kind = .Kw_Where, span = {1, 7, 12}},
		{kind = .Open_Paren, span = {1, 13, 14}}, {kind = .Integer, span = {1, 14, 15}},
		{kind = .Close_Paren, span = {1, 15, 16}}, {kind = .EOF, span = {1, 16, 16}},
	}
	wrapped_nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 16}, {0, 6}}, {.Struct_Type, 1, {1, 0, 16}, {0, 5}},
		{.Operator, 2, {1, 0, 6}, {0, 1}}, {.Where_Clause, 2, {1, 7, 16}, {1, 5}},
		{.Operator, 4, {1, 7, 12}, {1, 2}}, {.Expression_List, 4, {1, 13, 16}, {2, 5}},
		{.Parenthesized_Expression, 6, {1, 13, 16}, {2, 5}}, {.Literal_Expression, 7, {1, 14, 15}, {3, 4}},
	}
	for wrapped in ([?]bool{false, true}) {
		selected_text, selected_tokens, selected_nodes := text, tokens[:], nodes[:]
		condition := source.Span{1, 13, 14}
		if wrapped {
			selected_text, selected_tokens, selected_nodes = wrapped_text, wrapped_tokens[:], wrapped_nodes[:]
			condition = {1, 13, 16}
		}
		fixture, ok := retained_generic_syntax_test_open(t, selected_text, selected_tokens, selected_nodes)
		if !ok {return}
		defer retained_generic_syntax_test_close(&fixture)
		for limit in ([?]int{1, 2}) {
			messages: [2]diagnostic.Message
			storage: [256]u8
			sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:], error_limit = limit}
			input := retained_generic_syntax_test_input(fixture)
			input.node, input.diagnostics = 2, &sink
			input.number_reader = {user_data = &selected_text, decode = retained_conditional_test_number}
			report: Uncovered_Report
			valid, error := retained_generic_record_where(input, 4, &report, nil, nil)
			testing.expect(t, !valid)
			if limit == 1 {
				testing.expect_value(t, error, Error.Diagnostic_Limit)
				testing.expect(t, sink.budget_stopped)
				testing.expect_value(t, sink.message_count, 1)
			} else {
				testing.expect_value(t, error, Error.None)
				testing.expect_value(t, sink.message_count, 2)
			}
			testing.expect_value(t, sink.error_count, 2)
			if sink.message_count > 0 {
				testing.expect_value(t, messages[0].primary, condition)
				testing.expect_value(t, messages[0].message, "'where' clauses expect a constant boolean evaluation")
			}
			if sink.message_count > 1 {
				testing.expect_value(t, messages[1].primary, source.Span{1, 0, 6})
				testing.expect_value(t, messages[1].message, "at caller location")
			}
		}
	}
}
