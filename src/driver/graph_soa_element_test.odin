package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_soa_invalid_elements :: proc(t: ^testing.T) {
	for example in ([?]struct {text, message: string, start, end: u64}{
		{"package p\nA :: #soa[4](int)\n", "Invalid type for an #soa array, expected a struct or array of length 4 or below, got 'int'", 22, 27},
		{"package p\nA :: #soa([4]int)\n", "Invalid type for an #soa array, expected a struct or array of length 4 or below, got 'int'", 23, 26},
		{"package p\nA :: #soa[]([5]int)\n", "Invalid type for an #soa array, expected a struct or array of length 4 or below, got '[5]int'", 21, 29},
		{"package p\nA :: #soa[dynamic]string\n", "Invalid type for an #soa array, expected a struct or array of length 4 or below, got 'string'", 28, 34},
	}) {
		bundle := check_text("input.odin", example.text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
		if !testing.expect(t, bundle.front_parsed != nil) {check_free(&bundle); return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {check_free(&bundle); return}
		artifact, _ := semantic.create_artifact(context.allocator)
		checker, _ := semantic.create_retained_checker(artifact, context.allocator)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None)
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		declarations: [1]semantic.Collected_Declaration
		collected, collection_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if !testing.expect(t, collection_error == .None && collected.count == 1) {return}
		testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[0]), semantic.Error.None)
		files := [?]semantic.Retained_Declaration_File{{
			file = 1, scope = file, snapshot = bundle.snapshot, tree = tree,
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		}}
		messages: [8]diagnostic.Message
		storage: [2048]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = 1, snapshot = bundle.snapshot,
			description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		}
		report: semantic.Uncovered_Report
		_, no_sink_error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
		testing.expect_value(t, no_sink_error, semantic.Error.Uncovered_Construct)
		input.diagnostics = &sink
		operand, error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
		if testing.expectf(t, error == .None, "%q: got %v at %v", example.text, error, report.first_kind) &&
		   testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Invalid)
			testing.expect_value(t, messages[0].primary.start, example.start)
			testing.expect_value(t, messages[0].primary.end, example.end)
			testing.expect_value(t, messages[0].message, example.message)
		}
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}
