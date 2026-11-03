package driver

import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3decl_config_override.
@(test)
retained_parsed_config_calls_route_to_declaration_helper :: proc(t: ^testing.T) {
	text := "package p\nx :: # config(FEATURE, 1)\ny :: #config(FEATURE, 1)\n"
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
	defer semantic.destroy_retained_checker(&checker)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	scope, _ := semantic.artifact_scope(artifact, universe, .Package)
	description := default_check_description()
	testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, description, {}), semantic.Error.None)
	definitions := [?]semantic.Definition{{"FEATURE", "false"}}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, snapshot = bundle.snapshot,
		description = description, scratch = context.allocator, options = {definitions = definitions[:]},
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
	}
	found := 0
	for node, i in nodes {
		if node.kind != .Call_Expression {continue}
		input.node = syntax.Node_ID(i + 1)
		report: semantic.Uncovered_Report
		value, error := semantic.check_retained_expression(input, &report)
		if !testing.expect_value(t, error, semantic.Error.None) {return}
		testing.expect_value(t, value.mode, semantic.Addressing_Mode.Constant)
		testing.expect_value(t, value.provenance, syntax.Node_Ref{input.node, node.span})
		buffer: [32]u8
		formatted, format_error := semantic.retained_exact_format(checker, value.exact, 32, buffer[:], context.allocator)
		testing.expect_value(t, format_error, semantic.Error.None)
		testing.expect_value(t, formatted, "false")
		found += 1
	}
	testing.expect_value(t, found, 2)
	used, used_error := semantic.retained_definition_used(checker, 0)
	testing.expect_value(t, used_error, semantic.Error.None)
	testing.expect(t, used)
}
