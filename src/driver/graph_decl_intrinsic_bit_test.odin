package driver

import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3builtin_bit_count.
@(test)
retained_intrinsics_route_bit_operations :: proc(t: ^testing.T) {
	text := "package p\n" +
	        "a :: intrinsics.count_ones(1)\n" +
	        "b :: intrinsics.count_zeros(1)\n" +
	        "c :: intrinsics.count_trailing_zeros(1)\n" +
	        "d :: intrinsics.count_leading_zeros(1)\n" +
	        "e :: intrinsics.count_trailing_ones(1)\n" +
	        "f :: intrinsics.count_leading_ones(1)\n" +
	        "g :: intrinsics.reverse_bits(1)\n"
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"},
	                     inspect_package = true, file_id = 1, keep_parsed = true)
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
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	intrinsics, _ := semantic.artifact_scope(artifact, universe, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	description := default_check_description()
	if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, description, {}), semantic.Error.None) {return}
	if !testing.expect_value(t, semantic.retained_initialize_intrinsics(checker, intrinsics), semantic.Error.None) {return}
	_, import_error := semantic.collect_retained_import(checker, file, intrinsics, "intrinsics", {1, 0, 1})
	if !testing.expect_value(t, import_error, semantic.Error.None) {return}
	view, view_error := source.view(bundle.snapshot)
	if !testing.expect_value(t, view_error, source.Error.None) {return}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot,
		description = description, scratch = context.allocator,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
	}
	found := 0
	for node, i in nodes {
		if node.kind != .Call_Expression {continue}
		spelling := view.text[int(node.span.start):int(node.span.end)]
		expected := ""
		reverse := false
		switch spelling {
		case "intrinsics.count_ones(1)", "intrinsics.count_trailing_ones(1)": expected = "1"
		case "intrinsics.count_zeros(1)", "intrinsics.count_leading_zeros(1)": expected = "63"
		case "intrinsics.count_trailing_zeros(1)", "intrinsics.count_leading_ones(1)": expected = "0"
		case "intrinsics.reverse_bits(1)": reverse = true
		case: continue
		}
		input.node = syntax.Node_ID(i + 1)
		report: semantic.Uncovered_Report
		operand, error := semantic.check_retained_expression(input, &report)
		if !testing.expectf(t, error == .None, "%s: %v", spelling, error) {return}
		if reverse {
			testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Value)
		} else {
			testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Constant)
			buffer: [32]u8
			value, format_error := semantic.retained_exact_format(checker, operand.exact, 32, buffer[:], context.allocator)
			testing.expect(t, format_error == .None && value == expected)
		}
		found += 1
	}
	testing.expect_value(t, found, 7)
}
