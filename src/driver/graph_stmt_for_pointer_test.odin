package driver

import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_for_dereferences_one_iterable_pointer :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: string, depth: int, error: semantic.Error, addressable: bool}{
		{"array", 1, .None, false},
		{"slice", 1, .None, false},
		{"string", 1, .None, false},
		{"array", 2, .Uncovered_Construct, false},
		{"integer", 1, .Uncovered_Construct, false},
		{"slice", 1, .None, true},
		{"slice", 2, .Uncovered_Construct, true},
		{"string", 1, .Uncovered_Construct, true},
		{"array", 0, .Uncovered_Construct, true},
		{"array", 1, .None, true},
		{"array", 2, .Uncovered_Construct, true},
		{"vararray", 0, .None, true},
	}) {
		text := "package p\nf :: proc() {for value, index in (values) {_, _ = value + 1, index + 1}}\n"
		if example.addressable {text = "package p\nf :: proc() {for &value, index in (values) {value = value + index}}\n"}
		bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil && !bundle.has_errors) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		block := syntax.Node_ID(0)
		for node, i in nodes {
			if node.kind == .Block_Statement {block = syntax.Node_ID(i + 1); break}
		}
		if !testing.expect(t, block != 0) {return}
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
		defer semantic.destroy_artifact(&artifact)
		checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
		defer semantic.destroy_retained_checker(&checker)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		scope, _ := semantic.artifact_scope(artifact, universe, .Procedure)
		if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
		int_symbol, _ := semantic.lookup_name(artifact, universe, "int")
		int_type, _ := semantic.symbol_type(artifact, int_symbol)
		value_type := int_type
		type_error: semantic.Error
		switch example.kind {
		case "array", "vararray":
			value_type, type_error = semantic.artifact_array(artifact, int_type, 2)
		case "slice":
			value_type, type_error = semantic.artifact_slice(artifact, int_type)
		case "string":
			string_symbol, lookup_error := semantic.lookup_name(artifact, universe, "string")
			if !testing.expect_value(t, lookup_error, semantic.Error.None) {return}
			value_type, type_error = semantic.symbol_type(artifact, string_symbol)
		}
		if !testing.expect_value(t, type_error, semantic.Error.None) {return}
		for _ in 0..<example.depth {
			value_type, type_error = semantic.artifact_pointer(artifact, value_type)
			if !testing.expect_value(t, type_error, semantic.Error.None) {return}
		}
		symbol, symbol_error := semantic.artifact_symbol(artifact, "values", scope, .Variable, value_type, false, {})
		mode := semantic.Addressing_Mode.Value
		if example.kind == "vararray" {mode = .Variable}
		if !testing.expect_value(t, symbol_error, semantic.Error.None) ||
		   !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, symbol, mode), semantic.Error.None) {return}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = block, snapshot = bundle.snapshot,
			description = default_check_description(), scratch = context.allocator,
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		}
		report: semantic.Uncovered_Report
		got := semantic.check_retained_statement(input, &report)
		testing.expectf(t, got == example.error, "%s pointer depth %d: got %v, wanted %v", example.kind, example.depth, got, example.error)
	}
}
