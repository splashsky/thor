package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_resolves_variadic_with_trailing_default :: proc(t: ^testing.T) {
	text := "proc(a:..int,b:[]int=nil)"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Proc, span = {1, 0, 4}}, {kind = .Open_Paren, span = {1, 4, 5}},
		{kind = .Identifier, span = {1, 5, 6}}, {kind = .Colon, span = {1, 6, 7}},
		{kind = .Range, span = {1, 7, 9}}, {kind = .Identifier, span = {1, 9, 12}},
		{kind = .Comma, span = {1, 12, 13}}, {kind = .Identifier, span = {1, 13, 14}},
		{kind = .Colon, span = {1, 14, 15}}, {kind = .Open_Bracket, span = {1, 15, 16}},
		{kind = .Close_Bracket, span = {1, 16, 17}}, {kind = .Identifier, span = {1, 17, 20}},
		{kind = .Assign, span = {1, 20, 21}}, {kind = .Identifier, span = {1, 21, 24}},
		{kind = .Close_Paren, span = {1, 24, 25}}, {kind = .EOF, span = {1, 25, 25}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 25}, tokens = {0, 16}},
		{kind = .Procedure_Type, parent = 1, span = {1, 0, 25}, tokens = {0, 15}},
		{kind = .Operator, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
		{kind = .Parameter_List, parent = 2, span = {1, 4, 25}, tokens = {1, 15}},
		{kind = .Parameter_Declaration, parent = 4, span = {1, 5, 12}, tokens = {2, 6}},
		{kind = .Name_List, parent = 5, span = {1, 5, 6}, tokens = {2, 3}},
		{kind = .Name, parent = 6, span = {1, 5, 6}, tokens = {2, 3}},
		{kind = .Operator, parent = 5, span = {1, 6, 7}, tokens = {3, 4}},
		{kind = .Variadic_Type, parent = 5, span = {1, 7, 12}, tokens = {4, 6}},
		{kind = .Operator, parent = 9, span = {1, 7, 9}, tokens = {4, 5}},
		{kind = .Identifier_Expression, parent = 9, span = {1, 9, 12}, tokens = {5, 6}},
		{kind = .Parameter_Declaration, parent = 4, span = {1, 13, 24}, tokens = {7, 14}},
		{kind = .Name_List, parent = 12, span = {1, 13, 14}, tokens = {7, 8}},
		{kind = .Name, parent = 13, span = {1, 13, 14}, tokens = {7, 8}},
		{kind = .Operator, parent = 12, span = {1, 14, 15}, tokens = {8, 9}},
		{kind = .Slice_Type, parent = 12, span = {1, 15, 20}, tokens = {9, 12}},
		{kind = .Type_Parameters, parent = 16, span = {1, 15, 17}, tokens = {9, 11}},
		{kind = .Identifier_Expression, parent = 16, span = {1, 17, 20}, tokens = {11, 12}},
		{kind = .Operator, parent = 12, span = {1, 20, 21}, tokens = {12, 13}},
		{kind = .Identifier_Expression, parent = 12, span = {1, 21, 24}, tokens = {13, 14}},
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
	description := target.windows_amd64()
	testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None)
	scope, _ := artifact_scope(artifact, universe, .File)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, scratch = context.allocator,
	}
	report: Uncovered_Report
	procedure, error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	variadic, variadic_error := procedure_variadic(artifact, procedure)
	testing.expect_value(t, variadic_error, Error.None)
	testing.expect_value(t, variadic.index, 0)
	info, _ := type_info(artifact, procedure)
	tail := scope_member((^Artifact_Data)(artifact), info.params, "b", false)
	present, proven, default_error := retained_proven_parameter_default(input, tail)
	testing.expect_value(t, default_error, Error.None)
	testing.expect(t, present && proven)
	path: [65]Type_ID
	testing.expect(t, retained_type_proven((^Artifact_Data)(artifact), procedure, &path, 0))
}

// Reference: m3_proc_variadic_trailing_default.
@(test)
retained_variadic_accepts_checked_trailing_default :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := retained_typed_basic(artifact, .Int)
	slice, _ := artifact_slice(artifact, integer)
	params, _ := artifact_scope(artifact, 0, .Block)
	results, _ := artifact_scope(artifact, 0, .Block)
	testing.expect_value(t, retained_proc_add(artifact, params, results, false, "items", slice, {}), Error.None)
	testing.expect_value(t, retained_proc_add(artifact, params, results, false, "tail", slice, {}), Error.None)
	tail := Symbol_ID(len((^Artifact_Data)(artifact).symbols))
	_, missing := retained_proc_type(artifact, params, results, "", 0)
	testing.expect_value(t, missing, Error.Invalid_Value)
	testing.expect_value(t, artifact_param_default_nil(artifact, tail, "nil"), Error.None)
	procedure, error := retained_proc_type(artifact, params, results, "", 0)
	if !testing.expect_value(t, error, Error.None) {return}
	variadic, variadic_error := procedure_variadic(artifact, procedure)
	testing.expect_value(t, variadic_error, Error.None)
	testing.expect_value(t, variadic.index, 0)
	path: [65]Type_ID
	testing.expect(t, retained_type_proven((^Artifact_Data)(artifact), procedure, &path, 0))
	other_params, _ := artifact_scope(artifact, 0, .Block)
	other_results, _ := artifact_scope(artifact, 0, .Block)
	_ = retained_proc_add(artifact, other_params, other_results, false, "a", slice, {})
	_ = retained_proc_add(artifact, other_params, other_results, false, "b", slice, {})
	other, other_error := retained_proc_type(artifact, other_params, other_results, "", 1)
	if !testing.expect_value(t, other_error, Error.None) {return}
	equal, equal_error := types_equal(artifact, procedure, other)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
}

