package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_bit_set_interval_bounds :: proc(t: ^testing.T) {
	for example in ([?]struct {text, message: string, start, end: u64, valid: bool}{
		{"package p\nA :: bit_set[3..=1; u8]\n", "Lower interval bound larger than upper bound, 3 .. 1", 23, 28, false},
		{"package p\nA :: (bit_set[((-1)..=(-3)); u8])\n", "Lower interval bound larger than upper bound, -1 .. -3", 24, 37, false},
		{"package p\nA :: bit_set[4..<2; Missing]\n", "Lower interval bound larger than upper bound, 4 .. 2", 23, 28, false},
		{"package p\nA :: bit_set[-1..=3; u8]\n", "bit_set does not allow a negative lower bound (-1) when an underlying type is set", 23, 29, false},
		{"package p\nA :: (bit_set[((-1)..=(3)); ([2]u8)])\n", "bit_set does not allow a negative lower bound (-1) when an underlying type is set", 24, 36, false},
		{"package p\nA :: bit_set[-1..=3; bool]\n", "Expected an underlying integer or array of integers for the bit set, got bool", 31, 35, false},
		{"package p\nA :: bit_set[int; Missing]\n", "Expected an enum type for a bit_set", 23, 26, false},
		{"package p\nA :: bit_set[(^int); bool]\n", "Expected an enum type for a bit_set", 23, 29, false},
		{"package p\nA :: bit_set[enum {A = -1, B = 2}; u8]\n", "bit_set does not allow a negative lower bound (-1) of the element type 'enum int {A, B}' when an underlying type is set", 23, 43, false},
		{"package p\nA :: bit_set[(enum {A = -2, B = 2}); bool]\n", "Expected an underlying integer or array of integers for the bit set, got bool", 47, 51, false},
		{"package p\nE :: enum i8 {A = -2, B = 2}\nA :: bit_set[(E); [2]u8]\n", "bit_set does not allow a negative lower bound (-2) of the element type 'E' when an underlying type is set", 52, 55, false},
		{"package p\nA :: bit_set[(-64..=64)]\n", "bit_set range is greater than 128 bits, 129 bits are required", 23, 33, false},
		{"package p\nA :: bit_set[-200..<(-71)]\n", "bit_set range is greater than 128 bits, 129 bits are required", 23, 35, false},
		{"package p\nE :: enum {A = -64, B = 64}\nA :: bit_set[(E)]\n", "bit_set range is greater than 128 bits, 129 bits are required", 51, 54, false},
		{"package p\nA :: bit_set[(0..<0)]\n", "", 0, 0, true},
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
		if !testing.expect(t, collection_error == .None && collected.count > 0) {return}
		for declaration in declarations[:collected.count] {
			testing.expect_value(t, semantic.retained_register_declaration(checker, file, declaration), semantic.Error.None)
		}
		symbol := declarations[collected.count - 1].symbol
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
		if example.valid {
			operand, error := semantic.retained_resolve_declaration(input, symbol, &report)
			if testing.expect_value(t, error, semantic.Error.None) {
				info, info_error := semantic.type_info(artifact, operand.type)
				testing.expect_value(t, info_error, semantic.Error.None)
				testing.expect_value(t, info.kind, semantic.Type_Kind.Bit_Set)
				testing.expect_value(t, info.count, u64(0))
			}
		} else {
			_, no_sink := semantic.retained_resolve_declaration(input, symbol, &report)
			testing.expect_value(t, no_sink, semantic.Error.Uncovered_Construct)
			short_messages: [1]diagnostic.Message
			short := semantic.Retained_Diagnostic_Sink{messages = short_messages[:]}
			input.diagnostics = &short
			_, exhausted := semantic.retained_resolve_declaration(input, symbol, &report)
			testing.expect_value(t, exhausted, semantic.Error.Exhausted)
			messages: [2]diagnostic.Message
			text: [256]u8
			sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
			input.diagnostics = &sink
			operand, error := semantic.retained_resolve_declaration(input, symbol, &report)
			if testing.expect_value(t, error, semantic.Error.None) && testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Invalid)
				testing.expect_value(t, messages[0].message, example.message)
				testing.expect_value(t, messages[0].primary.start, example.start)
				testing.expect_value(t, messages[0].primary.end, example.end)
			}
		}
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}
