package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_union_duplicate_variant_diagnostics :: proc(t: ^testing.T) {
	for example in ([?]struct {
		text: string,
		count: int,
		offsets: [2]u64,
		previous: [2]u64,
		messages: [2]string,
	}{
		{"package p\nA :: union{int, int, bool, bool}\n", 2, {26, 37}, {21, 26}, {"Duplicate variant type 'int'", "Duplicate variant type 'bool'"}},
		{"package p\nA :: (union{(int), ((int))})\n", 1, {29, 0}, {22, 0}, {"Duplicate variant type 'int'", ""}},
		{"package p\nA :: union{[2]int, [2]int}\n", 1, {29, 0}, {21, 0}, {"Duplicate variant type '[2]int'", ""}},
		{"package p\nA :: union{int, int, int}\n", 2, {26, 31}, {21, 21}, {"Duplicate variant type 'int'", "Duplicate variant type 'int'"}},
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
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = 1, snapshot = bundle.snapshot,
			description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		}
		report: semantic.Uncovered_Report
		_, no_sink := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
		testing.expect_value(t, no_sink, semantic.Error.Uncovered_Construct)
		messages: [4]diagnostic.Message
		text: [1024]u8
		short := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &short
		_, exhausted := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
		testing.expect_value(t, exhausted, semantic.Error.Exhausted)
		testing.expect_value(t, short.message_count, 0)
		labels: [4]diagnostic.Label
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], labels = labels[:], text = text[:]}
		input.diagnostics = &sink
		result, error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
		if testing.expect_value(t, error, semantic.Error.None) && testing.expect_value(t, sink.message_count, example.count) {
			testing.expect_value(t, result.mode, semantic.Addressing_Mode.Invalid)
			for i in 0..<example.count {
				message := messages[i]
				testing.expect_value(t, message.message, example.messages[i])
				testing.expect_value(t, message.primary.start, example.offsets[i])
				if testing.expect_value(t, len(message.labels), 1) {
					testing.expect_value(t, message.labels[0].span.start, example.previous[i])
					testing.expect_value(t, message.labels[0].message, "Previous found")
				}
			}
			again, again_error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
			testing.expect_value(t, again_error, semantic.Error.None)
			testing.expect_value(t, again.mode, semantic.Addressing_Mode.Invalid)
			testing.expect_value(t, sink.message_count, example.count)
		}
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}