@(test)
retained_procedure_resolves_c_variadic_parameter :: proc(t: ^testing.T) {
	text := `proc "c"(x:int, #c_vararg y: ..u8)`
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Proc, span = {1, 0, 4}, origin = 0},
		{kind = .String, span = {1, 5, 8}, origin = 1},
		{kind = .Open_Paren, span = {1, 8, 9}, origin = 2},
		{kind = .Identifier, span = {1, 9, 10}, origin = 3},
		{kind = .Colon, span = {1, 10, 11}, origin = 4},
		{kind = .Identifier, span = {1, 11, 14}, origin = 5},
		{kind = .Comma, span = {1, 14, 15}, origin = 6},
		{kind = .Hash, span = {1, 16, 17}, origin = 7},
		{kind = .Identifier, span = {1, 17, 25}, origin = 8},
		{kind = .Identifier, span = {1, 26, 27}, origin = 9},
		{kind = .Colon, span = {1, 27, 28}, origin = 10},
		{kind = .Range, span = {1, 29, 31}, origin = 11},
		{kind = .Identifier, span = {1, 31, 33}, origin = 12},
		{kind = .Close_Paren, span = {1, 33, 34}, origin = 13},
		{kind = .EOF, span = {1, 34, 34}, origin = 14},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 34}, tokens = {0, 15}},
		{kind = .Procedure_Type, parent = 1, span = {1, 0, 34}, tokens = {0, 14}},
		{kind = .Operator, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
		{kind = .Calling_Convention, parent = 2, span = {1, 5, 8}, tokens = {1, 2}},
		{kind = .Parameter_List, parent = 2, span = {1, 8, 34}, tokens = {2, 14}},
		{kind = .Parameter_Declaration, parent = 5, span = {1, 9, 14}, tokens = {3, 6}},
		{kind = .Name_List, parent = 6, span = {1, 9, 10}, tokens = {3, 4}},
		{kind = .Name, parent = 7, span = {1, 9, 10}, tokens = {3, 4}},
		{kind = .Operator, parent = 6, span = {1, 10, 11}, tokens = {4, 5}},
		{kind = .Identifier_Expression, parent = 6, span = {1, 11, 14}, tokens = {5, 6}},
		{kind = .Parameter_Declaration, parent = 5, span = {1, 16, 33}, tokens = {7, 13}},
		{kind = .Parameter_Prefix_List, parent = 11, span = {1, 16, 25}, tokens = {7, 9}},
		{kind = .Parameter_Prefix, parent = 12, span = {1, 16, 25}, tokens = {7, 9}},
		{kind = .Operator, parent = 13, span = {1, 16, 17}, tokens = {7, 8}},
		{kind = .Name, parent = 13, span = {1, 17, 25}, tokens = {8, 9}},
		{kind = .Name_List, parent = 11, span = {1, 26, 27}, tokens = {9, 10}},
		{kind = .Name, parent = 16, span = {1, 26, 27}, tokens = {9, 10}},
		{kind = .Operator, parent = 11, span = {1, 27, 28}, tokens = {10, 11}},
		{kind = .Variadic_Type, parent = 11, span = {1, 29, 33}, tokens = {11, 13}},
		{kind = .Operator, parent = 19, span = {1, 29, 31}, tokens = {11, 12}},
		{kind = .Identifier_Expression, parent = 19, span = {1, 31, 33}, tokens = {12, 13}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .File)
	integer, _ := retained_typed_basic(artifact, .Int)
	u8_type, _ := retained_typed_basic(artifact, .U8)
	_, _ = artifact_symbol(artifact, "int", scope, .Type_Name, integer, false, {})
	_, _ = artifact_symbol(artifact, "u8", scope, .Type_Name, u8_type, false, {})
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
	variadic, variadic_error := procedure_variadic(artifact, procedure)
	testing.expect_value(t, variadic_error, Error.None)
	testing.expect(t, variadic.variadic && variadic.c_vararg)
	testing.expect_value(t, variadic.index, 1)
	data := (^Artifact_Data)(artifact)
	params := data.types[int(procedure) - 1].params
	field := scope_member(data, params, "y", false)
	if !testing.expect(t, field != 0) {return}
	info := data.types[int(data.symbols[int(field) - 1].type) - 1]
	testing.expect_value(t, info.kind, Type_Kind.Slice)
	testing.expect_value(t, info.elem_a, u8_type)
}

