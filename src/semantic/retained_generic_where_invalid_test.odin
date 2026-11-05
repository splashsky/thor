package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3generics_proc_where_nonboolean and its wrapped form.
@(test)
retained_generic_where_nonboolean_reports_caller :: proc(t: ^testing.T) {
	text := "where 1 f(1)"
	tokens := [?]syntax.Token{
		{kind = .Kw_Where, span = {1, 0, 5}}, {kind = .Integer, span = {1, 6, 7}},
		{kind = .Identifier, span = {1, 8, 9}}, {kind = .Open_Paren, span = {1, 9, 10}},
		{kind = .Integer, span = {1, 10, 11}}, {kind = .Close_Paren, span = {1, 11, 12}},
		{kind = .EOF, span = {1, 12, 12}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 12}, {0, 7}}, {.Where_Clause, 1, {1, 0, 7}, {0, 2}},
		{.Operator, 2, {1, 0, 5}, {0, 1}}, {.Expression_List, 2, {1, 6, 7}, {1, 2}},
		{.Literal_Expression, 4, {1, 6, 7}, {1, 2}},
	}
	wrapped_text := "where (1) (f)((1))"
	wrapped_tokens := [?]syntax.Token{
		{kind = .Kw_Where, span = {1, 0, 5}}, {kind = .Open_Paren, span = {1, 6, 7}},
		{kind = .Integer, span = {1, 7, 8}}, {kind = .Close_Paren, span = {1, 8, 9}},
		{kind = .Open_Paren, span = {1, 10, 11}}, {kind = .Identifier, span = {1, 11, 12}},
		{kind = .Close_Paren, span = {1, 12, 13}}, {kind = .Open_Paren, span = {1, 13, 14}},
		{kind = .Open_Paren, span = {1, 14, 15}}, {kind = .Integer, span = {1, 15, 16}},
		{kind = .Close_Paren, span = {1, 16, 17}}, {kind = .Close_Paren, span = {1, 17, 18}},
		{kind = .EOF, span = {1, 18, 18}},
	}
	wrapped_nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 18}, {0, 13}}, {.Where_Clause, 1, {1, 0, 9}, {0, 4}},
		{.Operator, 2, {1, 0, 5}, {0, 1}}, {.Expression_List, 2, {1, 6, 9}, {1, 4}},
		{.Parenthesized_Expression, 4, {1, 6, 9}, {1, 4}}, {.Literal_Expression, 5, {1, 7, 8}, {2, 3}},
	}
	for wrapped in ([?]bool{false, true}) {
		selected_text, selected_tokens, selected_nodes := text, tokens[:], nodes[:]
		condition, caller := source.Span{1, 6, 7}, source.Span{1, 8, 12}
		if wrapped {
			selected_text, selected_tokens, selected_nodes = wrapped_text, wrapped_tokens[:], wrapped_nodes[:]
			condition, caller = {1, 6, 9}, {1, 10, 18}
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
			valid, error := retained_check_polymorphic_where(input, 2, nil, fixture.snapshot, caller, &report)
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
				testing.expect_value(t, messages[1].primary, caller)
				testing.expect_value(t, messages[1].message, "at caller location")
			}
		}
	}
}
