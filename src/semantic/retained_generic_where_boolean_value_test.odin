package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3generics_value_bool_where and its wrapped form.
@(test)
retained_generic_where_uses_boolean_value_binding :: proc(t: ^testing.T) {
	text := "B where B"
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Kw_Where, span = {1, 2, 7}},
		{kind = .Identifier, span = {1, 8, 9}}, {kind = .EOF, span = {1, 9, 9}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 9}, {0, 4}}, {.Where_Clause, 1, {1, 2, 9}, {1, 3}},
		{.Operator, 2, {1, 2, 7}, {1, 2}}, {.Expression_List, 2, {1, 8, 9}, {2, 3}},
		{.Identifier_Expression, 4, {1, 8, 9}, {2, 3}},
	}
	wrapped_text := "B where (B)"
	wrapped_tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Kw_Where, span = {1, 2, 7}},
		{kind = .Open_Paren, span = {1, 8, 9}}, {kind = .Identifier, span = {1, 9, 10}},
		{kind = .Close_Paren, span = {1, 10, 11}}, {kind = .EOF, span = {1, 11, 11}},
	}
	wrapped_nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 11}, {0, 6}}, {.Where_Clause, 1, {1, 2, 11}, {1, 5}},
		{.Operator, 2, {1, 2, 7}, {1, 2}}, {.Expression_List, 2, {1, 8, 11}, {2, 5}},
		{.Parenthesized_Expression, 4, {1, 8, 11}, {2, 5}}, {.Identifier_Expression, 5, {1, 9, 10}, {3, 4}},
	}
	for wrapped in ([?]bool{false, true}) {
		selected_text, selected_tokens, selected_nodes := text, tokens[:], nodes[:]
		condition := source.Span{1, 8, 9}
		if wrapped {
			selected_text, selected_tokens, selected_nodes = wrapped_text, wrapped_tokens[:], wrapped_nodes[:]
			condition = {1, 8, 11}
		}
		fixture, ok := retained_generic_syntax_test_open(t, selected_text, selected_tokens, selected_nodes)
		if !ok {return}
		defer retained_generic_syntax_test_close(&fixture)
		boolean, _ := retained_typed_basic(fixture.artifact, .Bool)
		data := (^Retained_Checker_Data)(fixture.checker)
		true_value, _ := retained_store_exact(data, 0, {kind = .Bool, boolean = true})
		false_value, _ := retained_store_exact(data, 0, {kind = .Bool, boolean = false})
		bindings := [?]Retained_Polymorphic_Syntax_Binding{{
			name = "B", span = {1, 0, 1}, kind = .Value, value = {mode = .Constant, type = boolean, exact = true_value},
		}}
		messages: [1]diagnostic.Message
		notes: [8]string
		storage: [512]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = storage[:]}
		input := retained_generic_syntax_test_input(fixture)
		input.node, input.diagnostics = 2, &sink
		report: Uncovered_Report
		valid, error := retained_check_polymorphic_where(input, 2, bindings[:], fixture.snapshot, {1, 0, 1}, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect(t, valid)
		bindings[0].value.exact = false_value
		valid, error = retained_check_polymorphic_where(input, 2, bindings[:], fixture.snapshot, {1, 0, 1}, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect(t, !valid)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].primary, condition)
			if testing.expect(t, len(messages[0].notes) >= 3) {
				testing.expect_value(t, messages[0].notes[2], "\t\tB : bool : false;")
			}
		}
	}
}
