package driver

import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_union_alignment_from_parsed_declarations :: proc(t: ^testing.T) {
	text := "package p\nA :: size_of(union #align(1) {u64, u8})\nB :: size_of(union #no_nil #align(16) {u64, u8})\nC :: size_of(union #align(3) {u64, u8})\nD :: size_of(union #align(16) {})\nE :: size_of(union #align(268435456) {u64, u8})\n"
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
		resolved, resolve_error := semantic.check_retained_builtin(input, semantic.Builtin_ID(semantic.Builtin_Kind.Size_Of), &report)
		if found >= 2 {
			testing.expect_value(t, resolve_error, semantic.Error.Uncovered_Construct)
		} else {
			if !testing.expect_value(t, resolve_error, semantic.Error.None) {return}
			testing.expect_value(t, resolved.mode, semantic.Addressing_Mode.Constant)
			buffer: [32]u8
			value, format_error := semantic.retained_exact_format(checker, resolved.exact, 36, buffer[:], context.allocator)
			testing.expect_value(t, format_error, semantic.Error.None)
			testing.expect_value(t, value, "9" if found == 0 else "16")
		}
		found += 1
	}
	testing.expect_value(t, found, 5)
}
