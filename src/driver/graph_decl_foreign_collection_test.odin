package driver

import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_foreign_import_collection_preserves_visibility_and_uncovered :: proc(t: ^testing.T) {
	for example in ([?]struct{text: string, count: int, exported: bool, kind: syntax.Kind}{
		{"package p\nforeign import libc \"system:c\"\n", 1, false, .Region},
		{"package p\n@(export) foreign import libc \"system:c\"\n", 1, true, .Attributed_Declaration},
		{"package p\n@export foreign import libc \"system:c\"\n", 1, true, .Attributed_Declaration},
		{"package p\n@(unknown, export = missing) foreign import libc \"system:c\"\n", 1, true, .Attributed_Declaration},
		{"package p\nforeign import \"system:c\"\n", 0, false, .Region},
	}) {
		bundle := check_text("foreign.odin", example.text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
		defer semantic.destroy_artifact(&artifact)
		pkg, _ := semantic.artifact_scope(artifact, 0, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		other, _ := semantic.artifact_scope(artifact, pkg, .File)
		declarations: [1]semantic.Collected_Declaration
		result, error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if !testing.expect_value(t, error, semantic.Error.None) {return}
		testing.expect_value(t, result.count, example.count)
		testing.expect_value(t, result.uncovered, 1)
		testing.expect_value(t, result.first_kind, example.kind)
		symbol, lookup_error := semantic.lookup_name(artifact, file, "libc")
		if example.count == 0 {
			testing.expect_value(t, lookup_error, semantic.Error.Unresolved)
			continue
		}
		testing.expect_value(t, lookup_error, semantic.Error.None)
		testing.expect_value(t, symbol, declarations[0].symbol)
		kind, kind_error := semantic.symbol_kind(artifact, symbol)
		testing.expect_value(t, kind_error, semantic.Error.None)
		testing.expect_value(t, kind, semantic.Symbol_Kind.Library_Name)
		foreign_decl, foreign_error := syntax.node(tree, declarations[0].declaration)
		testing.expect_value(t, foreign_error, syntax.Error.None)
		testing.expect_value(t, foreign_decl.kind, syntax.Kind.Foreign_Import_Declaration)
		other_symbol, other_error := semantic.lookup_name(artifact, other, "libc")
		if example.exported {
			testing.expect_value(t, other_error, semantic.Error.None)
			testing.expect_value(t, other_symbol, symbol)
		} else {
			testing.expect_value(t, other_error, semantic.Error.Unresolved)
		}
	}
}

// Reference: m3decl_foreign_block_bindings.
@(test)
retained_foreign_block_collects_direct_bindings_but_remains_uncovered :: proc(t: ^testing.T) {
	text := "package p\nforeign lib { x, y: int; ext :: proc() --- }\n"
	bundle := check_text("foreign_block.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
	pkg, _ := semantic.artifact_scope(artifact, 0, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	other, _ := semantic.artifact_scope(artifact, pkg, .File)
	short: [2]semantic.Collected_Declaration
	short_result, short_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, short[:])
	testing.expect_value(t, short_error, semantic.Error.Exhausted)
	testing.expect_value(t, short_result.count, 0)
	_, short_lookup_error := semantic.lookup_name(artifact, file, "x")
	testing.expect_value(t, short_lookup_error, semantic.Error.Unresolved)
	declarations: [3]semantic.Collected_Declaration
	result, error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
	if !testing.expect_value(t, error, semantic.Error.None) ||
	   !testing.expect_value(t, result.count, 3) {return}
	testing.expect_value(t, result.uncovered, 1)
	testing.expect_value(t, result.first_kind, syntax.Kind.Region)
	for expected, i in ([?]struct {name: string, kind: semantic.Symbol_Kind, ordinal: int}{
		{"x", .Variable, 0}, {"y", .Variable, 1}, {"ext", .Procedure, 0},
	}) {
		symbol, lookup_error := semantic.lookup_name(artifact, other, expected.name)
		testing.expect_value(t, lookup_error, semantic.Error.None)
		testing.expect_value(t, symbol, declarations[i].symbol)
		kind, kind_error := semantic.symbol_kind(artifact, symbol)
		testing.expect_value(t, kind_error, semantic.Error.None)
		testing.expect_value(t, kind, expected.kind)
		testing.expect_value(t, declarations[i].value_index, expected.ordinal)
		decl_node, node_error := syntax.node(tree, declarations[i].declaration)
		testing.expect_value(t, node_error, syntax.Error.None)
		testing.expect_value(t, decl_node.kind, syntax.Kind.Foreign_Value_Declaration)
	}
	if !testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[2]), semantic.Error.None) {return}
	files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = declarations[2].declaration,
		snapshot = bundle.snapshot, declaration_files = files[:], scratch = context.allocator,
	}
	report: semantic.Uncovered_Report
	_, resolve_error := semantic.retained_resolve_declaration(input, declarations[2].symbol, &report)
	testing.expect_value(t, resolve_error, semantic.Error.Uncovered_Construct)
}

@(test)
retained_foreign_block_collects_supported_content_but_remains_uncovered :: proc(t: ^testing.T) {
	text := "package p\nforeign lib { x: int; when true { y: int } }\n"
	bundle := check_text("foreign_when.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	pkg, _ := semantic.artifact_scope(artifact, 0, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	declarations: [2]semantic.Collected_Declaration
	result, error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
	testing.expect_value(t, error, semantic.Error.None)
	testing.expect_value(t, result.count, 1)
	testing.expect_value(t, result.uncovered, 2)
	testing.expect_value(t, result.uncovered_kinds[int(syntax.Kind.When_Statement)], u64(1))
	_, lookup_error := semantic.lookup_name(artifact, file, "x")
	testing.expect_value(t, lookup_error, semantic.Error.None)
	_, conditional_error := semantic.lookup_name(artifact, file, "y")
	testing.expect_value(t, conditional_error, semantic.Error.Unresolved)
}

@(test)
retained_when_collects_only_active_foreign_imports :: proc(t: ^testing.T) {
	for example in ([?]struct{text, name: string, count: int, error: semantic.Error}{
		{"package p\nwhen 1 == 1 { foreign import libc \"system:c\" }\n", "libc", 1, .Uncovered_Construct},
		{"package p\nwhen 1 == 0 { foreign import libc \"system:c\" }\n", "libc", 0, .None},
		{"package p\nwhen 1 == 1 { foreign lib { x: int } }\n", "x", 1, .Uncovered_Construct},
		{"package p\nwhen 1 == 0 { foreign lib { x: int } }\n", "x", 0, .None},
	}) {
		bundle := check_text("when_foreign.odin", example.text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		declarations: [1]semantic.Collected_Declaration
		collected, collect_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if !testing.expect_value(t, collect_error, semantic.Error.None) ||
		   !testing.expect_value(t, collected.first_kind, syntax.Kind.When_Statement) {return}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = collected.first.id,
			snapshot = bundle.snapshot, description = default_check_description(), scratch = context.allocator,
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		}
		report: semantic.Uncovered_Report
		count, error := semantic.retained_collect_when(input, declarations[:], &report)
		testing.expect_value(t, error, example.error)
		testing.expect_value(t, count, example.count)
		testing.expect_value(t, report.node_total, u64(example.count))
		_, lookup_error := semantic.lookup_name(artifact, file, example.name)
		testing.expect_value(t, lookup_error, semantic.Error.None if example.count == 1 else semantic.Error.Unresolved)
	}
}
