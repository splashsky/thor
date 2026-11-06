package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3fmt_recursive_alias and its wrapped form.
@(test)
retained_recursive_pointer_alias_resolves_before_record :: proc(t: ^testing.T) {
	text := "package p\nA::^B\nB::struct{next:A}"
	snapshot, _ := source.create_snapshot(1, "input.odin", text, context.allocator)
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Package, span = {1, 0, 7}},
		{kind = .Identifier, span = {1, 8, 9}},
		{kind = .Identifier, span = {1, 10, 11}},
		{kind = .Colon, span = {1, 11, 12}}, {kind = .Colon, span = {1, 12, 13}},
		{kind = .Pointer, span = {1, 13, 14}}, {kind = .Identifier, span = {1, 14, 15}},
		{kind = .Identifier, span = {1, 16, 17}},
		{kind = .Colon, span = {1, 17, 18}}, {kind = .Colon, span = {1, 18, 19}},
		{kind = .Kw_Struct, span = {1, 19, 25}}, {kind = .Open_Brace, span = {1, 25, 26}},
		{kind = .Identifier, span = {1, 26, 30}}, {kind = .Colon, span = {1, 30, 31}},
		{kind = .Identifier, span = {1, 31, 32}}, {kind = .Close_Brace, span = {1, 32, 33}},
		{kind = .EOF, span = {1, 33, 33}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 33}, tokens = {0, 17}},
		{kind = .Package_Clause, parent = 1, span = {1, 0, 9}, tokens = {0, 2}},
		{kind = .Name, parent = 2, span = {1, 8, 9}, tokens = {1, 2}},
		{kind = .Value_Declaration, parent = 1, span = {1, 10, 15}, tokens = {2, 7}},
		{kind = .Name, parent = 4, span = {1, 10, 11}, tokens = {2, 3}},
		{kind = .Value_Region, parent = 4, span = {1, 13, 15}, tokens = {5, 7}},
		{kind = .Expression_List, parent = 6, span = {1, 13, 15}, tokens = {5, 7}},
		{kind = .Pointer_Type, parent = 7, span = {1, 13, 15}, tokens = {5, 7}},
		{kind = .Operator, parent = 8, span = {1, 13, 14}, tokens = {5, 6}},
		{kind = .Identifier_Expression, parent = 8, span = {1, 14, 15}, tokens = {6, 7}},
		{kind = .Value_Declaration, parent = 1, span = {1, 16, 33}, tokens = {7, 16}},
		{kind = .Name, parent = 11, span = {1, 16, 17}, tokens = {7, 8}},
		{kind = .Value_Region, parent = 11, span = {1, 19, 33}, tokens = {10, 16}},
		{kind = .Expression_List, parent = 13, span = {1, 19, 33}, tokens = {10, 16}},
		{kind = .Struct_Type, parent = 14, span = {1, 19, 33}, tokens = {10, 16}},
		{kind = .Operator, parent = 15, span = {1, 19, 25}, tokens = {10, 11}},
		{kind = .Field_List, parent = 15, span = {1, 25, 33}, tokens = {11, 16}},
		{kind = .Field_Declaration, parent = 17, span = {1, 26, 32}, tokens = {12, 15}},
		{kind = .Name_List, parent = 18, span = {1, 26, 30}, tokens = {12, 13}},
		{kind = .Name, parent = 19, span = {1, 26, 30}, tokens = {12, 13}},
		{kind = .Operator, parent = 18, span = {1, 30, 31}, tokens = {13, 14}},
		{kind = .Identifier_Expression, parent = 18, span = {1, 31, 32}, tokens = {14, 15}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	checker, _ := create_retained_checker(artifact, context.allocator)
	defer destroy_retained_checker(&checker)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	pkg, _ := artifact_scope(artifact, universe, .Package)
	file, _ := artifact_scope(artifact, pkg, .File)
	description := target.windows_amd64()
	testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None)
	alias, _ := artifact_symbol(artifact, "A", pkg, .Constant, 0, false, {1, 10, 11})
	record, _ := artifact_symbol(artifact, "B", pkg, .Constant, 0, false, {1, 16, 17})
	testing.expect_value(t, retained_register_entity_declaration(checker, file, {alias, 1, 4, 0}), Error.None)
	testing.expect_value(t, retained_register_entity_declaration(checker, file, {record, 1, 11, 0}), Error.None)
	files := [?]Retained_Declaration_File{{file = 1, scope = file, tree = tree, snapshot = snapshot}}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 4, snapshot = snapshot,
		description = description, scratch = context.allocator, declaration_files = files[:],
	}
	report: Uncovered_Report
	alias_value, error := retained_resolve_declaration(input, alias, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	record_value, record_error := retained_resolve_declaration(input, record, &report)
	if !testing.expect_value(t, record_error, Error.None) {return}
	pointer, _ := type_info(artifact, alias_value.type)
	testing.expect_value(t, pointer.kind, Type_Kind.Pointer)
	testing.expect_value(t, pointer.elem_a, record_value.type)
	named, _ := type_info(artifact, record_value.type)
	base, _ := type_info(artifact, named.elem_a)
	field, _ := lookup_name(artifact, base.members, "next")
	field_type, _ := symbol_type(artifact, field)
	equal, equal_error := types_equal(artifact, field_type, alias_value.type)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
}

