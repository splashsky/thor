package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3_nested_procedure_literal_identity.
@(test)
retained_nested_handle_preserves_lexical_owner :: proc(t: ^testing.T) {
	text := "f::proc(){g::proc(){}}"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
		{kind = .Colon, span = {1, 2, 3}}, {kind = .Kw_Proc, span = {1, 3, 7}},
		{kind = .Open_Paren, span = {1, 7, 8}}, {kind = .Close_Paren, span = {1, 8, 9}},
		{kind = .Open_Brace, span = {1, 9, 10}}, {kind = .Identifier, span = {1, 10, 11}},
		{kind = .Colon, span = {1, 11, 12}}, {kind = .Colon, span = {1, 12, 13}},
		{kind = .Kw_Proc, span = {1, 13, 17}}, {kind = .Open_Paren, span = {1, 17, 18}},
		{kind = .Close_Paren, span = {1, 18, 19}}, {kind = .Open_Brace, span = {1, 19, 20}},
		{kind = .Close_Brace, span = {1, 20, 21}}, {kind = .Close_Brace, span = {1, 21, 22}},
		{kind = .EOF, span = {1, 22, 22}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 22}, tokens = {0, 17}},
		{kind = .Value_Declaration, parent = 1, span = {1, 0, 22}, tokens = {0, 16}},
		{kind = .Name, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Value_Region, parent = 2, span = {1, 3, 22}, tokens = {3, 16}},
		{kind = .Expression_List, parent = 4, span = {1, 3, 22}, tokens = {3, 16}},
		{kind = .Procedure_Expression, parent = 5, span = {1, 3, 22}, tokens = {3, 16}},
		{kind = .Procedure_Type, parent = 6, span = {1, 3, 9}, tokens = {3, 6}},
		{kind = .Operator, parent = 7, span = {1, 3, 7}, tokens = {3, 4}},
		{kind = .Parameter_List, parent = 7, span = {1, 7, 9}, tokens = {4, 6}},
		{kind = .Region, parent = 6, span = {1, 9, 22}, tokens = {6, 16}},
		{kind = .Block_Statement, parent = 10, span = {1, 9, 22}, tokens = {6, 16}},
		{kind = .Local_Declaration, parent = 11, span = {1, 10, 21}, tokens = {7, 15}},
		{kind = .Name_List, parent = 12, span = {1, 10, 11}, tokens = {7, 8}},
		{kind = .Name, parent = 13, span = {1, 10, 11}, tokens = {7, 8}},
		{kind = .Operator, parent = 12, span = {1, 11, 12}, tokens = {8, 9}},
		{kind = .Operator, parent = 12, span = {1, 12, 13}, tokens = {9, 10}},
		{kind = .Expression_List, parent = 12, span = {1, 13, 21}, tokens = {10, 15}},
		{kind = .Procedure_Expression, parent = 17, span = {1, 13, 21}, tokens = {10, 15}},
		{kind = .Procedure_Type, parent = 18, span = {1, 13, 19}, tokens = {10, 13}},
		{kind = .Operator, parent = 19, span = {1, 13, 17}, tokens = {10, 11}},
		{kind = .Parameter_List, parent = 19, span = {1, 17, 19}, tokens = {11, 13}},
		{kind = .Region, parent = 18, span = {1, 19, 21}, tokens = {13, 15}},
		{kind = .Block_Statement, parent = 22, span = {1, 19, 21}, tokens = {13, 15}},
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
	testing.expect_value(t, retained_register_declaration(checker, file, {owner, 1, 2, 0}), Error.None)
	files := [?]Retained_Declaration_File{{file = 1, scope = file, snapshot = snapshot, tree = tree}}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 6, snapshot = snapshot,
		retention_owner = owner, declaration_files = files[:], description = target.windows_amd64(), scratch = context.allocator,
	}
	report: Uncovered_Report
	parent, parent_error := retained_prepare_procedure_handle(input, &report)
	if !testing.expect_value(t, parent_error, Error.None) {return}
	parent_info, _ := retained_procedure_info(artifact, parent)
	procedure_scope, _ := artifact_scope(artifact, file, .Procedure)
	body_scope, _ := artifact_scope(artifact, procedure_scope, .Block)
	signature, _, scope_error := retained_register_procedure_body_scope(input, body_scope, &report)
	if !testing.expect_value(t, scope_error, Error.None) {return}
	testing.expect_value(t, signature, parent_info.signature)
	nested := input
	nested.node, nested.scope, nested.enclosing_procedure = 18, body_scope, signature
	child, _ := artifact_symbol(artifact, "g", body_scope, .Constant, 0, false, {1, 10, 11})
	_, unregistered_error := retained_prepare_nested_procedure_handle(nested, parent, child, &report)
	testing.expect_value(t, unregistered_error, Error.Uncovered_Construct)
	testing.expect_value(t, retained_register_lexical_declaration(checker, file, {child, 1, 12, 0}, signature), Error.None)
	impostor, _ := artifact_symbol(artifact, "z", body_scope, .Constant, 0, false, {1, 10, 11})
	testing.expect_value(t, retained_register_lexical_declaration(checker, file, {impostor, 1, 12, 0}, signature), Error.None)
	_, impostor_error := retained_prepare_nested_procedure_handle(nested, parent, impostor, &report)
	testing.expect_value(t, impostor_error, Error.Uncovered_Construct)
	handle, handle_error := retained_prepare_nested_procedure_handle(nested, parent, child, &report)
	if !testing.expect_value(t, handle_error, Error.None) {return}
	info, info_error := retained_procedure_info(artifact, handle)
	if !testing.expect_value(t, info_error, Error.None) {return}
	testing.expect_value(t, info.owner, child)
	testing.expect_value(t, info.parent, parent)
	testing.expect_value(t, info.declaring_scope, body_scope)
	testing.expect_value(t, info.expression, syntax.Node_ID(18))
	testing.expect_value(t, info.body, syntax.Node_ID(23))
	testing.expect(t, info.procedure_scope != 0 && handle != parent)
	scope_info, _ := scope_parent(artifact, info.procedure_scope)
	testing.expect_value(t, scope_info, body_scope)
	repeat, repeat_error := retained_prepare_nested_procedure_handle(nested, parent, child, &report)
	testing.expect_value(t, repeat_error, Error.None)
	testing.expect_value(t, repeat, handle)
	wrong := nested
	wrong.retention_owner = child
	_, wrong_error := retained_prepare_nested_procedure_handle(wrong, parent, child, &report)
	testing.expect_value(t, wrong_error, Error.Uncovered_Construct)
	nested_body, _ := artifact_scope(artifact, info.procedure_scope, .Block)
	registered_signature, registered_body, body_error := retained_register_nested_procedure_body_scope(nested, nested_body, &report)
	testing.expect_value(t, body_error, Error.None)
	testing.expect_value(t, registered_signature, info.signature)
	testing.expect_value(t, registered_body, info.body)
	testing.expect_value(t, artifact_assign_symbol_kind(artifact, child, .Procedure), Error.None)
	_, promoted_error := retained_procedure_info(artifact, handle)
	testing.expect_value(t, promoted_error, Error.None)
	fork, fork_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, fork_error, Error.None) {return}
	defer destroy_artifact(&fork)
	retained_release_procedure_body_scope(checker, body_scope)
	destroy_retained_checker(&checker)
	surviving, surviving_error := retained_procedure_info(artifact, handle)
	testing.expect_value(t, surviving_error, Error.None)
	testing.expect_value(t, surviving, info)
	forked, forked_error := retained_procedure_info(fork, handle)
	testing.expect_value(t, forked_error, Error.None)
	testing.expect_value(t, forked, info)
}
