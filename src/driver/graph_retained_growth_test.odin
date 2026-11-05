package driver

import "../semantic"
import "../syntax"
import "core:mem"
import "core:testing"

@(test)
graph_retained_group_reserves_findings_before_emission :: proc(t: ^testing.T) {
	for limit in ([?]int{0, 1}) {
		bundle := check_text("input.odin", "package p\nf :: proc{int, 1}\n", context.allocator,
		                     Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil && !bundle.has_errors) {return}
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
		reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
		number_reader := semantic.Number_Literal_Reader{user_data = &bundle, decode = graph_decode_number_literal}
		collected, collection_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:], reader)
		if !testing.expect_value(t, collection_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 1) {return}
		if !testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[0]), semantic.Error.None) {return}
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree, text_reader = reader, number_reader = number_reader}}
		arena: mem.Dynamic_Arena
		mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
		defer mem.dynamic_arena_destroy(&arena)
		sink := semantic.Retained_Diagnostic_Sink{growth_allocator = mem.dynamic_arena_allocator(&arena), error_limit = limit}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = declarations[0].declaration, snapshot = bundle.snapshot,
			description = default_check_description(), scratch = context.allocator, diagnostics = &sink, declaration_files = files[:],
		}
		report: semantic.Uncovered_Report
		_, error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
		if limit == 0 {
			testing.expect_value(t, error, semantic.Error.None)
			if !testing.expect_value(t, sink.message_count, 2) {return}
			testing.expect_value(t, sink.messages[0].message, "Expected a procedure entity")
			testing.expect_value(t, sink.messages[1].message, "Expected a valid entity name in procedure group, got basic literal")
		} else {
			testing.expect_value(t, error, semantic.Error.Diagnostic_Limit)
			testing.expect_value(t, sink.message_count, 1)
			testing.expect_value(t, sink.error_count, 2)
			testing.expect(t, sink.budget_stopped)
		}
	}
}
