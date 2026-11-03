package driver

import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3decl_constant_forward.
@(test)
retained_identifier_uses_declaring_file_and_scope :: proc(t: ^testing.T) {
	first := check_text("a.odin", "package p\nresult :: number + 2\nshadow :: len\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&first)
	second := check_text("b.odin", "package p\nnumber :: 4\nlen :: 7\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 2, keep_parsed = true)
	defer check_free(&second)
	bundles := [?]^Check_Bundle{&first, &second}
	trees: [2]syntax.Tree
	defer for &tree in trees {syntax.destroy_tree(&tree)}
	for bundle, i in bundles {
		if !testing.expect(t, bundle.front_parsed != nil) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		error: syntax.Error
		trees[i], error = syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, error, syntax.Error.None) {return}
	}
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
	defer semantic.destroy_retained_checker(&checker)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	scopes: [2]semantic.Scope_ID
	for &scope in scopes {scope, _ = semantic.artifact_scope(artifact, pkg, .File)}
	description := default_check_description()
	if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, description, {}), semantic.Error.None) {return}
	declarations: [2][2]semantic.Collected_Declaration
	for bundle, i in bundles {
		result, error := semantic.collect_file_declarations(artifact, pkg, scopes[i], bundle.snapshot, trees[i], declarations[i][:])
		if !testing.expect_value(t, error, semantic.Error.None) || !testing.expect_value(t, result.count, 2) {return}
		for declaration in declarations[i] {
			if !testing.expect_value(t, semantic.retained_register_declaration(checker, scopes[i], declaration), semantic.Error.None) {return}
		}
	}
	files := [?]semantic.Retained_Declaration_File{
		{file = 1, scope = scopes[0], snapshot = first.snapshot, tree = trees[0],
		 number_reader = {user_data = &first, decode = graph_decode_number_literal},
		 text_reader = {user_data = &first, decode = graph_decode_text_literal}},
		{file = 2, scope = scopes[1], snapshot = second.snapshot, tree = trees[1],
		 number_reader = {user_data = &second, decode = graph_decode_number_literal},
		 text_reader = {user_data = &second, decode = graph_decode_text_literal}},
	}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = trees[0], scope = scopes[0], snapshot = first.snapshot,
		description = description, scratch = context.allocator, declaration_files = files[:],
		number_reader = files[0].number_reader, text_reader = files[0].text_reader,
	}
	view, view_error := source.view(first.snapshot)
	if !testing.expect_value(t, view_error, source.Error.None) {return}
	nodes := (^Parsed_Unit_Data)(first.front_parsed).file_nodes
	number_node, len_node: syntax.Node_ID
	for node, i in nodes {
		if node.kind != .Identifier_Expression {continue}
		name := view.text[int(node.span.start):int(node.span.end)]
		if name == "number" {number_node = syntax.Node_ID(i + 1)}
		if name == "len" {len_node = syntax.Node_ID(i + 1)}
	}
	if !testing.expect(t, number_node != 0 && len_node != 0) {return}
	report: semantic.Uncovered_Report
	input.node = number_node
	missing := input
	missing.declaration_files = files[:1]
	_, missing_error := semantic.check_retained_expression(missing, &report)
	testing.expect_value(t, missing_error, semantic.Error.Uncovered_Construct)
	buffer: [128]u8
	for example in ([?]struct {node: syntax.Node_ID, symbol: semantic.Symbol_ID, text: string}{
		{number_node, declarations[1][0].symbol, "4"},
		{len_node, declarations[1][1].symbol, "7"},
	}) {
		input.node = example.node
		value, error := semantic.check_retained_expression(input, &report)
		if !testing.expect_value(t, error, semantic.Error.None) {return}
		testing.expect_value(t, value.mode, semantic.Addressing_Mode.Constant)
		testing.expect_value(t, value.symbol, example.symbol)
		node, node_error := syntax.node(input.tree, example.node)
		testing.expect_value(t, node_error, syntax.Error.None)
		testing.expect_value(t, value.provenance, syntax.Node_Ref{example.node, node.span})
		formatted, format_error := semantic.retained_exact_format(checker, value.exact, 36, buffer[:], context.allocator)
		testing.expect_value(t, format_error, semantic.Error.None)
		testing.expect_value(t, formatted, example.text)
		repeated, repeated_error := semantic.check_retained_expression(input, &report)
		testing.expect_value(t, repeated_error, semantic.Error.None)
		testing.expect_value(t, repeated.exact, value.exact)
	}
	value, error := semantic.retained_resolve_declaration(input, declarations[0][0].symbol, &report)
	if !testing.expect_value(t, error, semantic.Error.None) {return}
	formatted, format_error := semantic.retained_exact_format(checker, value.exact, 36, buffer[:], context.allocator)
	testing.expect_value(t, format_error, semantic.Error.None)
	testing.expect_value(t, formatted, "6")
}