@(test)
retained_type_continuations_are_copied_and_rolled_back :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	checker, _ := create_retained_checker(artifact, context.allocator)
	defer destroy_retained_checker(&checker)
	data := (^Retained_Checker_Data)(checker)
	data.type_path_frames = make([dynamic]Retained_Type_Path_Frame, 0, 2, data.allocator)
	append(&data.type_path_frames, Retained_Type_Path_Frame{kind = .Array_Type, count = 2})
	checkpoint := retained_generic_checkpoint(checker)
	append(&data.type_path_frames, Retained_Type_Path_Frame{kind = .Pointer_Type})
	retained_generic_rollback(checker, checkpoint)
	testing.expect_value(t, len(data.type_path_frames), 1)
	fork, fork_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, fork_error, Error.None) {return}
	defer destroy_artifact(&fork)
	trial, trial_error := retained_generic_trial_checker(checker, fork, context.allocator)
	if !testing.expect_value(t, trial_error, Error.None) {return}
	defer destroy_retained_checker(&trial)
	data.type_path_frames[0].count = 9
	trial_data := (^Retained_Checker_Data)(trial)
	if testing.expect_value(t, len(trial_data.type_path_frames), 1) {
		testing.expect_value(t, trial_data.type_path_frames[0].count, u64(2))
	}
}

@(test)
retained_type_helper_preserves_type_symbol :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input.odin", "#type int", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Hash, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 5}},
		{kind = .Identifier, span = {1, 6, 9}}, {kind = .EOF, span = {1, 9, 9}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 9}, tokens = {0, 4}},
		{kind = .Helper_Type, parent = 1, span = {1, 0, 9}, tokens = {0, 3}},
		{kind = .Operator, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Name, parent = 2, span = {1, 1, 5}, tokens = {1, 2}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 6, 9}, tokens = {2, 3}},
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
	scope, _ := artifact_scope(artifact, 0, .File)
	integer, _ := retained_typed_basic(artifact, .Int)
	symbol, _ := artifact_symbol(artifact, "int", scope, .Type_Name, integer, false, {1, 6, 9})
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	report: Uncovered_Report
	operand, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, operand.mode, Addressing_Mode.Type)
	testing.expect_value(t, operand.type, integer)
	testing.expect_value(t, operand.symbol, symbol)
	testing.expect_value(t, operand.provenance, syntax.Node_Ref{2, {1, 0, 9}})
}

