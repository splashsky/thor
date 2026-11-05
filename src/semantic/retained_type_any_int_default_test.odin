package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3fmt_any_int_default and its wrapped form.
@(test)
retained_procedure_infers_any_int_default :: proc(t: ^testing.T) {
	text := "proc(#any_int n:=1){}"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Proc, span = {1, 0, 4}}, {kind = .Open_Paren, span = {1, 4, 5}},
		{kind = .Hash, span = {1, 5, 6}}, {kind = .Identifier, span = {1, 6, 13}},
		{kind = .Identifier, span = {1, 14, 15}}, {kind = .Colon, span = {1, 15, 16}},
		{kind = .Assign, span = {1, 16, 17}}, {kind = .Integer, span = {1, 17, 18}},
		{kind = .Close_Paren, span = {1, 18, 19}}, {kind = .Open_Brace, span = {1, 19, 20}},
		{kind = .Close_Brace, span = {1, 20, 21}}, {kind = .EOF, span = {1, 21, 21}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 21}, tokens = {0, 12}},
		{kind = .Procedure_Expression, parent = 1, span = {1, 0, 21}, tokens = {0, 11}},
		{kind = .Procedure_Type, parent = 2, span = {1, 0, 19}, tokens = {0, 9}},
		{kind = .Operator, parent = 3, span = {1, 0, 4}, tokens = {0, 1}},
		{kind = .Parameter_List, parent = 3, span = {1, 4, 19}, tokens = {1, 9}},
		{kind = .Parameter_Declaration, parent = 5, span = {1, 5, 18}, tokens = {2, 8}},
		{kind = .Parameter_Prefix_List, parent = 6, span = {1, 5, 13}, tokens = {2, 4}},
		{kind = .Parameter_Prefix, parent = 7, span = {1, 5, 13}, tokens = {2, 4}},
		{kind = .Operator, parent = 8, span = {1, 5, 6}, tokens = {2, 3}},
		{kind = .Name, parent = 8, span = {1, 6, 13}, tokens = {3, 4}},
		{kind = .Name_List, parent = 6, span = {1, 14, 15}, tokens = {4, 5}},
		{kind = .Name, parent = 11, span = {1, 14, 15}, tokens = {4, 5}},
		{kind = .Operator, parent = 6, span = {1, 15, 16}, tokens = {5, 6}},
		{kind = .Operator, parent = 6, span = {1, 16, 17}, tokens = {6, 7}},
		{kind = .Literal_Expression, parent = 6, span = {1, 17, 18}, tokens = {7, 8}},
		{kind = .Block_Statement, parent = 2, span = {1, 19, 21}, tokens = {9, 11}},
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
	description := target.windows_amd64()
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, scratch = context.allocator,
		number_reader = {user_data = &text, decode = retained_conditional_test_number},
	}
	report: Uncovered_Report
	signature, _, error := retained_prepare_procedure_literal_signature(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	info, info_error := type_info(artifact, signature)
	if !testing.expect_value(t, info_error, Error.None) {return}
	symbol, lookup_error := lookup_name(artifact, info.params, "n")
	if !testing.expect_value(t, lookup_error, Error.None) {return}
	parameter, parameter_error := symbol_info(artifact, symbol)
	testing.expect_value(t, parameter_error, Error.None)
	testing.expect(t, parameter.any_int)
	basic, basic_error := retained_basic_info(artifact, parameter.type)
	testing.expect_value(t, basic_error, Error.None)
	testing.expect_value(t, basic.typed, target.Basic_Kind.Int)
	present, proven, proof_error := retained_proven_parameter_default(input, symbol)
	testing.expect_value(t, proof_error, Error.None)
	testing.expect(t, present && proven)
}
