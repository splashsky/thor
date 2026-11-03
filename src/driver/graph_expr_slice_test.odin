package driver

import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3expr_string_slice.
@(test)
retained_constant_string_slices_preserve_bounds :: proc(t: ^testing.T) {
	bundle := check_text("input.odin", "package p\na :: \"hello\"[1:4]\nb :: \"hello\"[:2]\nc :: \"hello\"[2:]\nd :: \"hello\"[:]\ne :: \"hello\"[4:2]\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
	scope, _ := semantic.artifact_scope(artifact, 0, .Package)
	view, view_error := source.view(bundle.snapshot)
	if !testing.expect_value(t, view_error, source.Error.None) {return}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, snapshot = bundle.snapshot,
		description = default_check_description(), scratch = context.allocator,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
	}
	found := 0
	for node, i in nodes {
		if node.kind != .Slice_Expression {continue}
		spelling := view.text[int(node.span.start):int(node.span.end)]
		input.node = syntax.Node_ID(i + 1)
		report: semantic.Uncovered_Report
		value, error := semantic.check_retained_expression(input, &report)
		expected: string
		switch spelling {
		case "\"hello\"[1:4]": expected = "\"ell\""
		case "\"hello\"[:2]": expected = "\"he\""
		case "\"hello\"[2:]": expected = "\"llo\""
		case "\"hello\"[:]": expected = "\"hello\""
		case "\"hello\"[4:2]":
			testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
			found += 1
			continue
		case:
			testing.expect(t, false)
			continue
		}
		if !testing.expect_value(t, error, semantic.Error.None) {return}
		testing.expect_value(t, value.mode, semantic.Addressing_Mode.Constant)
		testing.expect_value(t, value.provenance, syntax.Node_Ref{input.node, node.span})
		buffer: [32]u8
		formatted, format_error := semantic.retained_exact_format(checker, value.exact, 36, buffer[:], context.allocator)
		testing.expect_value(t, format_error, semantic.Error.None)
		testing.expect_value(t, formatted, expected)
		found += 1
	}
	testing.expect_value(t, found, 5)
}