@(test)
retained_constructed_type_declaration_is_nominal :: proc(t: ^testing.T) {
	text := "package main\nA::struct{}"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Package, span = {1, 0, 7}},
		{kind = .Identifier, span = {1, 8, 12}},
		{kind = .Identifier, span = {1, 13, 14}},
		{kind = .Colon, span = {1, 14, 15}}, {kind = .Colon, span = {1, 15, 16}},
		{kind = .Kw_Struct, span = {1, 16, 22}},
		{kind = .Open_Brace, span = {1, 22, 23}}, {kind = .Close_Brace, span = {1, 23, 24}},
		{kind = .EOF, span = {1, 24, 24}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 24}, tokens = {0, 9}},
		{kind = .Package_Clause, parent = 1, span = {1, 0, 12}, tokens = {0, 2}},
		{kind = .Name, parent = 2, span = {1, 8, 12}, tokens = {1, 2}},
		{kind = .Value_Declaration, parent = 1, span = {1, 13, 24}, tokens = {2, 8}},
		{kind = .Name, parent = 4, span = {1, 13, 14}, tokens = {2, 3}},
		{kind = .Value_Region, parent = 4, span = {1, 16, 24}, tokens = {5, 8}},
		{kind = .Expression_List, parent = 6, span = {1, 16, 24}, tokens = {5, 8}},
		{kind = .Struct_Type, parent = 7, span = {1, 16, 24}, tokens = {5, 8}},
		{kind = .Operator, parent = 8, span = {1, 16, 22}, tokens = {5, 6}},
		{kind = .Field_List, parent = 8, span = {1, 22, 24}, tokens = {6, 8}},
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
	description := target.windows_amd64()
	testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None)
	symbol, _ := artifact_symbol(artifact, "A", pkg, .Constant, 0, false, {1, 13, 14})
	testing.expect_value(t, retained_register_entity_declaration(checker, file, {symbol, 1, 4, 0}), Error.None)
	files := [?]Retained_Declaration_File{{file = 1, scope = file, tree = tree, snapshot = snapshot}}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 4, snapshot = snapshot,
		description = description, scratch = context.allocator, declaration_files = files[:],
	}
	report: Uncovered_Report
	operand, error := retained_resolve_declaration(input, symbol, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	testing.expect_value(t, operand.mode, Addressing_Mode.Type)
	testing.expect_value(t, operand.symbol, symbol)
	info, info_error := type_info(artifact, operand.type)
	testing.expect_value(t, info_error, Error.None)
	testing.expect_value(t, info.kind, Type_Kind.Distinct)
	input.node = 8
	anonymous, anonymous_error := retained_resolve_type(input, &report)
	testing.expect_value(t, anonymous_error, Error.None)
	equal, equal_error := types_equal(artifact, operand.type, anonymous)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, !equal)
	repeat, repeat_error := retained_resolve_declaration(input, symbol, &report)
	testing.expect_value(t, repeat_error, Error.None)
	testing.expect_value(t, repeat.type, operand.type)
}

