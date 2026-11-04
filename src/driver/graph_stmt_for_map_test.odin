package driver

import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_for_map_binds_immutable_keys_and_values :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, error: semantic.Error}{
		{"package p\nf :: proc(values: map[int]bool) {for key, value in values {_ = key + 1; if value {}}}\n", .None},
		{"package p\nf :: proc(values: map[int]bool) {for key in (values) {_ = key + 1}}\n", .None},
		{"package p\nf :: proc(values: map[int]bool) {for key, value in values do _, _ = key, value}\n", .None},
		{"package p\nf :: proc(values: map[int]bool) {for _, value in values {if value {}}}\n", .None},
		{"package p\nf :: proc(values: map[int]bool) {for key, value in values {key = 1; _ = value}}\n", .Uncovered_Construct},
		{"package p\nf :: proc(values: map[int]bool) {for key, value in values {_ = key; value = true}}\n", .Uncovered_Construct},
		{"package p\nf :: proc(values: map[int]bool) {for &key, value in values {_, _ = key, value}}\n", .Uncovered_Construct},
		{"package p\nf :: proc(values: map[int]bool) {for key, &value in values {_ = key; value = !value}}\n", .None},
		{"package p\nf :: proc(values: map[int]bool) {for _, &value in values {value = true}}\n", .None},
		{"package p\nf :: proc(values: map[int]bool) {for key, &_ in values {_ = key}}\n", .None},
		{"package p\nf :: proc(values: map[int]bool) {for key, &value in values {_, _ = key, value}; _ = value}\n", .Uncovered_Construct},
		{"package p\nf :: proc(values: map[int]bool) {for key in values {_ = key}; _ = key}\n", .Uncovered_Construct},
		{"package p\nf :: proc(values: ^map[int]bool) {for key, value in values {_ = key + 1; if value {}}}\n", .None},
	}) {
		bundle := check_text("input.odin", example.text, context.allocator, Build_Config{"windows", "amd64"},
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
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		scope, _ := semantic.artifact_scope(artifact, universe, .Procedure)
		checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
		defer semantic.destroy_retained_checker(&checker)
		if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
		int_id, int_error := semantic.lookup_name(artifact, universe, "int")
		bool_id, bool_error := semantic.lookup_name(artifact, universe, "bool")
		if !testing.expect(t, int_error == .None && bool_error == .None) {return}
		int_symbol, _ := semantic.symbol_info(artifact, int_id)
		bool_symbol, _ := semantic.symbol_info(artifact, bool_id)
		map_type, map_error := semantic.artifact_map(artifact, int_symbol.type, bool_symbol.type)
		if !testing.expect_value(t, map_error, semantic.Error.None) {return}
		if example.text == "package p\nf :: proc(values: ^map[int]bool) {for key, value in values {_ = key + 1; if value {}}}\n" {
			map_type, map_error = semantic.artifact_pointer(artifact, map_type)
			if !testing.expect_value(t, map_error, semantic.Error.None) {return}
		}
		symbol, symbol_error := semantic.artifact_symbol(artifact, "values", scope, .Variable, map_type, false, {})
		if !testing.expect_value(t, symbol_error, semantic.Error.None) {return}
		if !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, symbol, .Value), semantic.Error.None) {return}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = block, snapshot = bundle.snapshot,
			description = default_check_description(), scratch = context.allocator,
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		}
		report: semantic.Uncovered_Report
		got := semantic.check_retained_statement(input, &report)
		testing.expectf(t, got == example.error, "%q: got %v, wanted %v (uncovered %v %v)", example.text, got, example.error, report.first_kind, report.first)
	}
}