@(test)
retained_procedure_variadic_identity_and_validation :: proc(t: ^testing.T) {
	artifact, error := create_artifact(context.allocator)
	if !testing.expect_value(t, error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := retained_typed_basic(artifact, .Int)
	slice, _ := artifact_slice(artifact, integer)
	values := [?]struct {index: int, c_vararg: bool}{
		{-1, false}, {0, false}, {0, true},
	}
	procedures: [3]Type_ID
	for value, i in values {
		params, _ := artifact_scope(artifact, 0, .Block)
		results, _ := artifact_scope(artifact, 0, .Block)
		testing.expect_value(t, retained_proc_add(artifact, params, results, false, "", slice, {}), Error.None)
		procedures[i], error = retained_proc_type(artifact, params, results, "c", value.index, value.c_vararg)
		testing.expect_value(t, error, Error.None)
	}
	for i in 0..<len(procedures) {
		for j in 0..<len(procedures) {
			equal, equal_error := types_equal(artifact, procedures[i], procedures[j])
			testing.expect_value(t, equal_error, Error.None)
			testing.expect_value(t, equal, i == j)
		}
	}
	twin_params, _ := artifact_scope(artifact, 0, .Block)
	twin_results, _ := artifact_scope(artifact, 0, .Block)
	testing.expect_value(t, retained_proc_add(artifact, twin_params, twin_results, false, "items", slice, {}), Error.None)
	twin, twin_error := retained_proc_type(artifact, twin_params, twin_results, "c", 0)
	testing.expect_value(t, twin_error, Error.None)
	equal, equal_error := types_equal(artifact, procedures[1], twin)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
	normal, normal_error := procedure_variadic(artifact, procedures[0])
	testing.expect_value(t, normal_error, Error.None)
	testing.expect(t, !normal.variadic && !normal.c_vararg)
	testing.expect_value(t, normal.index, -1)
	params, _ := artifact_scope(artifact, 0, .Block)
	results, _ := artifact_scope(artifact, 0, .Block)
	testing.expect_value(t, retained_proc_add(artifact, params, results, false, "", slice, {}), Error.None)
	_, error = retained_proc_type(artifact, params, results, "", 0, true)
	testing.expect_value(t, error, Error.Invalid_Value)
	_, error = retained_proc_type(artifact, params, results, "c", -1, true)
	testing.expect_value(t, error, Error.Invalid_Value)
	_, error = retained_proc_type(artifact, params, results, "c", 1, false)
	testing.expect_value(t, error, Error.Invalid_Value)
}

@(test)
retained_variadic_signature_mutation_fails_closed :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := retained_typed_basic(artifact, .Int)
	slice, _ := artifact_slice(artifact, integer)
	params, _ := artifact_scope(artifact, 0, .Block)
	results, _ := artifact_scope(artifact, 0, .Block)
	_ = retained_proc_add(artifact, params, results, false, "items", slice, {})
	procedure, procedure_error := retained_proc_type(artifact, params, results, "", 0)
	if !testing.expect_value(t, procedure_error, Error.None) {return}
	_, add_error := artifact_symbol(artifact, "later", params, .Variable, integer, false, {})
	testing.expect_value(t, add_error, Error.None)
	_, assign_error := retained_type_assignable(artifact, procedure, procedure)
	testing.expect_value(t, assign_error, Error.Uncovered_Construct)
	_, comparable_error := retained_type_comparable(artifact, procedure)
	testing.expect_value(t, comparable_error, Error.Uncovered_Construct)
	_, relation_error := retained_procedure_assignment_on_target(artifact, procedure, procedure, target.windows_amd64())
	testing.expect_value(t, relation_error, Error.Uncovered_Construct)
	other_params, _ := artifact_scope(artifact, 0, .Block)
	other_results, _ := artifact_scope(artifact, 0, .Block)
	_ = retained_proc_add(artifact, other_params, other_results, false, "items", slice, {})
	other, other_error := retained_proc_type(artifact, other_params, other_results, "c", 0, true)
	if !testing.expect_value(t, other_error, Error.None) {return}
	data := (^Artifact_Data)(artifact)
	for symbol, index in data.symbols {
		if symbol.scope == other_params {
			testing.expect_value(t, artifact_assign_symbol_type(artifact, Symbol_ID(index + 1), integer), Error.None)
			break
		}
	}
	_, assign_error = retained_type_assignable(artifact, other, other)
	testing.expect_value(t, assign_error, Error.Uncovered_Construct)
}
