package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3_recursive_procedure_type.
@(test)
retained_recursive_procedure_signature_assignment :: proc(t: ^testing.T) {
	text := "proc(x:T)"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Proc, span = {1, 0, 4}}, {kind = .Open_Paren, span = {1, 4, 5}},
		{kind = .Identifier, span = {1, 5, 6}}, {kind = .Colon, span = {1, 6, 7}},
		{kind = .Identifier, span = {1, 7, 8}}, {kind = .Close_Paren, span = {1, 8, 9}},
		{kind = .EOF, span = {1, 9, 9}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 9}, tokens = {0, 7}},
		{kind = .Procedure_Type, parent = 1, span = {1, 0, 9}, tokens = {0, 6}},
		{kind = .Operator, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
		{kind = .Parameter_List, parent = 2, span = {1, 4, 9}, tokens = {1, 6}},
		{kind = .Parameter_Declaration, parent = 4, span = {1, 5, 8}, tokens = {2, 5}},
		{kind = .Name_List, parent = 5, span = {1, 5, 6}, tokens = {2, 3}},
		{kind = .Name, parent = 6, span = {1, 5, 6}, tokens = {2, 3}},
		{kind = .Operator, parent = 5, span = {1, 6, 7}, tokens = {3, 4}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 7, 8}, tokens = {4, 5}},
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
	file, _ := artifact_scope(artifact, 0, .File)
	named, named_error := artifact_reserve_named(artifact)
	if !testing.expect_value(t, named_error, Error.None) {return}
	_, _ = artifact_symbol(artifact, "T", file, .Type_Name, named, false, {})
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	report: Uncovered_Report
	signature, signature_error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, signature_error, Error.None) {return}
	_, unresolved_error := retained_type_assignable(artifact, signature, named)
	testing.expect_value(t, unresolved_error, Error.Uncovered_Construct)
	testing.expect_value(t, artifact_complete_named(artifact, named, signature), Error.None)
	other, other_error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, other_error, Error.None) {return}
	for pair in ([?][2]Type_ID{{signature, named}, {named, signature}, {signature, signature}, {other, named}}) {
		assignable, error := retained_type_assignable(artifact, pair[0], pair[1])
		testing.expect_value(t, error, Error.None)
		testing.expect(t, assignable)
	}
	params, _ := artifact_scope(artifact, file, .Block)
	results, _ := artifact_scope(artifact, file, .Block)
	integer, _ := retained_typed_basic(artifact, .Int)
	testing.expect_value(t, retained_proc_add(artifact, params, results, false, "", integer, {}), Error.None)
	different, different_error := retained_proc_type(artifact, params, results, "")
	if !testing.expect_value(t, different_error, Error.None) {return}
	assignable, error := retained_type_assignable(artifact, signature, different)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, !assignable)
	parameter, parameter_error := artifact_symbol(artifact, "cycle", params, .Variable, integer, false, {})
	if !testing.expect_value(t, parameter_error, Error.None) {return}
	testing.expect_value(t, artifact_assign_symbol_type(artifact, parameter, different), Error.None)
	_, anonymous_error := retained_type_assignable(artifact, different, different)
	testing.expect_value(t, anonymous_error, Error.Uncovered_Construct)
}
