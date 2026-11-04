package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_type_resolves_optional_procedures :: proc(t: ^testing.T) {
	for allocator_optional in ([?]bool{false, true}) {
		text := "proc() -> (int,bool) #optional_ok"
		if allocator_optional {text = "proc() -> (int,ErrX) #optional_allocator_error"}
		end := u64(len(text))
		snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, source_error, source.Error.None) {return}
		tokens := [?]syntax.Token{
			{kind = .Kw_Proc, span = {1, 0, 4}},
			{kind = .Open_Paren, span = {1, 4, 5}, origin = 1},
			{kind = .Close_Paren, span = {1, 5, 6}, origin = 2},
			{kind = .Arrow, span = {1, 7, 9}, origin = 3},
			{kind = .Open_Paren, span = {1, 10, 11}, origin = 4},
			{kind = .Identifier, span = {1, 11, 14}, origin = 5},
			{kind = .Comma, span = {1, 14, 15}, origin = 6},
			{kind = .Identifier, span = {1, 15, 19}, origin = 7},
			{kind = .Close_Paren, span = {1, 19, 20}, origin = 8},
			{kind = .Hash, span = {1, 21, 22}, origin = 9},
			{kind = .Identifier, span = {1, 22, end}, origin = 10},
			{kind = .EOF, span = {1, end, end}, origin = 11},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, end}, tokens = {0, 12}},
			{kind = .Procedure_Type, parent = 1, span = {1, 0, end}, tokens = {0, 11}},
			{kind = .Operator, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
			{kind = .Parameter_List, parent = 2, span = {1, 4, 6}, tokens = {1, 3}},
			{kind = .Operator, parent = 2, span = {1, 7, 9}, tokens = {3, 4}},
			{kind = .Result_List, parent = 2, span = {1, 10, 20}, tokens = {4, 9}},
			{kind = .Parameter_Declaration, parent = 6, span = {1, 11, 14}, tokens = {5, 6}},
			{kind = .Identifier_Expression, parent = 7, span = {1, 11, 14}, tokens = {5, 6}},
			{kind = .Parameter_Declaration, parent = 6, span = {1, 15, 19}, tokens = {7, 8}},
			{kind = .Identifier_Expression, parent = 9, span = {1, 15, 19}, tokens = {7, 8}},
			{kind = .Procedure_Tag_List, parent = 2, span = {1, 21, end}, tokens = {9, 11}},
			{kind = .Procedure_Tag, parent = 11, span = {1, 21, end}, tokens = {9, 11}},
			{kind = .Operator, parent = 12, span = {1, 21, 22}, tokens = {9, 10}},
			{kind = .Name, parent = 12, span = {1, 22, end}, tokens = {10, 11}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {
			source.destroy_snapshot(&snapshot)
			return
		}
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {
			syntax.destroy_tree(&tree)
			source.destroy_snapshot(&snapshot)
			return
		}
		scope, _ := artifact_scope(artifact, 0, .File)
		runtime_scope, _ := artifact_scope(artifact, 0, .Package)
		integer, _ := retained_typed_basic(artifact, .Int)
		boolean, _ := retained_typed_basic(artifact, .Bool)
		allocator_type, _ := artifact_distinct(artifact, integer)
		second := allocator_type if allocator_optional else boolean
		_, _ = artifact_symbol(artifact, "int", scope, .Type_Name, integer, false, {})
		_, _ = artifact_symbol(artifact, "ErrX" if allocator_optional else "bool", scope, .Type_Name, second, false, {})
		_, _ = artifact_symbol(artifact, "Allocator_Error", runtime_scope, .Type_Name, allocator_type, false, {})
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {
			destroy_artifact(&artifact)
			syntax.destroy_tree(&tree)
			source.destroy_snapshot(&snapshot)
			return
		}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			runtime_scope = runtime_scope, description = target.windows_amd64(), scratch = context.allocator,
		}
		report: Uncovered_Report
		procedure, error := retained_resolve_type(input, &report)
		if testing.expect_value(t, error, Error.None) {
			optional, optional_error := retained_proc_is_optional(artifact, procedure)
			testing.expect_value(t, optional_error, Error.None)
			testing.expect(t, optional)
			named, _ := artifact_distinct(artifact, procedure)
			named_optional, named_error := retained_proc_is_optional(artifact, named)
			testing.expect_value(t, named_error, Error.None)
			testing.expect(t, named_optional)
			params, _ := artifact_scope(artifact, scope, .Block)
			results, _ := artifact_scope(artifact, scope, .Block)
			_ = retained_proc_add(artifact, params, results, true, "", integer, {})
			_ = retained_proc_add(artifact, params, results, true, "", second, {})
			ordinary, ordinary_error := retained_proc_type(artifact, params, results, "")
			testing.expect_value(t, ordinary_error, Error.None)
			equal, equal_error := types_equal(artifact, procedure, ordinary)
			testing.expect_value(t, equal_error, Error.None)
			testing.expect(t, !equal)
			assignable, assign_error := retained_type_assignable(artifact, procedure, ordinary)
			testing.expect_value(t, assign_error, Error.None)
			testing.expect(t, !assignable)
		}
		if allocator_optional {
			input.runtime_scope = 0
			_, missing_error := retained_resolve_type(input, &report)
			testing.expect_value(t, missing_error, Error.Uncovered_Construct)
		}
		destroy_retained_checker(&checker)
		destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		source.destroy_snapshot(&snapshot)
	}
}

