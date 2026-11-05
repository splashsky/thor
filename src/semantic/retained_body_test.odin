package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_body_accepts_matching_assigned_owner_signature :: proc(t: ^testing.T) {
	text := "f::proc(){}"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
		{kind = .Colon, span = {1, 2, 3}}, {kind = .Kw_Proc, span = {1, 3, 7}},
		{kind = .Open_Paren, span = {1, 7, 8}}, {kind = .Close_Paren, span = {1, 8, 9}},
		{kind = .Open_Brace, span = {1, 9, 10}}, {kind = .Close_Brace, span = {1, 10, 11}},
		{kind = .EOF, span = {1, 11, 11}},
	}

	@(test)
	retained_body_binds_parameters_and_named_results :: proc(t: ^testing.T) {
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		file, _ := artifact_scope(artifact, 0, .File)
		params, _ := artifact_scope(artifact, file, .Block)
		results, _ := artifact_scope(artifact, params, .Block)
		integer, _ := retained_typed_basic(artifact, .Int)
		testing.expect_value(t, retained_proc_add(artifact, params, results, false, "arg", integer, {}), Error.None)
		testing.expect_value(t, retained_proc_add(artifact, params, results, true, "result", integer, {}), Error.None)
		signature, signature_error := retained_proc_type(artifact, params, results, "")
		if !testing.expect_value(t, signature_error, Error.None) {return}
		scope, _ := artifact_scope(artifact, file, .Procedure)
		input := Retained_Check_Input{checker = checker, scratch = context.allocator}
		if !testing.expect_value(t, retained_body_bind_signature(input, signature, scope), Error.None) {return}
		for example in ([?]struct {name: string, mode: Addressing_Mode}{
			{"arg", .Value}, {"result", .Variable},
		}) {
			symbol, lookup_error := lookup_name(artifact, scope, example.name)
			if !testing.expect_value(t, lookup_error, Error.None) {return}
			operand, operand_error := retained_lexical_operand(checker, scope, symbol)
			if !testing.expect_value(t, operand_error, Error.None) {return}
			testing.expect_value(t, operand.mode, example.mode)
			testing.expect_value(t, operand.type, integer)
		}
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 11}, tokens = {0, 9}},
		{kind = .Value_Declaration, parent = 1, span = {1, 0, 11}, tokens = {0, 8}},
		{kind = .Name, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Value_Region, parent = 2, span = {1, 3, 11}, tokens = {3, 8}},
		{kind = .Expression_List, parent = 4, span = {1, 3, 11}, tokens = {3, 8}},
		{kind = .Procedure_Expression, parent = 5, span = {1, 3, 11}, tokens = {3, 8}},
		{kind = .Procedure_Type, parent = 6, span = {1, 3, 9}, tokens = {3, 6}},
		{kind = .Operator, parent = 7, span = {1, 3, 7}, tokens = {3, 4}},
		{kind = .Parameter_List, parent = 7, span = {1, 7, 9}, tokens = {4, 6}},
		{kind = .Region, parent = 6, span = {1, 9, 11}, tokens = {6, 8}},
		{kind = .Block_Statement, parent = 10, span = {1, 9, 11}, tokens = {6, 8}},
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
	pkg, _ := artifact_scope(artifact, universe, .Package)
	file, _ := artifact_scope(artifact, pkg, .File)
	owner, _ := artifact_symbol(artifact, "f", pkg, .Procedure, 0, false, {1, 0, 1})
	if !testing.expect_value(t, retained_register_declaration(checker, file, {owner, 1, 2, 0}), Error.None) {return}
	files := [?]Retained_Declaration_File{{file = 1, scope = file, snapshot = snapshot, tree = tree}}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 6, snapshot = snapshot,
		retention_owner = owner, declaration_files = files[:], description = target.windows_amd64(), scratch = context.allocator,
	}
	report: Uncovered_Report
	signature, _, signature_error := retained_prepare_procedure_signature(input, &report)
	if !testing.expect_value(t, signature_error, Error.None) {return}
	if !testing.expect_value(t, artifact_assign_symbol_type(artifact, owner, signature), Error.None) {return}
	testing.expect_value(t, retained_check_procedure_body(input, &report), Error.None)
	saved := retained_generic_checkpoint(checker)
	testing.expect_value(t, retained_record_instrumentation(checker, owner, .Enabled), Error.None)
	testing.expect_value(t, retained_check_procedure_body(input, &report), Error.None)
	retained_generic_rollback(checker, saved)
	testing.expect_value(t, retained_record_instrumentation(checker, owner, .Default, 1), Error.None)
	testing.expect_value(t, retained_check_procedure_body(input, &report), Error.None)
	procedure, procedure_error := retained_procedure_for_owner(artifact, owner)
	if !testing.expect_value(t, procedure_error, Error.None) {return}
	info, info_error := retained_procedure_info(artifact, procedure)
	testing.expect_value(t, info_error, Error.None)
	testing.expect_value(t, info.owner, owner)
	testing.expect_value(t, info.expression, syntax.Node_ID(6))
	testing.expect_value(t, info.body, syntax.Node_ID(11))
	equal, equal_error := types_equal(artifact, info.signature, signature)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
}
