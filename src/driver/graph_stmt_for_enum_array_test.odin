package driver

import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_for_enumerated_array_binds_enum_index :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, error: semantic.Error, pointer, variable: bool}{
		{"package p\nE :: enum {A, B}\nA :: [E]int\nf :: proc() {for value, index in values {_ = value + 1; _ = index == .A}}\n", .None, false, false},
		{"package p\nE :: enum {A, B}\nA :: [E]int\nf :: proc() {for value, index in (values) do _, _ = value, index}\n", .None, false, false},
		{"package p\nE :: enum {A = 1, B = 4}\nA :: #sparse[E]int\nf :: proc() {#reverse for value, index in values {_, _ = value, index}}\n", .None, false, false},
		{"package p\nE :: enum {A, B}\nA :: [E]int\nf :: proc() {for value, index in values {index = .A; _ = value}}\n", .Uncovered_Construct, false, false},
		{"package p\nE :: enum {A, B}\nA :: [E]int\nf :: proc() {for value, index in values {_, _ = value, index}; _ = index}\n", .Uncovered_Construct, false, false},
		{"package p\nE :: enum {A, B}\nA :: [E]int\nf :: proc(values: ^A) {for value, index in values {_ = value + 1; _ = index == .A}}\n", .None, true, false},
		{"package p\nE :: enum {A, B}\nA :: [E]int\nf :: proc() {for &value, index in values {value = value + 1; _ = index == .A}}\n", .None, false, true},
		{"package p\nE :: enum {A, B}\nA :: [E]int\nf :: proc() {#reverse for &value in (values) {value = value + 1}}\n", .None, true, false},
		{"package p\nE :: enum {A, B}\nA :: [E]int\nf :: proc() {for &value in values {_ = value}}\n", .Uncovered_Construct, false, false},
	}) {
		bundle := check_text("input.odin", example.text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil && !bundle.has_errors) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		enum_node, array_node, directive, block := syntax.Node_ID(0), syntax.Node_ID(0), syntax.Node_ID(0), syntax.Node_ID(0)
		for node, i in nodes {
			if node.kind == .Enum_Type {enum_node = syntax.Node_ID(i + 1)}
			if node.kind == .Array_Type {array_node = syntax.Node_ID(i + 1)}
			if node.kind == .Type_Directive {directive = syntax.Node_ID(i + 1)}
			if node.kind == .Block_Statement && block == 0 {block = syntax.Node_ID(i + 1)}
		}
		if directive != 0 {array_node = directive}
		if !testing.expect(t, enum_node != 0 && array_node != 0 && block != 0) {return}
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
		report: semantic.Uncovered_Report
		enum_operand, enum_error := semantic.check_retained_expression(input, &report)
		if !testing.expect_value(t, enum_error, semantic.Error.None) {return}
		_, enum_symbol_error := semantic.artifact_symbol(artifact, "E", scope, .Type_Name, enum_operand.type, false, {})
		if !testing.expect_value(t, enum_symbol_error, semantic.Error.None) {return}
		input.node = array_node
		array_operand, array_error := semantic.check_retained_expression(input, &report)
		if !testing.expect_value(t, array_error, semantic.Error.None) ||
		   !testing.expect_value(t, array_operand.mode, semantic.Addressing_Mode.Type) {return}
		array_type := array_operand.type
		if example.pointer {
			array_type, array_error = semantic.artifact_pointer(artifact, array_type)
			if !testing.expect_value(t, array_error, semantic.Error.None) {return}
		}
		symbol, symbol_error := semantic.artifact_symbol(artifact, "values", scope, .Variable, array_type, false, {})
		mode := semantic.Addressing_Mode.Value
		if example.variable {mode = .Variable}
		if !testing.expect_value(t, symbol_error, semantic.Error.None) ||
		   !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, symbol, mode), semantic.Error.None) {return}
		input.node = block
		got := semantic.check_retained_statement(input, &report)
		testing.expectf(t, got == example.error, "%q: got %v, wanted %v (uncovered %v %v)", example.text, got, example.error, report.first_kind, report.first)
	}
}
