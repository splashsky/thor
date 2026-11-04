package semantic

import "../source"
import "../syntax"
import "../target"
import "../diagnostic"
import "core:testing"

@(test)
retained_optional_procedure_reports_result_count :: proc(t: ^testing.T) {
	for allocator_optional in ([?]bool{false, true}) {
		retained_optional_procedure_reports_one_count(t, allocator_optional)
	}
}

@(private="package")
retained_optional_procedure_reports_one_count :: proc(t: ^testing.T, allocator_optional: bool) {
	text := "proc() -> int #optional_ok"
	if allocator_optional {text = "proc() -> int #optional_allocator_error"}
	end := u64(len(text))
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Proc, span = {1, 0, 4}}, {kind = .Open_Paren, span = {1, 4, 5}},
		{kind = .Close_Paren, span = {1, 5, 6}}, {kind = .Arrow, span = {1, 7, 9}},
		{kind = .Identifier, span = {1, 10, 13}}, {kind = .Hash, span = {1, 14, 15}},
		{kind = .Identifier, span = {1, 15, end}}, {kind = .EOF, span = {1, end, end}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, end}, tokens = {0, 8}},
		{kind = .Procedure_Type, parent = 1, span = {1, 0, end}, tokens = {0, 7}},
		{kind = .Operator, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
		{kind = .Parameter_List, parent = 2, span = {1, 4, 6}, tokens = {1, 3}},
		{kind = .Operator, parent = 2, span = {1, 7, 9}, tokens = {3, 4}},
		{kind = .Result_List, parent = 2, span = {1, 10, 13}, tokens = {4, 5}},
		{kind = .Identifier_Expression, parent = 6, span = {1, 10, 13}, tokens = {4, 5}},
		{kind = .Procedure_Tag_List, parent = 2, span = {1, 14, end}, tokens = {5, 7}},
		{kind = .Procedure_Tag, parent = 8, span = {1, 14, end}, tokens = {5, 7}},
		{kind = .Operator, parent = 9, span = {1, 14, 15}, tokens = {5, 6}},
		{kind = .Name, parent = 9, span = {1, 15, end}, tokens = {6, 7}},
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
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	report: Uncovered_Report
	_, no_sink := retained_resolve_type(input, &report)
	testing.expect_value(t, no_sink, Error.Uncovered_Construct)
	messages: [2]diagnostic.Message
	storage: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input.diagnostics = &sink
	procedure, error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	path: [65]Type_ID
	testing.expect(t, !retained_type_proven((^Artifact_Data)(artifact), procedure, &path, 0))
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 0, 13})
		expected := "A procedure type with the #optional_ok tag requires 2 return values, got 1"
		if allocator_optional {expected = "A procedure type with the #optional_allocator_error tag requires 2 return values, got 1"}
		testing.expect_value(t, messages[0].message, expected)
	}
	sink.message_count, sink.text_count, sink.error_count = 0, 0, 0
	invalid_count, count_error := retained_proc_optional_count(input, 2, 4, 6, .Both, &report)
	testing.expect_value(t, count_error, Error.None)
	testing.expect(t, invalid_count)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, "A procedure type with the #optional_ok tag requires 2 return values, got 1")
	}
	sink.message_count, sink.text_count, sink.error_count = 0, 0, 0
	invalid_count, count_error = retained_proc_optional_count(input, 2, 4, 6, .Boolean, &report, true)
	testing.expect_value(t, count_error, Error.None)
	testing.expect(t, invalid_count)
	testing.expect_value(t, sink.message_count, 0)
}

@(test)
retained_optional_diverging_procedure_reports_zero_results :: proc(t: ^testing.T) {
	text := "proc() -> ! #optional_ok"
	end := u64(len(text))
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Proc, span = {1, 0, 4}}, {kind = .Open_Paren, span = {1, 4, 5}},
		{kind = .Close_Paren, span = {1, 5, 6}}, {kind = .Arrow, span = {1, 7, 9}},
		{kind = .Not, span = {1, 10, 11}}, {kind = .Hash, span = {1, 12, 13}},
		{kind = .Identifier, span = {1, 13, end}}, {kind = .EOF, span = {1, end, end}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, end}, tokens = {0, 8}},
		{kind = .Procedure_Type, parent = 1, span = {1, 0, end}, tokens = {0, 7}},
		{kind = .Operator, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
		{kind = .Parameter_List, parent = 2, span = {1, 4, 6}, tokens = {1, 3}},
		{kind = .Operator, parent = 2, span = {1, 7, 9}, tokens = {3, 4}},
		{kind = .Result_List, parent = 2, span = {1, 10, 11}, tokens = {4, 5}},
		{kind = .Operator, parent = 6, span = {1, 10, 11}, tokens = {4, 5}},
		{kind = .Procedure_Tag_List, parent = 2, span = {1, 12, end}, tokens = {5, 7}},
		{kind = .Procedure_Tag, parent = 8, span = {1, 12, end}, tokens = {5, 7}},
		{kind = .Operator, parent = 9, span = {1, 12, 13}, tokens = {5, 6}},
		{kind = .Name, parent = 9, span = {1, 13, end}, tokens = {6, 7}},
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
	messages: [2]diagnostic.Message
	storage: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator, diagnostics = &sink,
	}
	report: Uncovered_Report
	procedure, error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	path: [65]Type_ID
	testing.expect(t, !retained_type_proven((^Artifact_Data)(artifact), procedure, &path, 0))
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 0, 6})
		testing.expect_value(t, messages[0].message, "A procedure type with the #optional_ok tag requires 2 return values, got 0")
	}
}

