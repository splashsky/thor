package driver

import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_foreign_collection_keeps_supported_neighbors :: proc(t: ^testing.T) {
	text := "package p\nforeign {\n@(link_name=\"x\") first :: proc() ---\n@(private=unknown) blocked :: proc() ---\nlater: i32\n}\nafter :: 3\n"
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil && bundle.complete && !bundle.has_errors) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	declarations: [8]semantic.Collected_Declaration
	result, error := semantic.collect_retained_pending_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
	testing.expect_value(t, error, semantic.Error.None)
	testing.expect_value(t, result.count, 3)
	testing.expect_value(t, result.uncovered, 2)
	testing.expect_value(t, result.uncovered_kinds[int(syntax.Kind.Attributed_Declaration)], u64(1))
	for name in ([?]string{"first", "later", "after"}) {
		symbol, lookup_error := semantic.lookup_name(artifact, file, name)
		testing.expect_value(t, lookup_error, semantic.Error.None)
		testing.expect(t, symbol != 0)
	}
	_, blocked_error := semantic.lookup_name(artifact, file, "blocked")
	testing.expect_value(t, blocked_error, semantic.Error.Unresolved)
}

@(test)
retained_foreign_collection_respects_attribute_visibility :: proc(t: ^testing.T) {
	text := "package p\n@(private=\"file\") @(default_calling_convention=\"system\") foreign {\n@(link_name=\"x\") local :: proc() ---\n}\nforeign {\n@(private) hidden :: proc() ---\nvisible: i32\n}\n@(private=\"file\") @(require_results) local_value :: proc() -> int { return 1 }\n"
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil && bundle.complete && !bundle.has_errors) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	other, _ := semantic.artifact_scope(artifact, pkg, .File)
	declarations: [8]semantic.Collected_Declaration
	result, error := semantic.collect_retained_pending_file_declarations(
		artifact, pkg, file, bundle.snapshot, tree, declarations[:],
		{user_data = &bundle, decode = graph_decode_text_literal},
	)
	testing.expect_value(t, error, semantic.Error.None)
	testing.expect_value(t, result.count, 4)
	testing.expect_value(t, result.uncovered, 2)
	_, local_error := semantic.lookup_name(artifact, file, "local")
	_, other_error := semantic.lookup_name(artifact, other, "local")
	_, hidden_exported, hidden_error := semantic.lookup_package_member(artifact, pkg, "hidden")
	_, visible_exported, visible_error := semantic.lookup_package_member(artifact, pkg, "visible")
	_, value_error := semantic.lookup_name(artifact, file, "local_value")
	_, other_value_error := semantic.lookup_name(artifact, other, "local_value")
	testing.expect_value(t, local_error, semantic.Error.None)
	testing.expect_value(t, other_error, semantic.Error.Unresolved)
	testing.expect_value(t, hidden_error, semantic.Error.None)
	testing.expect(t, !hidden_exported)
	testing.expect_value(t, visible_error, semantic.Error.None)
	testing.expect(t, visible_exported)
	testing.expect_value(t, value_error, semantic.Error.None)
	testing.expect_value(t, other_value_error, semantic.Error.Unresolved)
}

@(test)
retained_foreign_collection_ignores_empty_members :: proc(t: ^testing.T) {
	text := "package p\n@(private=\"file\", default_calling_convention=\"c\", link_prefix=\"x_\") foreign {\n@(link_name=\"x_a\", require_results) local :: proc() -> int ---\n;\nother: int\n}\nforeign {\nwhen true {\nnested: int\n}\nvisible: int\n}\n"
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil && bundle.complete && !bundle.has_errors) {return}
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
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	declarations: [3]semantic.Collected_Declaration
	reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
	result, error := semantic.collect_retained_pending_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:], reader)
	testing.expect(t, error == .None && result.count == 3 && result.binding_uncovered == 0)
	testing.expect_value(t, result.uncovered, 2)
	testing.expect_value(t, result.uncovered_kinds[int(syntax.Kind.Empty_Statement)], u64(0))
	files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree, text_reader = reader}}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 1, snapshot = bundle.snapshot,
		description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
	}
	complete, proof_error := semantic.retained_package_bindings_enumerated(input)
	testing.expect(t, proof_error == .None && !complete)
}
