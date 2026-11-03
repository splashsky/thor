package driver

import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_struct_flags_from_parsed_types :: proc(t: ^testing.T) {
	text := "package p\nA :: size_of(struct #simple {x: f32, y: [2]u32})\nB :: size_of(struct #all_or_none #simple {x: u32})\nC :: size_of(struct #simple {x: string})\n"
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
	description := default_check_description()
	if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, description, {}), semantic.Error.None) {return}
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	scope, _ := semantic.artifact_scope(artifact, pkg, .File)
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 1, snapshot = bundle.snapshot,
		description = description, scratch = context.allocator,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
	}
	found := 0
	for node, i in nodes {
		if node.kind != .Call_Expression {continue}
		input.node = syntax.Node_ID(i + 1)
		report: semantic.Uncovered_Report
		value, value_error := semantic.check_retained_builtin(input, semantic.Builtin_ID(semantic.Builtin_Kind.Size_Of), &report)
		if found == 2 {
			testing.expect_value(t, value_error, semantic.Error.Uncovered_Construct)
		} else {
			if !testing.expect_value(t, value_error, semantic.Error.None) {return}
			buffer: [32]u8
			formatted, format_error := semantic.retained_exact_format(checker, value.exact, 36, buffer[:], context.allocator)
			testing.expect_value(t, format_error, semantic.Error.None)
			testing.expect_value(t, formatted, "12" if found == 0 else "4")
		}
		found += 1
	}
	testing.expect_value(t, found, 3)
}
