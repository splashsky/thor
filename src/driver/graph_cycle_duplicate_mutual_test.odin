package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_mutual_cycle_duplicate_variants :: proc(t: ^testing.T) {
	for example in ([?]struct {text, duplicate: string, previous, current: u64}{
		{"package p\nA :: union{B, B}\nB :: struct{a:A}\n", "Duplicate variant type 'B'", 21, 24},
		{"package p\nA :: union{[2]B, [2]B}\nB :: struct{a:A}\n", "Duplicate variant type '[2]B'", 21, 27},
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
		declarations: [2]semantic.Collected_Declaration
		collected, collection_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if !testing.expect(t, collection_error == .None && collected.count == 2) {return}
		for declaration in declarations {
			testing.expect_value(t, semantic.retained_register_declaration(checker, file, declaration), semantic.Error.None)
		}
		files := [?]semantic.Retained_Declaration_File{{
			file = 1, scope = file, snapshot = bundle.snapshot, tree = tree,
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		}}
		messages: [16]diagnostic.Message
		labels: [4]diagnostic.Label
		storage: [2048]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], labels = labels[:], text = storage[:], error_limit = 7}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = 1, snapshot = bundle.snapshot,
			description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal}, diagnostics = &sink,
		}
		report: semantic.Uncovered_Report
		_, limit_error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
		testing.expect_value(t, limit_error, semantic.Error.Diagnostic_Limit)
		testing.expect_value(t, sink.message_count, 7)
		sink = {messages = messages[:], labels = labels[:], text = storage[:]}
		operand, error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
		if testing.expectf(t, error == .None, "%q: got %v at %v %v", example.text, error, report.first_kind, report.first) &&
		   testing.expect_value(t, sink.message_count, 8) {
			testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Invalid)
			testing.expect_value(t, messages[7].message, example.duplicate)
			testing.expect_value(t, messages[7].primary.start, example.current)
			testing.expect_value(t, len(messages[7].labels), 1)
			if len(messages[7].labels) == 1 {
				testing.expect_value(t, messages[7].labels[0].span.start, example.previous)
			}
		}
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}
