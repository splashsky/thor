package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
graph_collection_records_file_declarations_and_redeclarations :: proc(t: ^testing.T) {
	first := check_text("a.odin", "package p\nx, y :: 1, 2\nv: int\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&first)
	second := check_text("b.odin", "package p\nx: int : 2\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 2, keep_parsed = true)
	defer check_free(&second)
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	files: [2]semantic.Scope_ID
	files[0], _ = semantic.artifact_scope(artifact, pkg, .File)
	files[1], _ = semantic.artifact_scope(artifact, pkg, .File)
	bundles := [?]^Check_Bundle{&first, &second}
	collected: [4]semantic.Collected_Declaration
	at := 0
	for bundle, i in bundles {
		if !testing.expect(t, bundle.front_parsed != nil) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		reader := semantic.Text_Literal_Reader{user_data = bundle, decode = graph_decode_text_literal}
		result, error := semantic.collect_file_declarations(artifact, pkg, files[i], bundle.snapshot, tree, collected[at:], reader)
		syntax.destroy_tree(&tree)
		testing.expect_value(t, error, semantic.Error.None)
		testing.expect_value(t, result.uncovered, 0)
		at += result.count
	}
	if !testing.expect_value(t, at, 4) {return}
	testing.expect_value(t, collected[0].value_index, 0)
	testing.expect_value(t, collected[1].value_index, 1)
	constant, _ := semantic.lookup_name(artifact, files[0], "x")
	variable, _ := semantic.lookup_name(artifact, files[0], "v")
	constant_kind, _ := semantic.symbol_kind(artifact, constant)
	variable_kind, _ := semantic.symbol_kind(artifact, variable)
	testing.expect_value(t, constant_kind, semantic.Symbol_Kind.Constant)
	testing.expect_value(t, variable_kind, semantic.Symbol_Kind.Variable)
	messages: [2]diagnostic.Message
	labels: [2]diagnostic.Label
	text: [128]u8
	count, check_error := semantic.validate_names(artifact, messages[:], labels[:], text[:])
	testing.expect_value(t, check_error, semantic.Error.None)
	if testing.expect_value(t, count, 1) {
		testing.expect_value(t, messages[0].message, "Redeclaration of 'x' in this scope")
		testing.expect_value(t, messages[0].primary.file, second.package_span.file)
	}
}

@(test)
graph_collection_reports_uncovered_file_items :: proc(t: ^testing.T) {
	bundle := check_text("input.odin", "package p\n@(private=\"file\") hidden :: 1\n@() empty :: 0\nwhen true { branch :: 2 }\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	pkg, _ := semantic.artifact_scope(artifact, 0, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	collected: [4]semantic.Collected_Declaration
	result, error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, collected[:])
	testing.expect_value(t, error, semantic.Error.None)
	testing.expect_value(t, result.count, 0)
	testing.expect_value(t, result.uncovered, 3)
	testing.expect_value(t, result.first_kind, syntax.Kind.Attributed_Declaration)
	testing.expect(t, result.first.id != 0)
}

@(test)
graph_collection_records_package_private_names :: proc(t: ^testing.T) {
	bundle := check_text("input.odin", "package p\n@(private) secret :: 42\n@private other :: 0\nplain :: 1\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	pkg, _ := semantic.artifact_scope(artifact, 0, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	collected: [3]semantic.Collected_Declaration
	result, error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, collected[:])
	testing.expect_value(t, error, semantic.Error.None)
	testing.expect_value(t, result.uncovered, 0)
	if !testing.expect_value(t, result.count, 3) {return}
	secret, exported, secret_error := semantic.lookup_package_member(artifact, pkg, "secret")
	testing.expect_value(t, secret_error, semantic.Error.None)
	testing.expect_value(t, secret, collected[0].symbol)
	testing.expect_value(t, exported, false)
	visible, lookup_error := semantic.lookup_name(artifact, file, "secret")
	testing.expect_value(t, lookup_error, semantic.Error.None)
	testing.expect_value(t, visible, secret)
	_, other_exported, other_error := semantic.lookup_package_member(artifact, pkg, "other")
	testing.expect_value(t, other_error, semantic.Error.None)
	testing.expect_value(t, other_exported, false)
	_, plain_exported, plain_error := semantic.lookup_package_member(artifact, pkg, "plain")
	testing.expect_value(t, plain_error, semantic.Error.None)
	testing.expect_value(t, plain_exported, true)
}

@(test)
graph_collection_records_file_private_names :: proc(t: ^testing.T) {
	first := check_text("a.odin", "package p\n@(private=\"fi\\x6ce\") secret :: 42\n@(private=\"package\") shared :: 1\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&first)
	second := check_text("b.odin", "package p\nsecret :: 7\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 2, keep_parsed = true)
	defer check_free(&second)
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	pkg, _ := semantic.artifact_scope(artifact, 0, .Package)
	files: [2]semantic.Scope_ID
	files[0], _ = semantic.artifact_scope(artifact, pkg, .File)
	files[1], _ = semantic.artifact_scope(artifact, pkg, .File)
	bundles := [?]^Check_Bundle{&first, &second}
	collected: [3]semantic.Collected_Declaration
	at := 0
	for bundle, i in bundles {
		if !testing.expect(t, bundle.front_parsed != nil) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		reader := semantic.Text_Literal_Reader{user_data = bundle, decode = graph_decode_text_literal}
		result, error := semantic.collect_file_declarations(artifact, pkg, files[i], bundle.snapshot, tree, collected[at:], reader)
		syntax.destroy_tree(&tree)
		testing.expect_value(t, error, semantic.Error.None)
		testing.expect_value(t, result.uncovered, 0)
		at += result.count
	}
	if !testing.expect_value(t, at, 3) {return}
	local, local_error := semantic.lookup_name(artifact, files[0], "secret")
	other, other_error := semantic.lookup_name(artifact, files[1], "secret")
	testing.expect_value(t, local_error, semantic.Error.None)
	testing.expect_value(t, other_error, semantic.Error.None)
	testing.expect_value(t, local, collected[0].symbol)
	testing.expect_value(t, other, collected[2].symbol)
	shared, exported, shared_error := semantic.lookup_package_member(artifact, pkg, "shared")
	testing.expect_value(t, shared_error, semantic.Error.None)
	testing.expect_value(t, shared, collected[1].symbol)
	testing.expect_value(t, exported, false)
	messages: [2]diagnostic.Message
	labels: [2]diagnostic.Label
	text: [128]u8
	count, check_error := semantic.validate_names(artifact, messages[:], labels[:], text[:])
	testing.expect_value(t, check_error, semantic.Error.None)
	testing.expect_value(t, count, 0)
}

@(test)
graph_collection_leaves_unrecognized_private_values_uncovered :: proc(t: ^testing.T) {
	bundle := check_text("input.odin", "package p\n@(private=\"longer-than-seven\") a :: 1\n@(private=1) b :: 2\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, keep_parsed = true)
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
	reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
	collected: [2]semantic.Collected_Declaration
	result, error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, collected[:], reader)
	testing.expect_value(t, error, semantic.Error.None)
	testing.expect_value(t, result.count, 0)
	testing.expect_value(t, result.uncovered, 2)
}

@(test)
graph_collection_capacity_failure_keeps_its_prefix :: proc(t: ^testing.T) {
	bundle := check_text("input.odin", "package p\na, b :: 1, 2\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	pkg, _ := semantic.artifact_scope(artifact, 0, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	collected: [1]semantic.Collected_Declaration
	result, error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, collected[:])
	testing.expect_value(t, error, semantic.Error.Exhausted)
	testing.expect_value(t, result.count, 1)
	found, lookup_error := semantic.lookup_name(artifact, file, "a")
	testing.expect_value(t, lookup_error, semantic.Error.None)
	testing.expect_value(t, found, collected[0].symbol)
	_, lookup_error = semantic.lookup_name(artifact, file, "b")
	testing.expect_value(t, lookup_error, semantic.Error.Unresolved)
}
