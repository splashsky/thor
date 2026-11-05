package semantic

import "../syntax"
import "core:testing"

// Reference: m3generics_group_import_replay and its wrapped form.
@(test)
retained_generic_group_reuses_resolved_declaration_members :: proc(t: ^testing.T) {
	text := "proc{a} g(1)"
	tokens := [?]syntax.Token{
		{kind = .Kw_Proc, span = {1, 0, 4}}, {kind = .Open_Brace, span = {1, 4, 5}},
		{kind = .Identifier, span = {1, 5, 6}}, {kind = .Close_Brace, span = {1, 6, 7}},
		{kind = .Identifier, span = {1, 8, 9}}, {kind = .Open_Paren, span = {1, 9, 10}},
		{kind = .Integer, span = {1, 10, 11}}, {kind = .Close_Paren, span = {1, 11, 12}},
		{kind = .EOF, span = {1, 12, 12}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 12}, {0, 9}}, {.Procedure_Group, 1, {1, 0, 7}, {0, 4}},
		{.Operator, 2, {1, 0, 4}, {0, 1}}, {.Identifier_Expression, 2, {1, 5, 6}, {2, 3}},
		{.Call_Expression, 1, {1, 8, 12}, {4, 8}}, {.Identifier_Expression, 5, {1, 8, 9}, {4, 5}},
		{.Argument_List, 5, {1, 9, 12}, {5, 8}}, {.Literal_Expression, 7, {1, 10, 11}, {6, 7}},
	}
	fixture, ok := retained_generic_syntax_test_open(t, text, tokens[:], nodes[:])
	if !ok {return}
	defer retained_generic_syntax_test_close(&fixture)
	file, _ := artifact_scope(fixture.artifact, fixture.scope, .File)
	integer, _ := retained_typed_basic(fixture.artifact, .Int)
	parameters, _ := artifact_scope(fixture.artifact, file, .Block)
	results, _ := artifact_scope(fixture.artifact, file, .Block)
	testing.expect_value(t, retained_proc_add(fixture.artifact, parameters, results, false, "x", integer, {}), Error.None)
	signature, _ := retained_proc_type(fixture.artifact, parameters, results, "contextless")
	member, _ := artifact_symbol(fixture.artifact, "a", fixture.scope, .Procedure, signature, false, {1, 5, 6})
	testing.expect_value(t, retained_register_declaration(fixture.checker, file, {member, 1, 1, 0}), Error.None)
	checker := (^Retained_Checker_Data)(fixture.checker)
	checker.declarations[0].state = .Resolving
	_, resolving_error := retained_generic_group_resolved_member(fixture.checker, member)
	testing.expect_value(t, resolving_error, Error.Unresolved)
	checker.declarations[0].state = .Resolved
	checker.declarations[0].operand = {mode = .Value, type = signature, symbol = member}
	checker.declarations[0].attribute_errors = true
	_, attribute_error := retained_generic_group_resolved_member(fixture.checker, member)
	testing.expect_value(t, attribute_error, Error.Unresolved)
	checker.declarations[0].attribute_errors = false
	owner, _ := artifact_symbol(fixture.artifact, "g", fixture.scope, .Constant, 0, false, {1, 8, 9})
	input := retained_generic_syntax_test_input(fixture)
	input.scope, input.node, input.retention_owner = file, 2, owner
	input.number_reader = {user_data = &text, decode = retained_conditional_test_number}
	report: Uncovered_Report
	group, error := retained_generic_group(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	testing.expect_value(t, group.mode, Addressing_Mode.Procedure_Group)
	input.node, input.retention_owner = 5, 0
	selected, select_error := retained_generic_group_select(input, group, 6, 7, &report)
	testing.expect_value(t, select_error, Error.None)
	testing.expect_value(t, selected.symbol, member)
}