@(test)
retained_decl_type_shape_distinguishes_names_and_aliases :: proc(t: ^testing.T) {
	text := "#type (distinct int)"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Hash, span = {1, 0, 1}, origin = 0},
		{kind = .Identifier, span = {1, 1, 5}, origin = 1},
		{kind = .Open_Paren, span = {1, 6, 7}, origin = 2},
		{kind = .Kw_Distinct, span = {1, 7, 15}, origin = 3},
		{kind = .Identifier, span = {1, 16, 19}, origin = 4},
		{kind = .Close_Paren, span = {1, 19, 20}, origin = 5},
		{kind = .EOF, span = {1, 20, 20}, origin = 6},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 20}, tokens = {0, 7}},
		{kind = .Helper_Type, parent = 1, span = {1, 0, 20}, tokens = {0, 6}},
		{kind = .Operator, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Name, parent = 2, span = {1, 1, 5}, tokens = {1, 2}},
		{kind = .Parenthesized_Expression, parent = 2, span = {1, 6, 20}, tokens = {2, 6}},
		{kind = .Distinct_Type, parent = 5, span = {1, 7, 19}, tokens = {3, 5}},
		{kind = .Operator, parent = 6, span = {1, 7, 15}, tokens = {3, 4}},
		{kind = .Identifier_Expression, parent = 6, span = {1, 16, 19}, tokens = {4, 5}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	distinct_site: syntax.Node_ID
	nested_distinct := make([dynamic]syntax.Node_ID, 0, 0, context.allocator)
	defer delete(nested_distinct)
	base, nominal, error := retained_decl_type_shape(tree, 2, &distinct_site, &nested_distinct)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, base, syntax.Node_ID(8))
	testing.expect_value(t, distinct_site, syntax.Node_ID(6))
	if testing.expect_value(t, len(nested_distinct), 1) {
		testing.expect_value(t, nested_distinct[0], syntax.Node_ID(6))
	}
	testing.expect(t, nominal)
	distinct_site = 0
	resize(&nested_distinct, 0)
	base, nominal, error = retained_decl_type_shape(tree, 8, &distinct_site, &nested_distinct)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, base, syntax.Node_ID(8))
	testing.expect_value(t, distinct_site, syntax.Node_ID(0))
	testing.expect_value(t, len(nested_distinct), 0)
	testing.expect(t, !nominal)
	distinct_site = 6
	_, _, invalid := retained_decl_type_shape(tree, 2, &distinct_site)
	testing.expect_value(t, invalid, Error.Invalid_Value)

	struct_snapshot, struct_source_error := source.create_snapshot(2, "record.odin", "struct {}", context.allocator)
	if !testing.expect_value(t, struct_source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&struct_snapshot)
	struct_tokens := [?]syntax.Token{
		{kind = .Kw_Struct, span = {2, 0, 6}, origin = 0},
		{kind = .Open_Brace, span = {2, 7, 8}, origin = 1},
		{kind = .Close_Brace, span = {2, 8, 9}, origin = 2},
		{kind = .EOF, span = {2, 9, 9}, origin = 3},
	}
	struct_nodes := [?]syntax.Node{
		{kind = .File, span = {2, 0, 9}, tokens = {0, 4}},
		{kind = .Struct_Type, parent = 1, span = {2, 0, 9}, tokens = {0, 3}},
		{kind = .Operator, parent = 2, span = {2, 0, 6}, tokens = {0, 1}},
		{kind = .Field_List, parent = 2, span = {2, 7, 9}, tokens = {1, 3}},
	}
	struct_tree, struct_tree_error := syntax.create_tree(struct_snapshot, struct_tokens[:], struct_nodes[:], context.allocator)
	if !testing.expect_value(t, struct_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&struct_tree)
	base, nominal, error = retained_decl_type_shape(struct_tree, 2)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, base, syntax.Node_ID(2))
	testing.expect(t, nominal)
}

@(test)
retained_decl_type_shape_does_not_unwrap_nested_distinct :: proc(t: ^testing.T) {
	text := "^distinct int"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Pointer, span = {1, 0, 1}, origin = 0},
		{kind = .Kw_Distinct, span = {1, 1, 9}, origin = 1},
		{kind = .Identifier, span = {1, 10, 13}, origin = 2},
		{kind = .EOF, span = {1, 13, 13}, origin = 3},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 13}, tokens = {0, 4}},
		{kind = .Pointer_Type, parent = 1, span = {1, 0, 13}, tokens = {0, 3}},
		{kind = .Operator, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Distinct_Type, parent = 2, span = {1, 1, 13}, tokens = {1, 3}},
		{kind = .Operator, parent = 4, span = {1, 1, 9}, tokens = {1, 2}},
		{kind = .Identifier_Expression, parent = 4, span = {1, 10, 13}, tokens = {2, 3}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	base, nominal, shape_error := retained_decl_type_shape(tree, 2)
	testing.expect_value(t, shape_error, Error.None)
	testing.expect_value(t, base, syntax.Node_ID(2))
	testing.expect(t, !nominal)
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
	_, resolve_error := retained_resolve_type(input, &report)
	testing.expect_value(t, resolve_error, Error.Uncovered_Construct)
	testing.expect_value(t, report.node_first[int(syntax.Kind.Distinct_Type)], source.Span{1, 1, 13})
}

