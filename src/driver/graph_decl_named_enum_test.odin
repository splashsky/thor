package driver

import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3decl_named_enum_forward.
@(test)
retained_declarations_resolve_forward_named_enums :: proc(t: ^testing.T) {
	text := "package p\nfirst :: E.One\nE :: enum u8 {Zero, One = 7, Next}\nF :: enum u8 {Zero, One = 7, Next}\nagain :: E.Next\ninvalid :: enum u8 {A, A}\n"
	bundle := check_text("enum.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
	defer semantic.destroy_retained_checker(&checker)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	scope, _ := semantic.artifact_scope(artifact, pkg, .File)
	declarations: [5]semantic.Collected_Declaration
	collected, collection_error := semantic.collect_file_declarations(artifact, pkg, scope, bundle.snapshot, tree, declarations[:])
	if !testing.expect_value(t, collection_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 5) {return}
	for declaration in declarations {
		if !testing.expect_value(t, semantic.retained_register_declaration(checker, scope, declaration), semantic.Error.None) {return}
	}

	@(test)
	retained_named_enum_retry_uses_the_declarations_file :: proc(t: ^testing.T) {
		first := check_text("a.odin", "package p\nE :: enum u8 {A = N}\nx :: E.A\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&first)
		second := check_text("b.odin", "package p\nN :: 7\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 2, keep_parsed = true)
		defer check_free(&second)
		bundles := [?]^Check_Bundle{&first, &second}
		trees: [2]syntax.Tree
		defer for &tree in trees {syntax.destroy_tree(&tree)}
		for bundle, i in bundles {
			if !testing.expect(t, bundle.front_parsed != nil) {return}
			nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
			error: syntax.Error
			trees[i], error = syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
			if !testing.expect_value(t, error, syntax.Error.None) {return}
		}
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
		defer semantic.destroy_artifact(&artifact)
		checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
		defer semantic.destroy_retained_checker(&checker)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		scopes: [2]semantic.Scope_ID
		for &scope in scopes {scope, _ = semantic.artifact_scope(artifact, pkg, .File)}
		first_declarations: [2]semantic.Collected_Declaration
		first_result, first_error := semantic.collect_file_declarations(artifact, pkg, scopes[0], first.snapshot, trees[0], first_declarations[:])
		if !testing.expect_value(t, first_error, semantic.Error.None) || !testing.expect_value(t, first_result.count, 2) {return}
		second_declarations: [1]semantic.Collected_Declaration
		second_result, second_error := semantic.collect_file_declarations(artifact, pkg, scopes[1], second.snapshot, trees[1], second_declarations[:])
		if !testing.expect_value(t, second_error, semantic.Error.None) || !testing.expect_value(t, second_result.count, 1) {return}
		for declaration in first_declarations {
			testing.expect_value(t, semantic.retained_register_declaration(checker, scopes[0], declaration), semantic.Error.None)
		}
		files := [?]semantic.Retained_Declaration_File{
			{file = 1, scope = scopes[0], snapshot = first.snapshot, tree = trees[0],
			 number_reader = {user_data = &first, decode = graph_decode_number_literal},
			 text_reader = {user_data = &first, decode = graph_decode_text_literal}},
			{file = 2, scope = scopes[1], snapshot = second.snapshot, tree = trees[1],
			 number_reader = {user_data = &second, decode = graph_decode_number_literal},
			 text_reader = {user_data = &second, decode = graph_decode_text_literal}},
		}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = trees[0], scope = scopes[0], node = 1, snapshot = first.snapshot,
			description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
		}
		report: semantic.Uncovered_Report
		_, unregistered := semantic.retained_resolve_declaration(input, first_declarations[0].symbol, &report)
		testing.expect_value(t, unregistered, semantic.Error.Uncovered_Construct)
		before, before_error := semantic.symbol_type(artifact, first_declarations[0].symbol)
		testing.expect_value(t, before_error, semantic.Error.None)
		testing.expect_value(t, before, semantic.Type_ID(0))
		testing.expect_value(t, semantic.retained_register_declaration(checker, scopes[1], second_declarations[0]), semantic.Error.None)
		value, value_error := semantic.retained_resolve_declaration(input, first_declarations[1].symbol, &report)
		if !testing.expect_value(t, value_error, semantic.Error.None) {return}
		named, named_error := semantic.retained_resolve_declaration(input, first_declarations[0].symbol, &report)
		testing.expect_value(t, named_error, semantic.Error.None)
		testing.expect_value(t, value.type, named.type)
		buffer: [32]u8
		formatted, format_error := semantic.retained_exact_format(checker, value.exact, 36, buffer[:], context.allocator)
		testing.expect_value(t, format_error, semantic.Error.None)
		testing.expect_value(t, formatted, "7")
	}
	files := [?]semantic.Retained_Declaration_File{{
		file = 1, scope = scope, snapshot = bundle.snapshot, tree = tree,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
	}}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 1, snapshot = bundle.snapshot,
		description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
	}
	report: semantic.Uncovered_Report
	first, first_error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
	if !testing.expect_value(t, first_error, semantic.Error.None) {return}
	named, enum_error := semantic.retained_resolve_declaration(input, declarations[1].symbol, &report)
	if !testing.expect_value(t, enum_error, semantic.Error.None) {return}
	testing.expect_value(t, named.mode, semantic.Addressing_Mode.Type)
	testing.expect_value(t, first.mode, semantic.Addressing_Mode.Constant)
	testing.expect_value(t, first.type, named.type)
	kind, kind_error := semantic.symbol_kind(artifact, declarations[1].symbol)
	testing.expect_value(t, kind_error, semantic.Error.None)
	testing.expect_value(t, kind, semantic.Symbol_Kind.Type_Name)
	testing.expect_value(t, semantic.retained_register_declaration(checker, scope, declarations[1]), semantic.Error.None)
	buffer: [32]u8
	formatted, format_error := semantic.retained_exact_format(checker, first.exact, 36, buffer[:], context.allocator)
	testing.expect_value(t, format_error, semantic.Error.None)
	testing.expect_value(t, formatted, "7")
	other, other_error := semantic.retained_resolve_declaration(input, declarations[2].symbol, &report)
	if !testing.expect_value(t, other_error, semantic.Error.None) {return}
	equal, equality_error := semantic.types_equal(artifact, named.type, other.type)
	testing.expect_value(t, equality_error, semantic.Error.None)
	testing.expect_value(t, equal, false)
	again, again_error := semantic.retained_resolve_declaration(input, declarations[3].symbol, &report)
	testing.expect_value(t, again_error, semantic.Error.None)
	testing.expect_value(t, again.type, named.type)
	formatted, format_error = semantic.retained_exact_format(checker, again.exact, 36, buffer[:], context.allocator)
	testing.expect_value(t, format_error, semantic.Error.None)
	testing.expect_value(t, formatted, "8")
	for _ in 0..<2 {
		_, invalid_error := semantic.retained_resolve_declaration(input, declarations[4].symbol, &report)
		testing.expect_value(t, invalid_error, semantic.Error.Uncovered_Construct)
		invalid_type, type_error := semantic.symbol_type(artifact, declarations[4].symbol)
		testing.expect_value(t, type_error, semantic.Error.None)
		testing.expect_value(t, invalid_type, semantic.Type_ID(0))
		invalid_kind, invalid_kind_error := semantic.symbol_kind(artifact, declarations[4].symbol)
		testing.expect_value(t, invalid_kind_error, semantic.Error.None)
		testing.expect_value(t, invalid_kind, semantic.Symbol_Kind.Constant)
	}
}
