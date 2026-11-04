package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_self_and_mutual_cycle_order :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, self_first: bool}{
		{"package p\nA :: struct{a:A,b:B}\nB :: struct{a:A}\n", true},
		{"package p\nA :: struct{b:B,a:A}\nB :: struct{a:A}\n", false},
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
		storage: [2048]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:11], text = storage[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = 1, snapshot = bundle.snapshot,
			description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal}, diagnostics = &sink,
		}
		report: semantic.Uncovered_Report
		_, exhausted := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
		testing.expect_value(t, exhausted, semantic.Error.Exhausted)
		testing.expect_value(t, sink.message_count, 0)
		testing.expect_value(t, sink.text_count, 0)
		sink = {messages = messages[:], text = storage[:], error_limit = 5}
		_, limit_error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
		testing.expect_value(t, limit_error, semantic.Error.Diagnostic_Limit)
		testing.expect_value(t, sink.message_count, 5)
		testing.expect_value(t, sink.error_count, 6)
		sink = {messages = messages[:], text = storage[:]}
		operand, error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
		if testing.expect_value(t, error, semantic.Error.None) && testing.expect_value(t, sink.message_count, 12) {
			testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Invalid)
			testing.expect_value(t, messages[0].message, "Illegal declaration cycle of `A`")
			if example.self_first {
				testing.expect_value(t, messages[4].message, "'A' is not a type")
				testing.expect_value(t, messages[4].primary.start, u64(24))
				testing.expect_value(t, messages[8].message, "\tB refers to")
				testing.expect_value(t, messages[11].primary.start, u64(45))
			} else {
				testing.expect_value(t, messages[3].message, "\tB refers to")
				testing.expect_value(t, messages[6].primary.start, u64(45))
				testing.expect_value(t, messages[7].message, "Illegal declaration cycle of `A`")
				testing.expect_value(t, messages[11].primary.start, u64(28))
			}
		}
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}
