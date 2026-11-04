package driver

import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_for_complete_enum_binds_values_and_indices :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, error: semantic.Error, legacy: bool}{
		{"package p\nE :: enum {A, B}\nf :: proc() {for value, index in E {_ = value == .A; _ = index + 1}}\n", .None, false},
		{"package p\nE :: enum {A, B}\nf :: proc() {for value, index in (E) {_, _ = value, index}}\n", .None, false},
		{"package p\nE :: enum {A, B}\nf :: proc() {for value, index in E do _, _ = value, index}\n", .None, false},
		{"package p\nE :: enum {A, B}\nf :: proc() {for value in Alias {_ = value == value}}\n", .None, false},
		{"package p\nE :: enum {A, B}\nf :: proc() {for value in Distinct {_ = value == value}}\n", .None, false},
		{"package p\nE :: enum {A, B}\nf :: proc() {for _, index in E {_ = index}}\n", .None, false},
		{"package p\nE :: enum {A, B}\nf :: proc() {for value in E {value = .A}}\n", .Uncovered_Construct, false},
		{"package p\nE :: enum {A, B}\nf :: proc() {for value in E {_ = value}; _ = value}\n", .Uncovered_Construct, false},
		{"package p\nE :: enum {A, B}\nf :: proc() {for value in E {_ = value}}\n", .Uncovered_Construct, true},
	}) {
		bundle := check_text("input.odin", example.text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil && !bundle.has_errors) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		enum_node, block := syntax.Node_ID(0), syntax.Node_ID(0)
		for node, i in nodes {
			if node.kind == .Enum_Type {enum_node = syntax.Node_ID(i + 1)}
			if node.kind == .Block_Statement && block == 0 {block = syntax.Node_ID(i + 1)}
		}
		if !testing.expect(t, enum_node != 0 && block != 0) {return}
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
		if !testing.expect_value(t, enum_error, semantic.Error.None) ||
		   !testing.expect_value(t, enum_operand.mode, semantic.Addressing_Mode.Type) {return}
		if example.legacy {
			integer, _ := semantic.artifact_integer(artifact, true, 64)
			members, _ := semantic.artifact_scope(artifact, scope, .Block)
			enum_operand.type, enum_error = semantic.artifact_enum(artifact, members, integer)
			if !testing.expect_value(t, enum_error, semantic.Error.None) {return}
		}
		_, symbol_error := semantic.artifact_symbol(artifact, "E", scope, .Type_Name, enum_operand.type, false, {})
		if !testing.expect_value(t, symbol_error, semantic.Error.None) {return}
		alias, alias_error := semantic.artifact_alias(artifact, enum_operand.type)
		distinct_type, distinct_error := semantic.artifact_distinct(artifact, enum_operand.type)
		if !testing.expect(t, alias_error == .None && distinct_error == .None) {return}
		_, alias_error = semantic.artifact_symbol(artifact, "Alias", scope, .Type_Name, alias, false, {})
		_, distinct_error = semantic.artifact_symbol(artifact, "Distinct", scope, .Type_Name, distinct_type, false, {})
		if !testing.expect(t, alias_error == .None && distinct_error == .None) {return}
		input.node = block
		got := semantic.check_retained_statement(input, &report)
		testing.expectf(t, got == example.error, "%q: got %v, wanted %v (uncovered %v %v)", example.text, got, example.error, report.first_kind, report.first)
	}
}
