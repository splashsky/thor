package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_attributed_collection_rejects_mixed_private_visibility :: proc(t: ^testing.T) {
	text := "package p\n@(private = \"file\", marker)\nvalue :: 1\n"
	bundle := check_text("private.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
	declarations: [1]semantic.Collected_Declaration
	result, error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
	testing.expect_value(t, error, semantic.Error.None)
	testing.expect_value(t, result.count, 0)
	testing.expect_value(t, result.uncovered, 1)
	testing.expect_value(t, result.first_kind, syntax.Kind.Attributed_Declaration)
	_, lookup_error := semantic.lookup_name(artifact, pkg, "value")
	testing.expect_value(t, lookup_error, semantic.Error.Unresolved)
}

@(test)
retained_attributed_failures_do_not_drop_attribute_findings :: proc(t: ^testing.T) {
	for text in ([?]string{
		"package p\n@(strange) value : u8 : 256\n",
		"package p\n@(strange) A :: A\n",
	}) {
		bundle := check_text("overflow.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
		if !testing.expect_value(t, collect_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 1) {return}
		if !testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[0]), semantic.Error.None) {return}
		files := [?]semantic.Retained_Declaration_File{
			{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree,
			 number_reader = {user_data = &bundle, decode = graph_decode_number_literal}},
		}
		messages: [2]diagnostic.Message
		notes: [2]string
		message_text: [512]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = message_text[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = declarations[0].declaration,
			snapshot = bundle.snapshot, description = default_check_description(),
			declaration_files = files[:], diagnostics = &sink, scratch = context.allocator,
		}
		report: semantic.Uncovered_Report
		_, error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expect_value(t, sink.message_count, 0)
		testing.expect_value(t, report.node_total, u64(1))
	}
}