@(test)
retained_optional_procedure_validates_results :: proc(t: ^testing.T) {
	artifact, error := create_artifact(context.allocator)
	if !testing.expect_value(t, error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := retained_typed_basic(artifact, .Int)
	boolean, _ := retained_typed_basic(artifact, .Bool)
	for second in ([?]Type_ID{integer, boolean}) {
		params, _ := artifact_scope(artifact, 0, .Block)
		results, _ := artifact_scope(artifact, 0, .Block)
		_ = retained_proc_add(artifact, params, results, true, "", integer, {})
		_ = retained_proc_add(artifact, params, results, true, "", second, {})
		before := len((^Artifact_Data)(artifact).types)
		_, result_error := retained_proc_type(artifact, params, results, "", optional = .Boolean)
		if second == integer {
			testing.expect_value(t, result_error, Error.Invalid_Value)
			testing.expect_value(t, len((^Artifact_Data)(artifact).types), before)
		} else {
			testing.expect_value(t, result_error, Error.None)
		}
	}
	params, _ := artifact_scope(artifact, 0, .Block)
	results, _ := artifact_scope(artifact, 0, .Block)
	_ = retained_proc_add(artifact, params, results, true, "", integer, {})
	_, count_error := retained_proc_type(artifact, params, results, "", optional = .Boolean)
	testing.expect_value(t, count_error, Error.Invalid_Value)
	_ = retained_proc_add(artifact, params, results, true, "", boolean, {})
	_, missing_error := retained_proc_type(artifact, params, results, "", optional = .Allocator_Error)
	testing.expect_value(t, missing_error, Error.Invalid_Value)
	_, mismatch_error := retained_proc_type(artifact, params, results, "", optional = .Allocator_Error, allocator_error_type = integer)
	testing.expect_value(t, mismatch_error, Error.Invalid_Value)
	unresolved, _ := artifact_reserve_named(artifact)
	_, unresolved_error := retained_proc_type(artifact, params, results, "", optional = .Allocator_Error, allocator_error_type = unresolved)
	testing.expect_value(t, unresolved_error, Error.Uncovered_Construct)
}

@(test)
retained_optional_policies_share_procedure_identity :: proc(t: ^testing.T) {
	artifact, error := create_artifact(context.allocator)
	if !testing.expect_value(t, error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := retained_typed_basic(artifact, .Int)
	boolean, _ := retained_typed_basic(artifact, .Bool)
	procedures: [2]Type_ID
	for policy, index in ([?]Retained_Proc_Optional{.Boolean, .Allocator_Error}) {
		params, _ := artifact_scope(artifact, 0, .Block)
		results, _ := artifact_scope(artifact, 0, .Block)
		_ = retained_proc_add(artifact, params, results, true, "", integer, {})
		_ = retained_proc_add(artifact, params, results, true, "", boolean, {})
		expected := boolean if policy == .Allocator_Error else Type_ID(0)
		procedures[index], error = retained_proc_type(artifact, params, results, "", optional = policy, allocator_error_type = expected)
		testing.expect_value(t, error, Error.None)
	}
	equal, equal_error := types_equal(artifact, procedures[0], procedures[1])
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
}
