package semantic

import "../syntax"
import "core:testing"

// Reference: m3generics_group_return_wrapped.
@(test)
retained_generic_group_template_preserves_wrapped_result :: proc(t: ^testing.T) {
	text := "f::proc(x:($T))->(T){}\nf(1)"
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
		{kind = .Colon, span = {1, 2, 3}}, {kind = .Kw_Proc, span = {1, 3, 7}},
		{kind = .Open_Paren, span = {1, 7, 8}}, {kind = .Identifier, span = {1, 8, 9}},
		{kind = .Colon, span = {1, 9, 10}}, {kind = .Open_Paren, span = {1, 10, 11}},
		{kind = .Dollar, span = {1, 11, 12}}, {kind = .Identifier, span = {1, 12, 13}},
		{kind = .Close_Paren, span = {1, 13, 14}}, {kind = .Close_Paren, span = {1, 14, 15}},
		{kind = .Arrow, span = {1, 15, 17}}, {kind = .Open_Paren, span = {1, 17, 18}},
		{kind = .Identifier, span = {1, 18, 19}}, {kind = .Close_Paren, span = {1, 19, 20}},
		{kind = .Open_Brace, span = {1, 20, 21}}, {kind = .Close_Brace, span = {1, 21, 22}},
		{kind = .Identifier, span = {1, 23, 24}}, {kind = .Open_Paren, span = {1, 24, 25}},
		{kind = .Integer, span = {1, 25, 26}}, {kind = .Close_Paren, span = {1, 26, 27}},
		{kind = .EOF, span = {1, 27, 27}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 27}, {0, 23}}, {.Value_Declaration, 1, {1, 0, 22}, {0, 18}},
		{.Name, 2, {1, 0, 1}, {0, 1}}, {.Value_Region, 2, {1, 3, 22}, {3, 18}},
		{.Expression_List, 4, {1, 3, 22}, {3, 18}}, {.Procedure_Expression, 5, {1, 3, 22}, {3, 18}},
		{.Procedure_Type, 6, {1, 3, 20}, {3, 16}}, {.Operator, 7, {1, 3, 7}, {3, 4}},
		{.Parameter_List, 7, {1, 7, 15}, {4, 12}}, {.Parameter_Declaration, 9, {1, 8, 14}, {5, 11}},
		{.Name_List, 10, {1, 8, 9}, {5, 6}}, {.Name, 11, {1, 8, 9}, {5, 6}},
		{.Operator, 10, {1, 9, 10}, {6, 7}}, {.Parenthesized_Expression, 10, {1, 10, 14}, {7, 11}},
		{.Polymorphic_Type, 14, {1, 11, 13}, {8, 10}}, {.Operator, 15, {1, 11, 12}, {8, 9}},
		{.Name, 15, {1, 12, 13}, {9, 10}}, {.Operator, 7, {1, 15, 17}, {12, 13}},
		{.Result_List, 7, {1, 17, 20}, {13, 16}}, {.Parenthesized_Expression, 19, {1, 17, 20}, {13, 16}},
		{.Identifier_Expression, 20, {1, 18, 19}, {14, 15}},
		{.Region, 6, {1, 20, 22}, {16, 18}}, {.Block_Statement, 22, {1, 20, 22}, {16, 18}},
		{.Call_Expression, 1, {1, 23, 27}, {18, 22}}, {.Identifier_Expression, 24, {1, 23, 24}, {18, 19}},
		{.Argument_List, 24, {1, 24, 27}, {19, 22}}, {.Literal_Expression, 26, {1, 25, 26}, {20, 21}},
	}
	fixture, ok := retained_generic_syntax_test_open(t, text, tokens[:], nodes[:])
	if !ok {return}
	defer retained_generic_syntax_test_close(&fixture)
	file, _ := artifact_scope(fixture.artifact, fixture.scope, .File)
	owner, _ := artifact_symbol(fixture.artifact, "f", fixture.scope, .Procedure, 0, false, {1, 0, 1})
	testing.expect_value(t, retained_register_declaration(fixture.checker, file, {owner, 1, 2, 0}), Error.None)
	files := [?]Retained_Declaration_File{{file = 1, scope = file, snapshot = fixture.snapshot, tree = fixture.tree}}
	input := retained_generic_syntax_test_input(fixture)
	input.scope, input.node, input.declaration_files = file, 2, files[:]
	input.number_reader = {user_data = &text, decode = retained_conditional_test_number}
	template, known, error := retained_generic_group_template(input, owner)
	testing.expect_value(t, error, Error.None)
	if !testing.expect(t, known) {return}
	testing.expect_value(t, template.result_polymorphic, "T")
	printed, print_error := retained_generic_group_template_text(input, template, context.allocator)
	testing.expect_value(t, print_error, Error.None)
	testing.expect_value(t, printed, "proc(x: ($T)) -> (: T)")
	delete(printed, context.allocator)
	template.type_parentheses[0] += 1
	template.result_parentheses += 1
	printed, print_error = retained_generic_group_template_text(input, template, context.allocator)
	testing.expect_value(t, print_error, Error.None)
	testing.expect_value(t, printed, "proc(x: (($T))) -> (: (T))")
	delete(printed, context.allocator)
	input.node = 24
	instance := ""
	matched, _, trial_error := retained_generic_group_trial_template(input, owner, 25, 26, &instance, context.allocator)
	testing.expect_value(t, trial_error, Error.None)
	testing.expect(t, matched)
	if matched {testing.expect_value(t, instance, "proc(int) -> int"); delete(instance, context.allocator)}
}
