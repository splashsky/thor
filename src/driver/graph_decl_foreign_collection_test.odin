package driver

import "../semantic"
import "../source"
import "../syntax"
import "../platform"
import "core:testing"

@(test)
retained_pending_foreign_import_records_each_binding :: proc(t: ^testing.T) {
	text := "package p\nforeign import a \"system:a\"\n@(export) foreign import b {\"system:b\"}\nforeign import {\"system:c\"}\n"
	bundle := check_text("foreign.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
	declarations: [3]semantic.Collected_Declaration
	imports: [2]semantic.Retained_Pending_Foreign_Import
	pending := semantic.Retained_Pending_Foreign{imports = imports[:]}
	result, error := semantic.collect_retained_pending_file_foreign_declarations(
		artifact, pkg, file, bundle.snapshot, tree, declarations[:], &pending,
	)
	if !testing.expect(t, error == .None && result.count == 2 && result.binding_uncovered == 1) {return}
	testing.expect_value(t, result.uncovered, 1)
	testing.expect_value(t, pending.import_count, 2)
	for entry, i in imports {
		testing.expect_value(t, entry.scope, file)
		testing.expect_value(t, entry.declaration, declarations[i])
		node, node_error := syntax.node(tree, entry.item.id)
		testing.expect(t, node_error == .None && node.span == entry.item.span)
	}
	other, _ := semantic.artifact_scope(artifact, pkg, .File)
	_, unexported_error := semantic.lookup_name(artifact, other, "a")
	exported, exported_error := semantic.lookup_name(artifact, other, "b")
	testing.expect_value(t, unexported_error, semantic.Error.Unresolved)
	testing.expect(t, exported_error == .None && exported == declarations[1].symbol)
	short_artifact, short_artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, short_artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&short_artifact)
	short_pkg, _ := semantic.artifact_scope(short_artifact, 0, .Package)
	short_file, _ := semantic.artifact_scope(short_artifact, short_pkg, .File)
	short_pending := semantic.Retained_Pending_Foreign{imports = imports[:1]}
	short, short_error := semantic.collect_retained_pending_file_foreign_declarations(
		short_artifact, short_pkg, short_file, bundle.snapshot, tree, declarations[:], &short_pending,
	)
	testing.expect(t, short_error == .Exhausted && short.count == 1 && short_pending.import_count == 1)
	_, unbound_error := semantic.lookup_name(short_artifact, short_file, "b")
	testing.expect_value(t, unbound_error, semantic.Error.Unresolved)
}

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

@(test)
retained_implicit_foreign_import_requires_resolved_path :: proc(t: ^testing.T) {
	text := "package p\nforeign import \"system:actual_name.lib\"\n"
	bundle := check_text("foreign.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	declaration := syntax.Node_ID(0)
	for node, i in nodes {
		if node.kind == .Foreign_Import_Declaration {declaration = syntax.Node_ID(i + 1)}
	}
	if !testing.expect(t, declaration != 0) {return}
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
	defer semantic.destroy_retained_checker(&checker)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	declarations: [1]semantic.Collected_Declaration
	without, without_error := semantic.collect_retained_pending_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
	testing.expect(t, without_error == .None && without.count == 0 && without.binding_uncovered == 1)
	paths := [?]semantic.Retained_Foreign_Import_Path{{file = 1, declaration = declaration, path = "system:actual_name.lib"}}
	invalid, invalid_error := semantic.collect_retained_pending_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:], {}, paths[:])
	testing.expect(t, invalid_error == .None && invalid.count == 0 && invalid.binding_uncovered == 1)
	paths[0].path = "actual_name.lib"
	duplicates := [?]semantic.Retained_Foreign_Import_Path{paths[0], paths[0]}
	duplicate, duplicate_error := semantic.collect_retained_pending_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:], {}, duplicates[:])
	testing.expect(t, duplicate_error == .Invalid_Value && duplicate.count == 0)
	wrong_file := [?]semantic.Retained_Foreign_Import_Path{{file = 2, declaration = declaration, path = "actual_name.lib"}}
	missing, missing_error := semantic.collect_retained_pending_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:], {}, wrong_file[:])
	testing.expect(t, missing_error == .None && missing.count == 0 && missing.binding_uncovered == 1)
	with, with_error := semantic.collect_retained_pending_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:], {}, paths[:])
	if !testing.expect(t, with_error == .None && with.count == 1 && with.binding_uncovered == 0) {return}
	symbol, lookup_error := semantic.lookup_name(artifact, file, "actual_name")
	testing.expect(t, lookup_error == .None && symbol == declarations[0].symbol)
	_, raw_error := semantic.lookup_name(artifact, file, "system:actual_name")
	testing.expect_value(t, raw_error, semantic.Error.Unresolved)
	span, span_error := semantic.symbol_span(artifact, symbol)
	testing.expect(t, span_error == .None && text[int(span.start):int(span.end)] == "foreign")
	files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 1, snapshot = bundle.snapshot,
		description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
		foreign_import_paths = paths[:],
	}
	complete, complete_error := semantic.retained_package_bindings_enumerated(input)
	testing.expect(t, complete_error == .None && complete)
	input.foreign_import_paths = nil
	complete, complete_error = semantic.retained_package_bindings_enumerated(input)
	testing.expect(t, complete_error == .None && !complete)
}

