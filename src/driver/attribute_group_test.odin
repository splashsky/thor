package driver

import "../source"
import "../lexer"
import "../parser"
import "../syntax"
import "../literal"
import "../diagnostic"
import "core:testing"

@(test)
attribute_group_regions_publish_distinct_grammar_artifacts_and_owned_values :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input", "package main\n@(custom = proc(x: $T) where T == int { return x }, other = 0x7)\nv : int = 1\n", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	raw: [256]lexer.Token
	tokens: [256]parser.Input_Token
	nodes: [256]syntax.Node
	messages: [64]diagnostic.Message
	scratch: [256]syntax.Token_Index
	lexical, lexical_error := lexer.scan(snapshot, raw[:], messages[:])
	if !testing.expect_value(t, lexical_error, lexer.Error.None) {return}
	input, input_error := parser.normalize_input(snapshot, raw[:lexical.token_count], tokens[:], messages[:])
	if !testing.expect_value(t, input_error, parser.Input_Error.None) {return}
	outlined, outline_error := parser.outline(snapshot, tokens[:input.token_count], scratch[:], lexical.has_errors || input.has_errors, nodes[:], messages[:])
	if !testing.expect_value(t, outline_error, parser.Outline_Error.None) {return}
	testing.expect(t, !outlined.has_errors)
	outline, tree_error := syntax.create_tree(snapshot, tokens[:input.token_count], nodes[:outlined.node_count], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&outline)
	region := syntax.Node{kind = .Invalid}
	for node in nodes[:outlined.node_count] {
		if node.kind != .Region {continue}
		if nodes[int(node.parent) - 1].kind != .Attribute_Group {continue}
		region = node
	}
	testing.expect(t, region.kind == .Region)
	workspace, workspace_error := parser.create_expression_workspace(input.token_count, context.allocator)
	if !testing.expect_value(t, workspace_error, parser.Expression_Error.None) {return}
	defer parser.destroy_expression_workspace(&workspace)
	result, error := parser.parse_attribute_group(snapshot, tokens[:input.token_count], region.tokens, workspace, outlined.has_errors, nodes[:], messages[:])
	if !testing.expect_value(t, error, parser.Expression_Error.None) {return}
	testing.expect(t, !result.has_errors)
	testing.expect_value(t, result.region_count, 1)
	tree, creation_error := syntax.create_tree(snapshot, tokens[:input.token_count], nodes[:result.node_count], context.allocator)
	if !testing.expect_value(t, creation_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	group, _ := syntax.node(tree, result.group)
	testing.expect_value(t, group.kind, syntax.Kind.Attribute_Argument_List)
	testing.expect_value(t, group.tokens, region.tokens)
	testing.expect_value(t, group.span, region.span)
	entries, values := 0, 0
	storage: [1][8]u8
	for node in nodes[:result.node_count] {
		if node.kind == .Attribute_Entry {entries += 1}
		if node.kind != .Literal_Expression {continue}
		token, _ := syntax.token(tree, node.tokens.start)
		original := raw[int(token.origin)]
		testing.expect_value(t, original.span, node.span)
		decoded, literal_error := literal.decode_number(snapshot, original, storage[values][:])
		if !testing.expect_value(t, literal_error, literal.Error.None) {return}
		testing.expect(t, !decoded.has_errors)
		testing.expect_value(t, decoded.number.base, u8(16))
		testing.expect_value(t, decoded.number.digits[0], u8(7))
		values += 1
	}
	testing.expect_value(t, entries, 2)
	testing.expect_value(t, values, 1)
}
