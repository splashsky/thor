package driver

import "../semantic"
import "../syntax"
import "../diagnostic"
import "core:testing"

@(test)
retained_for_bit_set_binds_one_element :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, error: semantic.Error}{
		{"package p\nE :: enum {A, B}\nS :: bit_set[E]\nf :: proc() {for value in bits {_ = value == .A}}\n", .None},
		{"package p\nE :: enum {A, B}\nS :: bit_set[E]\nf :: proc() {#reverse for value in (bits) {_ = value}}\n", .None},
		{"package p\nE :: enum {A, B}\nS :: bit_set[E]\nf :: proc() {for value in bits do _ = value}\n", .None},
		{"package p\nE :: enum {A, B}\nS :: bit_set[E]\nf :: proc() {for value in (S{.A}) {_ = value}}\n", .Uncovered_Construct},
		{"package p\nE :: enum {A, B}\nS :: bit_set[1..<4]\nf :: proc() {for value in bits {_ = value + 1}}\n", .None},
		{"package p\nE :: enum {A, B}\nS :: bit_set[E]\nf :: proc() {for value, _ in bits {_ = value}}\n", .None},
		{"package p\nE :: enum {A, B}\nS :: bit_set[E]\nf :: proc() {for value, value in bits {_ = value}}\n", .None},
		{"package p\nE :: enum {A, B}\nS :: bit_set[E]\nf :: proc() {for value, index in bits {_, _ = value, index + 1}}\n", .None},
		{"package p\nE :: enum {A, B}\nS :: bit_set[E]\nf :: proc() {for value, index in bits {_, _ = value, index}}\n", .Uncovered_Construct},
		{"package p\nE :: enum {A, B}\nS :: bit_set[E]\nf :: proc() {for value in S {_ = value}}\n", .Uncovered_Construct},
		{"package p\nE :: enum {A, B}\nS :: bit_set[E]\nf :: proc() {for value in bits {value = .A}}\n", .Uncovered_Construct},
		{"package p\nE :: enum {A, B}\nS :: bit_set[E]\nf :: proc() {for value in bits {_ = value}; _ = value}\n", .Uncovered_Construct},
		{"package p\nE :: enum {A, B}\nS :: bit_set[E]\nf :: proc(bits: ^S) {for value in bits {_ = value == .A}}\n", .None},
	}) {
		bundle := check_text("input.odin", example.text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil && !bundle.has_errors) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		enum_node, bit_set_node, block := syntax.Node_ID(0), syntax.Node_ID(0), syntax.Node_ID(0)
		for node, i in nodes {
			if node.kind == .Enum_Type {enum_node = syntax.Node_ID(i + 1)}
			if node.kind == .Bit_Set_Type {bit_set_node = syntax.Node_ID(i + 1)}
			if node.kind == .Block_Statement && block == 0 {block = syntax.Node_ID(i + 1)}
		}
		if !testing.expect(t, enum_node != 0 && bit_set_node != 0 && block != 0) {return}
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
		defer semantic.destroy_artifact(&artifact)
		checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
		defer semantic.destroy_retained_checker(&checker)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		scope, _ := semantic.artifact_scope(artifact, universe, .Procedure)
		if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = enum_node, snapshot = bundle.snapshot,
			description = default_check_description(), scratch = context.allocator,
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		}
		messages: [4]diagnostic.Message
		buffer: [512]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
		input.diagnostics = &sink
		report: semantic.Uncovered_Report
		enum_operand, enum_error := semantic.check_retained_expression(input, &report)
		if !testing.expect_value(t, enum_error, semantic.Error.None) {return}
		_, enum_symbol_error := semantic.artifact_symbol(artifact, "E", scope, .Type_Name, enum_operand.type, false, {})
		if !testing.expect_value(t, enum_symbol_error, semantic.Error.None) {return}
		input.node = bit_set_node
		set_operand, bit_set_error := semantic.check_retained_expression(input, &report)
		if !testing.expect_value(t, bit_set_error, semantic.Error.None) ||
		   !testing.expect_value(t, set_operand.mode, semantic.Addressing_Mode.Type) {return}
		_, type_error := semantic.artifact_symbol(artifact, "S", scope, .Type_Name, set_operand.type, false, {})
		set_type := set_operand.type
		if example.text == "package p\nE :: enum {A, B}\nS :: bit_set[E]\nf :: proc(bits: ^S) {for value in bits {_ = value == .A}}\n" {
			set_type, bit_set_error = semantic.artifact_pointer(artifact, set_type)
			if !testing.expect_value(t, bit_set_error, semantic.Error.None) {return}
		}
		symbol, symbol_error := semantic.artifact_symbol(artifact, "bits", scope, .Variable, set_type, false, {})
		if !testing.expect(t, type_error == .None && symbol_error == .None) {return}
		if !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, symbol, .Value), semantic.Error.None) {return}
		if example.text == "package p\nE :: enum {A, B}\nS :: bit_set[E]\nf :: proc() {for value, index in bits {_, _ = value, index + 1}}\n" {
			integer_symbol, _ := semantic.lookup_name(artifact, universe, "int")
			integer_type, _ := semantic.symbol_type(artifact, integer_symbol)
			outer, outer_error := semantic.artifact_symbol(artifact, "index", scope, .Variable, integer_type, false, {})
			if !testing.expect_value(t, outer_error, semantic.Error.None) ||
			   !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, outer, .Value), semantic.Error.None) {return}
		}
		input.node = block
		got := semantic.check_retained_statement(input, &report)
		testing.expectf(t, got == example.error, "%q: got %v, wanted %v (uncovered %v %v)", example.text, got, example.error, report.first_kind, report.first)
		if example.text == "package p\nE :: enum {A, B}\nS :: bit_set[E]\nf :: proc() {for value, _ in bits {_ = value}}\n" {
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, "Expected a maximum of 1 identifier, got 2")
				testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
				start := u64(len("package p\nE :: enum {A, B}\nS :: bit_set[E]\nf :: proc() {for value, "))
				testing.expect_value(t, messages[0].primary.start, start)
				testing.expect_value(t, messages[0].primary.end, start + 1)
			}
			input.diagnostics = nil
			testing.expect_value(t, semantic.check_retained_statement(input, &report), semantic.Error.Uncovered_Construct)
		}
		if example.text == "package p\nE :: enum {A, B}\nS :: bit_set[E]\nf :: proc() {for value, value in bits {_ = value}}\n" {
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, "Expected a maximum of 1 identifier, got 2")
				start := u64(len("package p\nE :: enum {A, B}\nS :: bit_set[E]\nf :: proc() {for value, "))
				testing.expect_value(t, messages[0].primary.start, start)
				testing.expect_value(t, messages[0].primary.end, start + u64(len("value")))
			}
		}
		if example.text == "package p\nE :: enum {A, B}\nS :: bit_set[E]\nf :: proc() {for value, index in bits {_, _ = value, index + 1}}\n" {
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, "Expected a maximum of 1 identifier, got 2")
			}
		}
	}
}
