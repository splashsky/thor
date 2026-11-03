package driver

import "../source"
import "../lexer"
import "../parser"
import "../syntax"
import "../literal"
import "../diagnostic"
import "core:testing"

@(test)
foreign_outline_regions_publish_distinct_grammar_artifacts_and_owned_path_bytes :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input", "package main\n@() foreign import lib {\"system:a\\x00b\", `system:c`}\n@() foreign lib {f::proc() ---}\n", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	raw: [128]lexer.Token
	tokens: [128]parser.Input_Token
	nodes: [128]syntax.Node
	messages: [32]diagnostic.Message
	parse_text: [8192]u8
	lexical, lexical_error := lexer.scan(snapshot, raw[:], messages[:])
	if !testing.expect_value(t, lexical_error, lexer.Error.None) {return}
	input, input_error := parser.normalize_input(snapshot, raw[:lexical.token_count], tokens[:], messages[:])
	if !testing.expect_value(t, input_error, parser.Input_Error.None) {return}
	outlined, outline_error := parser.parse_file(snapshot, raw[:lexical.token_count], tokens[:input.token_count], nodes[:], messages[:], parse_text[:], decode_parser_text, context.allocator)
	if !testing.expect_value(t, outline_error, parser.Expression_Error.None) {return}
	testing.expect(t, !outlined.has_errors)
	outline, tree_error := syntax.create_tree(snapshot, tokens[:input.token_count], nodes[:outlined.node_count], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&outline)
	regions: [2]syntax.Node
	region_count := 0
	for node in nodes[:outlined.node_count] {
		if node.kind != .Region {continue}
		if !testing.expect(t, region_count < len(regions)) {return}
		testing.expect_value(t, nodes[int(node.parent) - 1].kind, syntax.Kind.Attributed_Declaration)
		regions[region_count] = node
		region_count += 1
	}
	if !testing.expect_value(t, region_count, 2) {return}
	workspace, workspace_error := parser.create_expression_workspace(input.token_count, context.allocator)
	if !testing.expect_value(t, workspace_error, parser.Expression_Error.None) {return}
	defer parser.destroy_expression_workspace(&workspace)
	trees: [2]syntax.Tree
	defer for &tree in trees {syntax.destroy_tree(&tree)}
	results: [2]parser.Foreign_Result
	declarations: [2]syntax.Node
	storage: [2][32]u8
	lengths: [2]int
	decoded_count, bodies := 0, 0
	for region, index in regions {
		result, error := parser.parse_foreign(snapshot, tokens[:input.token_count], region.tokens, workspace, outlined.has_errors, nodes[:], messages[:])
		if !testing.expect_value(t, error, parser.Expression_Error.None) {return}
		testing.expect(t, !result.has_errors)
		testing.expect_value(t, result.region_count, index)
		results[index] = result
		tree, creation_error := syntax.create_tree(snapshot, tokens[:input.token_count], nodes[:result.node_count], context.allocator)
		if !testing.expect_value(t, creation_error, syntax.Error.None) {return}
		trees[index] = tree
		declarations[index], _ = syntax.node(tree, result.declaration)
		testing.expect_value(t, declarations[index].tokens, region.tokens)
		testing.expect_value(t, declarations[index].span, region.span)
		for node in nodes[:result.node_count] {
			if node.kind == .Foreign_Body_Region {bodies += 1}
			if node.kind != .Literal_Expression {continue}
			if !testing.expect(t, decoded_count < len(storage)) {return}
			token, _ := syntax.token(tree, node.tokens.start)
			original := raw[int(token.origin)]
			testing.expect_value(t, original.span, node.span)
			decoded, literal_error := literal.decode_text(snapshot, original, storage[decoded_count][:])
			if !testing.expect_value(t, literal_error, literal.Error.None) {return}
			testing.expect(t, !decoded.has_errors)
			lengths[decoded_count] = decoded.byte_count
			decoded_count += 1
		}
	}
	syntax.destroy_tree(&outline)
	parser.destroy_expression_workspace(&workspace)
	source.destroy_snapshot(&snapshot)
	for tree, index in trees {
		retained, error := syntax.node(tree, results[index].declaration)
		testing.expect_value(t, error, syntax.Error.None)
		testing.expect_value(t, retained, declarations[index])
	}
	testing.expect_value(t, bodies, 1)
	testing.expect_value(t, decoded_count, 2)
	testing.expect_value(t, string(storage[0][:lengths[0]]), "system:a\x00b")
	testing.expect_value(t, string(storage[1][:lengths[1]]), "system:c")
}

@(test)
foreign_path_grammar_does_not_discharge_literal_value_diagnostics :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input", "foreign import lib \"system:a\\U00110000\"", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	raw: [64]lexer.Token
	tokens: [64]parser.Input_Token
	nodes: [64]syntax.Node
	messages: [16]diagnostic.Message
	lexical, lexical_error := lexer.scan(snapshot, raw[:], messages[:])
	if !testing.expect_value(t, lexical_error, lexer.Error.None) {return}
	input, input_error := parser.normalize_input(snapshot, raw[:lexical.token_count], tokens[:], messages[:])
	if !testing.expect_value(t, input_error, parser.Input_Error.None) {return}
	end := input.token_count - 1
	if tokens[end - 1].synthetic {end -= 1}
	workspace, workspace_error := parser.create_expression_workspace(input.token_count, context.allocator)
	if !testing.expect_value(t, workspace_error, parser.Expression_Error.None) {return}
	defer parser.destroy_expression_workspace(&workspace)
	result, error := parser.parse_foreign(snapshot, tokens[:input.token_count], {0, syntax.Token_Index(end)}, workspace, lexical.has_errors || input.has_errors, nodes[:], messages[:])
	if !testing.expect_value(t, error, parser.Expression_Error.None) {return}
	testing.expect(t, !result.has_errors)
	testing.expect_value(t, result.region_count, 0)
	count := 0
	for node in nodes[:result.node_count] {
		if node.kind != .Literal_Expression {continue}
		value, literal_error := literal.measure_text(snapshot, raw[int(tokens[int(node.tokens.start)].origin)])
		testing.expect_value(t, literal_error, literal.Error.None)
		testing.expect(t, value.has_errors)
		testing.expect_value(t, value.diagnostic.primary, source.Span{node.span.file, node.span.start, node.span.start})
		testing.expect_value(t, value.diagnostic.message, "Syntax Error: Invalid string literal")
		count += 1
	}
	testing.expect_value(t, count, 1)
}