@(test)
retained_optional_procedure_reports_tag_conflict :: proc(t: ^testing.T) {
	text := "proc() -> (int,bool) #optional_ok #optional_allocator_error"
	end := u64(len(text))
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Proc, span = {1, 0, 4}}, {kind = .Open_Paren, span = {1, 4, 5}},
		{kind = .Close_Paren, span = {1, 5, 6}}, {kind = .Arrow, span = {1, 7, 9}},
		{kind = .Open_Paren, span = {1, 10, 11}}, {kind = .Identifier, span = {1, 11, 14}},
		{kind = .Comma, span = {1, 14, 15}}, {kind = .Identifier, span = {1, 15, 19}},
		{kind = .Close_Paren, span = {1, 19, 20}}, {kind = .Hash, span = {1, 21, 22}},
		{kind = .Identifier, span = {1, 22, 33}}, {kind = .Hash, span = {1, 34, 35}},
		{kind = .Identifier, span = {1, 35, end}}, {kind = .EOF, span = {1, end, end}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, end}, tokens = {0, 14}},
		{kind = .Procedure_Type, parent = 1, span = {1, 0, end}, tokens = {0, 13}},
		{kind = .Operator, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
		{kind = .Parameter_List, parent = 2, span = {1, 4, 6}, tokens = {1, 3}},
		{kind = .Operator, parent = 2, span = {1, 7, 9}, tokens = {3, 4}},
		{kind = .Result_List, parent = 2, span = {1, 10, 20}, tokens = {4, 9}},
		{kind = .Parameter_Declaration, parent = 6, span = {1, 11, 14}, tokens = {5, 6}},
		{kind = .Identifier_Expression, parent = 7, span = {1, 11, 14}, tokens = {5, 6}},
		{kind = .Parameter_Declaration, parent = 6, span = {1, 15, 19}, tokens = {7, 8}},
		{kind = .Identifier_Expression, parent = 9, span = {1, 15, 19}, tokens = {7, 8}},
		{kind = .Procedure_Tag_List, parent = 2, span = {1, 21, end}, tokens = {9, 13}},
		{kind = .Procedure_Tag, parent = 11, span = {1, 21, 33}, tokens = {9, 11}},
		{kind = .Operator, parent = 12, span = {1, 21, 22}, tokens = {9, 10}},
		{kind = .Name, parent = 12, span = {1, 22, 33}, tokens = {10, 11}},
		{kind = .Procedure_Tag, parent = 11, span = {1, 34, end}, tokens = {11, 13}},
		{kind = .Operator, parent = 15, span = {1, 34, 35}, tokens = {11, 12}},
		{kind = .Name, parent = 15, span = {1, 35, end}, tokens = {12, 13}},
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
	_, _ = artifact_symbol(artifact, "bool", scope, .Type_Name, integer, false, {})
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	report: Uncovered_Report
	_, no_sink := retained_resolve_type(input, &report)
	testing.expect_value(t, no_sink, Error.Uncovered_Construct)
	messages: [2]diagnostic.Message
	storage: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input.diagnostics = &sink
	procedure, error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	path: [65]Type_ID
	testing.expect(t, !retained_type_proven((^Artifact_Data)(artifact), procedure, &path, 0))
	if testing.expect_value(t, sink.message_count, 2) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 0, 20})
		testing.expect_value(t, messages[0].message, "A procedure type cannot have both an #optional_ok tag and #optional_allocator_error")
		testing.expect_value(t, messages[1].primary, source.Span{1, 15, 15})
		testing.expect_value(t, messages[1].message, "Second return value of an #optional_ok procedure must be a boolean, got int")
	}
}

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
			members, _ := artifact_scope(artifact, scope, .Block)
			testing.expect_value(t, retained_union_add(artifact, members, procedure, {}), Error.None)
			testing.expect_value(t, retained_union_add(artifact, members, ordinary, {}), Error.None)
			assignable, assign_error := retained_type_assignable(artifact, procedure, ordinary)
			testing.expect_value(t, assign_error, Error.None)
			testing.expect(t, !assignable)
		}
		if allocator_optional {
			input.runtime_scope = 0
			_, missing_error := retained_resolve_type(input, &report)
			testing.expect_value(t, missing_error, Error.Uncovered_Construct)
			input.runtime_scope = runtime_scope
			error_symbol := scope_member((^Artifact_Data)(artifact), scope, "ErrX", false)
			if !testing.expect(t, error_symbol != 0) {return}
			(^Artifact_Data)(artifact).symbols[int(error_symbol) - 1].type = integer
			_, no_sink := retained_resolve_type(input, &report)
			testing.expect_value(t, no_sink, Error.Uncovered_Construct)
			messages: [2]diagnostic.Message
			storage: [256]u8
			sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
			input.diagnostics = &sink
			invalid, invalid_error := retained_resolve_type(input, &report)
			if testing.expect_value(t, invalid_error, Error.None) {
				path: [65]Type_ID
				testing.expect(t, !retained_type_proven((^Artifact_Data)(artifact), invalid, &path, 0))
				if testing.expect_value(t, sink.message_count, 1) {
					testing.expect_value(t, messages[0].primary, source.Span{1, 0, 20})
					testing.expect_value(t, messages[0].message, "A procedure type with the #optional_allocator_error expects a `runtime.Allocator_Error`, got 'int'")
				}
			}
		} else {
			boolean_symbol := scope_member((^Artifact_Data)(artifact), scope, "bool", false)
			if !testing.expect(t, boolean_symbol != 0) {return}
			(^Artifact_Data)(artifact).symbols[int(boolean_symbol) - 1].type = integer
			_, no_sink := retained_resolve_type(input, &report)
			testing.expect_value(t, no_sink, Error.Uncovered_Construct)
			messages: [2]diagnostic.Message
			storage: [256]u8
			sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
			input.diagnostics = &sink
			invalid, invalid_error := retained_resolve_type(input, &report)
			if testing.expect_value(t, invalid_error, Error.None) {
				path: [65]Type_ID
				testing.expect(t, !retained_type_proven((^Artifact_Data)(artifact), invalid, &path, 0))
				if testing.expect_value(t, sink.message_count, 1) {
					testing.expect_value(t, messages[0].primary, source.Span{1, 15, 15})
					testing.expect_value(t, messages[0].message, "Second return value of an #optional_ok procedure must be a boolean, got int")
				}
			}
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
	first, _ := artifact_distinct(artifact, integer)
	second, _ := artifact_distinct(artifact, integer)
	named_params, _ := artifact_scope(artifact, 0, .Block)
	named_results, _ := artifact_scope(artifact, 0, .Block)
	_ = retained_proc_add(artifact, named_params, named_results, true, "", integer, {})
	_ = retained_proc_add(artifact, named_params, named_results, true, "", first, {})
	_, named_error := retained_proc_type(artifact, named_params, named_results, "", optional = .Allocator_Error, allocator_error_type = second)
	testing.expect_value(t, named_error, Error.Invalid_Value)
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

@(test)
retained_optional_signature_mutation_fails_closed :: proc(t: ^testing.T) {
	artifact, error := create_artifact(context.allocator)
	if !testing.expect_value(t, error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := retained_typed_basic(artifact, .Int)
	boolean, _ := retained_typed_basic(artifact, .Bool)
	params, _ := artifact_scope(artifact, 0, .Block)
	results, _ := artifact_scope(artifact, 0, .Block)
	_ = retained_proc_add(artifact, params, results, true, "", integer, {})
	_ = retained_proc_add(artifact, params, results, true, "", boolean, {})
	procedure, procedure_error := retained_proc_type(artifact, params, results, "", optional = .Boolean)
	if !testing.expect_value(t, procedure_error, Error.None) {return}
	_, add_error := artifact_symbol(artifact, "_", results, .Variable, integer, false, {})
	testing.expect_value(t, add_error, Error.None)
	_, assign_error := retained_type_assignable(artifact, procedure, procedure)
	testing.expect_value(t, assign_error, Error.Uncovered_Construct)
	_, comparable_error := retained_type_comparable(artifact, procedure)
	testing.expect_value(t, comparable_error, Error.Uncovered_Construct)
	diverging_params, _ := artifact_scope(artifact, 0, .Block)
	diverging_results, _ := artifact_scope(artifact, 0, .Block)
	diverging, diverging_error := retained_proc_type(artifact, diverging_params, diverging_results, "", diverging = true)
	if !testing.expect_value(t, diverging_error, Error.None) {return}
	_, add_error = artifact_symbol(artifact, "_", diverging_results, .Variable, integer, false, {})
	testing.expect_value(t, add_error, Error.None)
	_, assign_error = retained_type_assignable(artifact, diverging, diverging)
	testing.expect_value(t, assign_error, Error.Uncovered_Construct)
	ordinary_params, _ := artifact_scope(artifact, 0, .Block)
	ordinary_results, _ := artifact_scope(artifact, 0, .Block)
	_ = retained_proc_add(artifact, ordinary_params, ordinary_results, true, "", integer, {})
	ordinary, ordinary_error := retained_proc_type(artifact, ordinary_params, ordinary_results, "")
	if !testing.expect_value(t, ordinary_error, Error.None) {return}
	_, add_error = artifact_symbol(artifact, "_", ordinary_results, .Variable, boolean, false, {})
	testing.expect_value(t, add_error, Error.None)
	_, assign_error = retained_type_assignable(artifact, ordinary, ordinary)
	testing.expect_value(t, assign_error, Error.Uncovered_Construct)
}
