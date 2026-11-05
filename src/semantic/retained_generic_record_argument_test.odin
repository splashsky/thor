package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3generics_record_value_type_argument_budget and its wrapped form.
@(test)
retained_generic_record_type_argument_consumes_two_errors :: proc(t: ^testing.T) {
	text := "Box::struct(N:int){}\nBox(int)"
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 3}}, {kind = .Colon, span = {1, 3, 4}},
		{kind = .Colon, span = {1, 4, 5}}, {kind = .Kw_Struct, span = {1, 5, 11}},
		{kind = .Open_Paren, span = {1, 11, 12}}, {kind = .Identifier, span = {1, 12, 13}},
		{kind = .Colon, span = {1, 13, 14}}, {kind = .Identifier, span = {1, 14, 17}},
		{kind = .Close_Paren, span = {1, 17, 18}}, {kind = .Open_Brace, span = {1, 18, 19}},
		{kind = .Close_Brace, span = {1, 19, 20}}, {kind = .Identifier, span = {1, 21, 24}},
		{kind = .Open_Paren, span = {1, 24, 25}}, {kind = .Identifier, span = {1, 25, 28}},
		{kind = .Close_Paren, span = {1, 28, 29}}, {kind = .EOF, span = {1, 29, 29}},
	}

	// Reference: m3generics_record_value_type_arguments_budget.
	@(test)
	retained_generic_record_type_arguments_keep_budget_order :: proc(t: ^testing.T) {
		text := "Box::struct(N,M:int){}\nBox(int,bool)"
		tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 3}}, {kind = .Colon, span = {1, 3, 4}},
			{kind = .Colon, span = {1, 4, 5}}, {kind = .Kw_Struct, span = {1, 5, 11}},
			{kind = .Open_Paren, span = {1, 11, 12}}, {kind = .Identifier, span = {1, 12, 13}},
			{kind = .Comma, span = {1, 13, 14}}, {kind = .Identifier, span = {1, 14, 15}},
			{kind = .Colon, span = {1, 15, 16}}, {kind = .Identifier, span = {1, 16, 19}},
			{kind = .Close_Paren, span = {1, 19, 20}}, {kind = .Open_Brace, span = {1, 20, 21}},
			{kind = .Close_Brace, span = {1, 21, 22}}, {kind = .Identifier, span = {1, 23, 26}},
			{kind = .Open_Paren, span = {1, 26, 27}}, {kind = .Identifier, span = {1, 27, 30}},
			{kind = .Comma, span = {1, 30, 31}}, {kind = .Identifier, span = {1, 31, 35}},
			{kind = .Close_Paren, span = {1, 35, 36}}, {kind = .EOF, span = {1, 36, 36}},
		}
		nodes := [?]syntax.Node{
			{.File, 0, {1, 0, 36}, {0, 20}}, {.Value_Declaration, 1, {1, 0, 22}, {0, 13}},
			{.Name, 2, {1, 0, 3}, {0, 1}}, {.Value_Region, 2, {1, 5, 22}, {3, 13}},
			{.Expression_List, 4, {1, 5, 22}, {3, 13}}, {.Struct_Type, 5, {1, 5, 22}, {3, 13}},
			{.Operator, 6, {1, 5, 11}, {3, 4}}, {.Parameter_List, 6, {1, 11, 20}, {4, 11}},
			{.Parameter_Declaration, 8, {1, 12, 19}, {5, 10}}, {.Name_List, 9, {1, 12, 15}, {5, 8}},
			{.Name, 10, {1, 12, 13}, {5, 6}}, {.Name, 10, {1, 14, 15}, {7, 8}},
			{.Operator, 9, {1, 15, 16}, {8, 9}}, {.Identifier_Expression, 9, {1, 16, 19}, {9, 10}},
			{.Field_List, 6, {1, 20, 22}, {11, 13}}, {.Call_Expression, 1, {1, 23, 36}, {13, 19}},
			{.Identifier_Expression, 16, {1, 23, 26}, {13, 14}}, {.Argument_List, 16, {1, 26, 36}, {14, 19}},
			{.Identifier_Expression, 18, {1, 27, 30}, {15, 16}}, {.Identifier_Expression, 18, {1, 31, 35}, {17, 18}},
		}
		fixture, ok := retained_generic_syntax_test_open(t, text, tokens[:], nodes[:])
		if !ok {return}
		defer retained_generic_syntax_test_close(&fixture)
		file, _ := artifact_scope(fixture.artifact, fixture.scope, .File)
		owner, _ := artifact_symbol(fixture.artifact, "Box", fixture.scope, .Constant, 0, false, {1, 0, 3})
		testing.expect_value(t, retained_register_declaration(fixture.checker, file, {owner, 1, 2, 0}), Error.None)
		files := [?]Retained_Declaration_File{{file = 1, scope = file, snapshot = fixture.snapshot, tree = fixture.tree}}
		messages: [4]diagnostic.Message
		storage: [512]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:], error_limit = 3}
		input := retained_generic_syntax_test_input(fixture)
		input.scope, input.node, input.diagnostics, input.declaration_files = file, 16, &sink, files[:]
		report: Uncovered_Report
		_, error := check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.Diagnostic_Limit)
		testing.expect(t, sink.budget_stopped)
		testing.expect_value(t, sink.error_count, 4)
		if testing.expect_value(t, sink.message_count, 3) {
			testing.expect_value(t, messages[0].primary, source.Span{1, 27, 30})
			testing.expect_value(t, messages[1].primary, messages[0].primary)
			testing.expect_value(t, messages[2].primary, source.Span{1, 31, 35})
			testing.expect_value(t, messages[2].message, "Cannot assign 'bool', a type, to a polymorphic type argument")
		}
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 29}, {0, 16}}, {.Value_Declaration, 1, {1, 0, 20}, {0, 11}},
		{.Name, 2, {1, 0, 3}, {0, 1}}, {.Value_Region, 2, {1, 5, 20}, {3, 11}},
		{.Expression_List, 4, {1, 5, 20}, {3, 11}}, {.Struct_Type, 5, {1, 5, 20}, {3, 11}},
		{.Operator, 6, {1, 5, 11}, {3, 4}}, {.Parameter_List, 6, {1, 11, 18}, {4, 9}},
		{.Parameter_Declaration, 8, {1, 12, 17}, {5, 8}}, {.Name_List, 9, {1, 12, 13}, {5, 6}},
		{.Name, 10, {1, 12, 13}, {5, 6}}, {.Operator, 9, {1, 13, 14}, {6, 7}},
		{.Identifier_Expression, 9, {1, 14, 17}, {7, 8}}, {.Field_List, 6, {1, 18, 20}, {9, 11}},
		{.Call_Expression, 1, {1, 21, 29}, {11, 15}}, {.Identifier_Expression, 15, {1, 21, 24}, {11, 12}},
		{.Argument_List, 15, {1, 24, 29}, {12, 15}}, {.Identifier_Expression, 17, {1, 25, 28}, {13, 14}},
	}
	wrapped_tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 3}}, {kind = .Colon, span = {1, 3, 4}},
		{kind = .Colon, span = {1, 4, 5}}, {kind = .Kw_Struct, span = {1, 5, 11}},
		{kind = .Open_Paren, span = {1, 11, 12}}, {kind = .Identifier, span = {1, 12, 13}},
		{kind = .Colon, span = {1, 13, 14}}, {kind = .Identifier, span = {1, 14, 17}},
		{kind = .Close_Paren, span = {1, 17, 18}}, {kind = .Open_Brace, span = {1, 18, 19}},
		{kind = .Close_Brace, span = {1, 19, 20}}, {kind = .Open_Paren, span = {1, 21, 22}},
		{kind = .Identifier, span = {1, 22, 25}}, {kind = .Close_Paren, span = {1, 25, 26}},
		{kind = .Open_Paren, span = {1, 26, 27}}, {kind = .Open_Paren, span = {1, 27, 28}},
		{kind = .Identifier, span = {1, 28, 31}}, {kind = .Close_Paren, span = {1, 31, 32}},
		{kind = .Close_Paren, span = {1, 32, 33}}, {kind = .EOF, span = {1, 33, 33}},
	}
	wrapped_nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 33}, {0, 20}}, {.Value_Declaration, 1, {1, 0, 20}, {0, 11}},
		{.Name, 2, {1, 0, 3}, {0, 1}}, {.Value_Region, 2, {1, 5, 20}, {3, 11}},
		{.Expression_List, 4, {1, 5, 20}, {3, 11}}, {.Struct_Type, 5, {1, 5, 20}, {3, 11}},
		{.Operator, 6, {1, 5, 11}, {3, 4}}, {.Parameter_List, 6, {1, 11, 18}, {4, 9}},
		{.Parameter_Declaration, 8, {1, 12, 17}, {5, 8}}, {.Name_List, 9, {1, 12, 13}, {5, 6}},
		{.Name, 10, {1, 12, 13}, {5, 6}}, {.Operator, 9, {1, 13, 14}, {6, 7}},
		{.Identifier_Expression, 9, {1, 14, 17}, {7, 8}}, {.Field_List, 6, {1, 18, 20}, {9, 11}},
		{.Call_Expression, 1, {1, 21, 33}, {11, 19}}, {.Parenthesized_Expression, 15, {1, 21, 26}, {11, 14}},
		{.Identifier_Expression, 16, {1, 22, 25}, {12, 13}}, {.Argument_List, 15, {1, 26, 33}, {14, 19}},
		{.Parenthesized_Expression, 18, {1, 27, 32}, {15, 18}}, {.Identifier_Expression, 19, {1, 28, 31}, {16, 17}},
	}
	for wrapped in ([?]bool{false, true}) {
	for limit in ([?]int{0, 1, 2}) {
		selected_text, selected_tokens, selected_nodes := text, tokens[:], nodes[:]
		if wrapped {
			selected_text, selected_tokens, selected_nodes = "Box::struct(N:int){}\n(Box)((int))", wrapped_tokens[:], wrapped_nodes[:]
		}
		fixture, ok := retained_generic_syntax_test_open(t, selected_text, selected_tokens, selected_nodes)
		if !ok {return}
		defer retained_generic_syntax_test_close(&fixture)
		file, _ := artifact_scope(fixture.artifact, fixture.scope, .File)
		owner, _ := artifact_symbol(fixture.artifact, "Box", fixture.scope, .Constant, 0, false, {1, 0, 3})
		testing.expect_value(t, retained_register_declaration(fixture.checker, file, {owner, 1, 2, 0}), Error.None)
		files := [?]Retained_Declaration_File{{file = 1, scope = file, snapshot = fixture.snapshot, tree = fixture.tree}}
		messages: [2]diagnostic.Message
		storage: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:], error_limit = limit}
		input := retained_generic_syntax_test_input(fixture)
		input.scope, input.node, input.diagnostics, input.declaration_files = file, 15, &sink, files[:]
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		if limit == 1 {
			testing.expect_value(t, error, Error.Diagnostic_Limit)
			testing.expect(t, sink.budget_stopped)
			testing.expect_value(t, sink.message_count, 1)
		} else {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
			testing.expect_value(t, sink.message_count, 2)
		}
		testing.expect_value(t, sink.error_count, 2)
		if sink.message_count > 0 {
			span := source.Span{1, 27, 32} if wrapped else source.Span{1, 25, 28}
			testing.expect_value(t, messages[0].primary, span)
			testing.expect_value(t, messages[0].message, "Cannot assign 'int', a type, to a polymorphic type argument")
		}
		if sink.message_count > 1 {
			span := source.Span{1, 27, 32} if wrapped else source.Span{1, 25, 28}
			testing.expect_value(t, messages[1].primary, span)
			testing.expect_value(t, messages[1].message, "Expected a constant value for this polymorphic type argument")
		}
	}
	}
}