@(test)
retained_decl_type_allowed_rejects_forbidden_bases :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := retained_typed_basic(artifact, .Int)
	dynamic_type, _ := retained_typed_basic(artifact, .Any)
	typeid_type, _ := retained_typed_basic(artifact, .Typeid)
	distinct_dynamic, _ := artifact_distinct(artifact, dynamic_type)
	for example in ([?]struct {id: Type_ID, allowed: bool}{
		{integer, true},
		{dynamic_type, false},
		{typeid_type, false},
		{distinct_dynamic, false},
	}) {
		allowed, error := retained_decl_type_allowed(artifact, example.id)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, allowed, example.allowed)
	}

	// Reference: m3decl_forbidden_alias_any and m3decl_forbidden_alias_typeid.
	@(test)
	retained_forbidden_type_alias_reports_and_fails_closed :: proc(t: ^testing.T) {
		for example in ([?]struct {text, message: string}{
			{"package p\nA::any", "'any' cannot be aliased"},
			{"package p\nA::typeid", "'typeid' cannot be aliased"},
		}) {
			text := example.text
			end := u64(len(text))
			snapshot, _ := source.create_snapshot(1, "input.odin", text, context.allocator)
			defer source.destroy_snapshot(&snapshot)
			tokens := [?]syntax.Token{
				{kind = .Kw_Package, span = {1, 0, 7}},
				{kind = .Identifier, span = {1, 8, 9}},
				{kind = .Identifier, span = {1, 10, 11}},
				{kind = .Colon, span = {1, 11, 12}},
				{kind = .Colon, span = {1, 12, 13}},
				{kind = .Identifier, span = {1, 13, end}},
				{kind = .EOF, span = {1, end, end}},
			}
			nodes := [?]syntax.Node{
				{kind = .File, span = {1, 0, end}, tokens = {0, 7}},
				{kind = .Package_Clause, parent = 1, span = {1, 0, 9}, tokens = {0, 2}},
				{kind = .Name, parent = 2, span = {1, 8, 9}, tokens = {1, 2}},
				{kind = .Value_Declaration, parent = 1, span = {1, 10, end}, tokens = {2, 6}},
				{kind = .Name, parent = 4, span = {1, 10, 11}, tokens = {2, 3}},
				{kind = .Value_Region, parent = 4, span = {1, 13, end}, tokens = {5, 6}},
				{kind = .Expression_List, parent = 6, span = {1, 13, end}, tokens = {5, 6}},
				{kind = .Identifier_Expression, parent = 7, span = {1, 13, end}, tokens = {5, 6}},
			}
			tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
			if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
			defer syntax.destroy_tree(&tree)
			artifact, _ := create_artifact(context.allocator)
			defer destroy_artifact(&artifact)
			checker, _ := create_retained_checker(artifact, context.allocator)
			defer destroy_retained_checker(&checker)
			universe, _ := artifact_scope(artifact, 0, .Universe)
			pkg, _ := artifact_scope(artifact, universe, .Package)
			file, _ := artifact_scope(artifact, pkg, .File)
			description := target.windows_amd64()
			testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None)
			symbol, _ := artifact_symbol(artifact, "A", pkg, .Constant, 0, false, {1, 10, 11})
			testing.expect_value(t, retained_register_entity_declaration(checker, file, {symbol, 1, 4, 0}), Error.None)
			files := [?]Retained_Declaration_File{{file = 1, scope = file, tree = tree, snapshot = snapshot}}
			input := Retained_Check_Input{
				checker = checker, tree = tree, scope = file, node = 4, snapshot = snapshot,
				description = description, scratch = context.allocator, declaration_files = files[:],
			}
			report: Uncovered_Report
			_, no_sink_error := retained_resolve_declaration(input, symbol, &report)
			testing.expect_value(t, no_sink_error, Error.Uncovered_Construct)
			messages: [1]diagnostic.Message
			diagnostic_text: [128]u8
			sink := Retained_Diagnostic_Sink{messages = messages[:], text = diagnostic_text[:]}
			input.diagnostics = &sink
			report = {}
			value, error := retained_resolve_declaration(input, symbol, &report)
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, example.message)
				testing.expect_value(t, messages[0].primary, source.Span{1, 13, end})
			}
		}
	}
}
