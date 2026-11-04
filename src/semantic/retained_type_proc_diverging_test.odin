package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_type_resolves_diverging_without_parameters :: proc(t: ^testing.T) {
	text := "proc() -> !"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Proc, span = {1, 0, 4}, origin = 0},
		{kind = .Open_Paren, span = {1, 4, 5}, origin = 1},
		{kind = .Close_Paren, span = {1, 5, 6}, origin = 2},
		{kind = .Arrow, span = {1, 7, 9}, origin = 3},
		{kind = .Not, span = {1, 10, 11}, origin = 4},
		{kind = .EOF, span = {1, 11, 11}, origin = 5},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 11}, tokens = {0, 6}},
		{kind = .Procedure_Type, parent = 1, span = {1, 0, 11}, tokens = {0, 5}},
		{kind = .Operator, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
		{kind = .Parameter_List, parent = 2, span = {1, 4, 6}, tokens = {1, 3}},
		{kind = .Operator, parent = 2, span = {1, 7, 9}, tokens = {3, 4}},
		{kind = .Result_List, parent = 2, span = {1, 10, 11}, tokens = {4, 5}},
		{kind = .Operator, parent = 6, span = {1, 10, 11}, tokens = {4, 5}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .File)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	report: Uncovered_Report
	procedure, error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	diverges, diverges_error := retained_proc_diverges(artifact, procedure)
	testing.expect_value(t, diverges_error, Error.None)
	testing.expect(t, diverges)
}

// Reference: m3_type_proc_diverging and m3_type_proc_diverging_assignment.
@(test)
retained_type_resolves_diverging_procedure :: proc(t: ^testing.T) {
	text := "proc(x: int) -> !"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Proc, span = {1, 0, 4}, origin = 0},
		{kind = .Open_Paren, span = {1, 4, 5}, origin = 1},
		{kind = .Identifier, span = {1, 5, 6}, origin = 2},
		{kind = .Colon, span = {1, 6, 7}, origin = 3},
		{kind = .Identifier, span = {1, 8, 11}, origin = 4},
		{kind = .Close_Paren, span = {1, 11, 12}, origin = 5},
		{kind = .Arrow, span = {1, 13, 15}, origin = 6},
		{kind = .Not, span = {1, 16, 17}, origin = 7},
		{kind = .EOF, span = {1, 17, 17}, origin = 8},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 17}, tokens = {0, 9}},
		{kind = .Procedure_Type, parent = 1, span = {1, 0, 17}, tokens = {0, 8}},
		{kind = .Operator, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
		{kind = .Parameter_List, parent = 2, span = {1, 4, 12}, tokens = {1, 6}},
		{kind = .Parameter_Declaration, parent = 4, span = {1, 5, 11}, tokens = {2, 5}},
		{kind = .Name_List, parent = 5, span = {1, 5, 6}, tokens = {2, 3}},
		{kind = .Name, parent = 6, span = {1, 5, 6}, tokens = {2, 3}},
		{kind = .Operator, parent = 5, span = {1, 6, 7}, tokens = {3, 4}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 8, 11}, tokens = {4, 5}},
		{kind = .Operator, parent = 2, span = {1, 13, 15}, tokens = {6, 7}},
		{kind = .Result_List, parent = 2, span = {1, 16, 17}, tokens = {7, 8}},
		{kind = .Operator, parent = 11, span = {1, 16, 17}, tokens = {7, 8}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .File)
	integer, _ := retained_typed_basic(artifact, .Int)
	_, _ = artifact_symbol(artifact, "int", scope, .Type_Name, integer, false, {})
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	description := target.windows_amd64()
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, scratch = context.allocator,
	}
	report: Uncovered_Report
	procedure, error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	diverges, diverges_error := retained_proc_diverges(artifact, procedure)
	testing.expect_value(t, diverges_error, Error.None)
	testing.expect(t, diverges)
	named, _ := artifact_distinct(artifact, procedure)
	named_diverges, named_error := retained_proc_diverges(artifact, named)
	testing.expect_value(t, named_error, Error.None)
	testing.expect(t, named_diverges)
	result, result_error := procedure_result_type(artifact, procedure)
	testing.expect_value(t, result_error, Error.None)
	testing.expect_value(t, result, Type_ID(0))
	info, _ := type_info(artifact, procedure)
	rendered, render_ok := render_proc_source(artifact, info, description, context.allocator, 0)
	if testing.expect(t, render_ok) {testing.expect_value(t, rendered, "proc(int) -> !")}
	delete(rendered, context.allocator)
	ordinary, _ := retained_assign_test_proc(artifact, integer, 0, "")
	equal, equal_error := types_equal(artifact, procedure, ordinary)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, !equal)
	members, _ := artifact_scope(artifact, 0, .Block)
	testing.expect_value(t, retained_union_add(artifact, members, procedure, {}), Error.None)
	testing.expect_value(t, retained_union_add(artifact, members, ordinary, {}), Error.None)
	testing.expect(t, !shape_equal((^Artifact_Data)(artifact), procedure, ordinary))
	for pair in ([?][2]Type_ID{{procedure, ordinary}, {ordinary, procedure}}) {
		assignable, assign_error := retained_type_assignable(artifact, pair[0], pair[1])
		testing.expect_value(t, assign_error, Error.None)
		testing.expect(t, !assignable)
	}
	params, _ := artifact_scope(artifact, 0, .Block)
	results, _ := artifact_scope(artifact, 0, .Block)
	_ = retained_proc_add(artifact, params, results, true, "", integer, {})
	before := len((^Artifact_Data)(artifact).types)
	_, invalid_error := retained_proc_type(artifact, params, results, "", diverging = true)
	testing.expect_value(t, invalid_error, Error.Invalid_Value)
	testing.expect_value(t, len((^Artifact_Data)(artifact).types), before)
}
