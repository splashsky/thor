package driver

import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_for_dynamic_array_addressable_element :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, pointer, variable: bool, error: semantic.Error}{
		{"package p\nA :: [dynamic]int\nf :: proc() {for &value, index in values {value = value + index}}\n", false, false, .None},
		{"package p\nA :: [dynamic]int\nf :: proc() {#reverse for &value in (values) {value = value + 1}}\n", true, false, .None},
		{"package p\nA :: [dynamic]int\nf :: proc() {for value, &index in values {_, _ = value, index}}\n", false, false, .Uncovered_Construct},
		{"package p\nA :: [dynamic; 4]int\nf :: proc() {for &value in values {_ = value}}\n", false, false, .Uncovered_Construct},
		{"package p\nA :: [dynamic; 4]int\nf :: proc() {for &value in values {value = value + 1}}\n", false, true, .None},
		{"package p\nA :: [dynamic; 4]int\nf :: proc() {#reverse for &value in (values) {value = value + 1}}\n", true, false, .None},
	}) {
		bundle := check_text("input.odin", example.text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil && !bundle.has_errors) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		array_node, block := syntax.Node_ID(0), syntax.Node_ID(0)
		for node, i in nodes {
			if node.kind == .Dynamic_Array_Type || node.kind == .Fixed_Dynamic_Array_Type {array_node = syntax.Node_ID(i + 1)}
			if node.kind == .Block_Statement && block == 0 {block = syntax.Node_ID(i + 1)}
		}
		if !testing.expect(t, array_node != 0 && block != 0) {return}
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
			checker = checker, tree = tree, scope = scope, node = array_node, snapshot = bundle.snapshot,
			description = default_check_description(), scratch = context.allocator,
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		}
		report: semantic.Uncovered_Report
		array, array_error := semantic.check_retained_expression(input, &report)
		if !testing.expect_value(t, array_error, semantic.Error.None) ||
		   !testing.expect_value(t, array.mode, semantic.Addressing_Mode.Type) {return}
		if example.pointer {
			array.type, array_error = semantic.artifact_pointer(artifact, array.type)
			if !testing.expect_value(t, array_error, semantic.Error.None) {return}
		}
		symbol, symbol_error := semantic.artifact_symbol(artifact, "values", scope, .Variable, array.type, false, {})
		mode := semantic.Addressing_Mode.Value
		if example.variable {mode = .Variable}
		if !testing.expect_value(t, symbol_error, semantic.Error.None) ||
		   !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, symbol, mode), semantic.Error.None) {return}
		input.node = block
		got := semantic.check_retained_statement(input, &report)
		testing.expectf(t, got == example.error, "%q: got %v, wanted %v", example.text, got, example.error)
	}
}
