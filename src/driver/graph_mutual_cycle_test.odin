package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_mutual_type_cycle_diagnostics :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, count: int, names: [3]u64, refs: [2]u64, fail_closed: bool}{
		{"package p\nA :: struct{b: B}\nB :: struct{a: A}\n", 2, {10, 28, 0}, {43, 0}, false},
		{"package p\nA :: (struct{b: (B)})\nB :: (struct{a: (A)})\n", 2, {10, 32, 0}, {49, 0}, false},
		{"package p\nA :: struct{b: B}\nB :: struct{c: C}\nC :: struct{a: A}\n", 3, {10, 28, 46}, {61, 0}, false},
		{"package p\nA :: struct{b: B}\nB :: struct{a: A, again: A}\n", 2, {10, 28, 0}, {43, 53}, false},
		{"package p\nA :: union{A}\n", 1, {10, 0, 0}, {21, 0}, false},
		{"package p\nA :: union{A, int}\n", 1, {10, 0, 0}, {21, 0}, false},
		{"package p\nA :: union{[2]A, int}\n", 1, {10, 0, 0}, {24, 0}, false},
		{"package p\nA :: (union{(A), int})\n", 1, {10, 0, 0}, {23, 0}, false},
		{"package p\nA :: union{A, A, int}\n", 1, {10, 0, 0}, {21, 24}, false},
		{"package p\nA :: (union{(A), ((A)), int})\n", 1, {10, 0, 0}, {23, 29}, false},
		{"package p\nA :: union{[2]A, [3]A, int}\n", 1, {10, 0, 0}, {24, 30}, false},
		{"package p\nA :: union{A, Missing}\n", 1, {}, {}, true},
		{"package p\nA :: union{[2]A, [2]A}\n", 1, {}, {}, true},
		{"package p\nA :: struct{b: B, c: C}\nB :: struct{a: A}\nC :: struct{a: A}\n", 3, {}, {}, true},
		{"package p\nA :: struct{b: B}\nB :: struct{c: C}\nC :: struct{a: A, b: B}\n", 3, {}, {}, true},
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
		declarations: [3]semantic.Collected_Declaration
		collected, collect_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if !testing.expect_value(t, collect_error, semantic.Error.None) || !testing.expect_value(t, collected.count, example.count) {return}
		for declaration in declarations[:example.count] {
			testing.expect_value(t, semantic.retained_register_declaration(checker, file, declaration), semantic.Error.None)
		}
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
		_, no_sink_error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
		testing.expect_value(t, no_sink_error, semantic.Error.Uncovered_Construct)
		if example.fail_closed {
			messages: [8]diagnostic.Message
			storage: [1024]u8
			sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
			input.diagnostics = &sink
			for declaration in declarations[:example.count] {
				_, error := semantic.retained_resolve_declaration(input, declaration.symbol, &report)
				testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
			}
			testing.expect_value(t, sink.message_count, 0)
			semantic.destroy_retained_checker(&checker)
			semantic.destroy_artifact(&artifact)
			syntax.destroy_tree(&tree)
			check_free(&bundle)
			continue
		}
		short_messages: [1]diagnostic.Message
		short_text: [256]u8
		short_sink := semantic.Retained_Diagnostic_Sink{messages = short_messages[:], text = short_text[:]}
		input.diagnostics = &short_sink
		_, short_error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
		testing.expectf(t, short_error == semantic.Error.Exhausted, "%q: got %v at %v", example.text, short_error, report.first_kind)
		testing.expect_value(t, short_sink.message_count, 0)
		testing.expect_value(t, short_sink.error_count, 0)
		messages: [6]diagnostic.Message
		storage: [512]u8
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
			expected_count := example.count + 1
			if example.refs[1] != 0 {expected_count += 1}
			if testing.expect_value(t, sink.message_count, expected_count) {
				for offset, i in example.names {
					if i >= example.count {break}
					message := "Illegal declaration cycle of `A`"
					if example.count == 1 && example.refs[1] != 0 {message = "\tA refers to"}
					if i == 1 {message = "\tB refers to"}
					if i == 2 {message = "\tC refers to"}
					testing.expect_value(t, messages[i].message, message)
					testing.expect_value(t, messages[i].primary.start, offset)
					testing.expect_value(t, messages[i].primary.end, offset)
					testing.expect_value(t, messages[i].severity, diagnostic.Severity.Error)
				}
				for offset, i in example.refs {
					if offset == 0 {continue}
					message := messages[example.count + i]
					testing.expect_value(t, message.message, "'A' is not a type")
					testing.expect_value(t, message.primary.start, offset)
					testing.expect_value(t, message.primary.end, offset + 1)
				}
			}
			for declaration in declarations[:example.count] {
				again, again_error := semantic.retained_resolve_declaration(input, declaration.symbol, &report)
				testing.expect_value(t, again_error, semantic.Error.None)
				testing.expect_value(t, again.mode, semantic.Addressing_Mode.Invalid)
			}
			testing.expect_value(t, sink.message_count, expected_count)
		}
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}
