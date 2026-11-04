package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_recursive_struct_cycle_diagnostics :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, first, second: u64}{
		{"package p\nNode :: struct{next: Node}\n", 31, 0},
		{"package p\nNode :: (struct{next: (Node)})\n", 33, 0},
		{"package p\nNode :: struct{next: [2]Node}\n", 34, 0},
		{"package p\nNode :: struct{next: [0]Node}\n", 34, 0},
		{"package p\nNode :: struct{next: struct{x: Node}}\n", 41, 0},
		{"package p\nNode :: struct{a: Node, b: Node}\n", 28, 37},
		{"package p\nNode :: struct{a: Node, b: ^Node}\n", 28, 0},
	}) {
		bundle := check_text("cycle.odin", example.text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
		collected, collect_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if !testing.expect_value(t, collect_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 1) {return}
		testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[0]), semantic.Error.None)
		files := [?]semantic.Retained_Declaration_File{{
			file = 1, scope = file, snapshot = bundle.snapshot, tree = tree,
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		}}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = 1, snapshot = bundle.snapshot,
			description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
		}
		report: semantic.Uncovered_Report
		_, no_sink_error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
		testing.expect_value(t, no_sink_error, semantic.Error.Uncovered_Construct)
		short_messages: [1]diagnostic.Message
		short_text: [256]u8
		short_sink := semantic.Retained_Diagnostic_Sink{messages = short_messages[:], text = short_text[:]}
		input.diagnostics = &short_sink
		_, short_error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
		testing.expect_value(t, short_error, semantic.Error.Exhausted)
		testing.expect_value(t, short_sink.message_count, 0)
		testing.expect_value(t, short_sink.text_count, 0)
		testing.expect_value(t, short_sink.error_count, 0)
		messages: [10]diagnostic.Message
		storage: [1024]u8
		limited := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:], error_limit = 1}
		input.diagnostics = &limited
		_, limit_error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
		testing.expect_value(t, limit_error, semantic.Error.Diagnostic_Limit)
		testing.expect_value(t, limited.message_count, 1)
		testing.expect_value(t, limited.error_count, 2)
		testing.expect(t, limited.budget_stopped)
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
		input.diagnostics = &sink
		operand, error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
		if testing.expect_value(t, error, semantic.Error.None) {
			testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Invalid)
			count := 5 if example.second == 0 else 10
			if testing.expect_value(t, sink.message_count, count) {
				for offset, i in ([?]u64{example.first, example.second}) {
					if offset == 0 {continue}
					at := i * 5
					testing.expect_value(t, messages[at].message, "Illegal declaration cycle of `Node`")
					testing.expect_value(t, messages[at + 1].message, "\tNode refers to")
					testing.expect_value(t, messages[at + 2].message, "\tNode refers to")
					testing.expect_value(t, messages[at + 3].message, "\tNode")
					for message in messages[at:at + 4] {
						testing.expect_value(t, message.primary.start, u64(10))
						testing.expect_value(t, message.primary.end, u64(10))
					}
					testing.expect_value(t, messages[at + 4].message, "'Node' is not a type")
					testing.expect_value(t, messages[at + 4].primary.start, offset)
					testing.expect_value(t, messages[at + 4].primary.end, offset + 4)
					testing.expect_value(t, messages[at + 4].severity, diagnostic.Severity.Error)
				}
			}
			again, again_error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
			testing.expect_value(t, again_error, semantic.Error.None)
			testing.expect_value(t, again.mode, semantic.Addressing_Mode.Invalid)
			testing.expect_value(t, sink.message_count, count)
			kind, kind_error := semantic.symbol_kind(artifact, declarations[0].symbol)
			testing.expect_value(t, kind_error, semantic.Error.None)
			testing.expect_value(t, kind, semantic.Symbol_Kind.Constant)
		}
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}