@(test)
graph_foreign_paths_resolve_per_declaration_and_target :: proc(t: ^testing.T) {
	text := "package p\nforeign import \"system:a.lib\"\nforeign import {\"system:skip.lib\"}\nforeign import \"dir/b.lib\"\nforeign import \"extra:dir/c.lib\"\nforeign import \"system:d\\x5fe.lib\"\nforeign import named \"system:explicit.lib\"\nforeign import deprecated \"core:runtime/old.lib\"\n"
	bundle := check_text("foreign.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	graph := graph_create(graph_test_fs(), context.allocator)
	graph.packages = make([]Graph_Package, 1)
	graph.packages[0] = {path = "/project", name = "p"}
	graph.package_count = 1
	graph.files = make([]Graph_File, 1)
	graph.files[0] = {unit = bundle, package_index = 0}
	graph.file_count = 1
	graph.collections = make([]Search_Collection, 1)
	graph.collections[0] = {name = "extra", dir = "/libraries"}
	graph.collection_count = 1
	defer graph_free(&graph)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	paths: [8]semantic.Retained_Foreign_Import_Path
	count, error := graph_resolve_foreign_paths(&graph, 0, tree, default_check_description(), paths[:])
	if !testing.expect_value(t, error, semantic.Error.None) || !testing.expect_value(t, count, 5) {return}
	for expected, i in ([?]string{"a.lib", "/project/dir/b.lib", "/libraries/dir/c.lib", "d_e.lib", "explicit.lib"}) {
		testing.expect_value(t, paths[i].path, expected)
		testing.expect_value(t, paths[i].file, source.File_ID(1))
		node, node_error := syntax.node(tree, paths[i].declaration)
		testing.expect(t, node_error == .None && node.kind == .Foreign_Import_Declaration)
	}
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	pkg, _ := semantic.artifact_scope(artifact, 0, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	declarations: [8]semantic.Collected_Declaration
	collected, collect_error := semantic.collect_retained_pending_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:], {}, paths[:count])
	testing.expect(t, collect_error == .None && collected.count == 6 && collected.binding_uncovered == 1)
	for name in ([?]string{"a", "b", "c", "d_e", "named", "deprecated"}) {
		_, lookup_error := semantic.lookup_name(artifact, file, name)
		testing.expect_value(t, lookup_error, semantic.Error.None)
	}
	_, skipped_error := semantic.lookup_name(artifact, file, "skip")
	testing.expect_value(t, skipped_error, semantic.Error.Unresolved)
	graph.fs.canonicalize = graph_foreign_test_canonical
	count, error = graph_resolve_foreign_paths(&graph, 0, tree, default_check_description(), paths[:])
	testing.expect(t, error == .None && count == 4)
	if count == 4 {
		testing.expect_value(t, paths[0].path, "a.lib")
		testing.expect_value(t, paths[1].path, "/libraries/dir/c.lib")
		testing.expect_value(t, paths[2].path, "d_e.lib")
		testing.expect_value(t, paths[3].path, "explicit.lib")
	}
	unknown_target := default_check_description()
	unknown_target.architecture = "wasm32"
	count, error = graph_resolve_foreign_paths(&graph, 0, tree, unknown_target, paths[:])
	testing.expect(t, error == .None && count == 0)
}

@(private="package")
graph_foreign_test_canonical :: proc(path: string, out: []u8) -> (int, platform.File_Error) {
	if path == "/project/dir/b.lib" {return 0, .Invalid_Path}
	return graph_test_canonical(path, out)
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
