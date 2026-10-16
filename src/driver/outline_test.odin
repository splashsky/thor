package driver

import "../source"
import "../lexer"
import "../parser"
import "../syntax"
import "../literal"
import "../diagnostic"
import "core:testing"

@(test)
file_attribute_regions_compose_with_owned_expression_artifacts_and_literal_buffers :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input", "package main\n@(custom=0x10, maker=proc(){return})\nx:int=0x20\n", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	raw: [128]lexer.Token
	tokens: [128]parser.Input_Token
	nodes: [128]syntax.Node
	messages: [128]diagnostic.Message
	scratch: [128]syntax.Token_Index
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
	workspace, workspace_error := parser.create_expression_workspace(input.token_count, context.allocator)
	if !testing.expect_value(t, workspace_error, parser.Expression_Error.None) {return}
	defer parser.destroy_expression_workspace(&workspace)
	regions: [3]syntax.Node
	region_count, attributes, declarations := 0, 0, 0
	for id := 1; id <= outlined.node_count; id += 1 {
		node, _ := syntax.node(outline, syntax.Node_ID(id))
		if node.kind == .Attribute_Entry {attributes += 1}
		if node.kind == .Value_Declaration {declarations += 1}
		if node.kind != .Value_Region {continue}
		if !testing.expect(t, region_count < len(regions)) {return}
		regions[region_count] = node
		region_count += 1
	}
	if !testing.expect_value(t, region_count, 3) {return}
	trees: [3]syntax.Tree
	defer for &tree in trees {syntax.destroy_tree(&tree)}
	roots: [3]syntax.Node_ID
	retained: [3]syntax.Node
	storage: [2][8]u8
	values: [2]literal.Number
	value_count, body_obligations := 0, 0
	for region, i in regions {
		parsed, error := parser.parse_expression(snapshot, tokens[:input.token_count], region.tokens, workspace, outlined.has_errors, false, nodes[:], messages[:])
		if !testing.expect_value(t, error, parser.Expression_Error.None) {return}
		testing.expect(t, !parsed.has_errors)
		body_obligations += parsed.region_count
		tree, creation_error := syntax.create_tree(snapshot, tokens[:input.token_count], nodes[:parsed.node_count], context.allocator)
		if !testing.expect_value(t, creation_error, syntax.Error.None) {return}
		trees[i], roots[i] = tree, parsed.expression
		retained[i], _ = syntax.node(tree, parsed.expression)
		testing.expect_value(t, retained[i].tokens, region.tokens)
		testing.expect_value(t, retained[i].span, region.span)
		for node in nodes[:parsed.node_count] {
			if node.kind != .Literal_Expression {continue}
			if !testing.expect(t, value_count < len(values)) {return}
			token, _ := syntax.token(tree, node.tokens.start)
			original := raw[int(token.origin)]
			testing.expect_value(t, original.span, node.span)
			decoded, literal_error := literal.decode_number(snapshot, original, storage[value_count][:])
			if !testing.expect_value(t, literal_error, literal.Error.None) {return}
			testing.expect(t, !decoded.has_errors)
			values[value_count] = decoded.number
			value_count += 1
		}
	}
	syntax.destroy_tree(&outline)
	parser.destroy_expression_workspace(&workspace)
	source.destroy_snapshot(&snapshot)
	for tree, i in trees {
		copied, error := syntax.node(tree, roots[i])
		testing.expect_value(t, error, syntax.Error.None)
		testing.expect_value(t, copied, retained[i])
	}
	testing.expect_value(t, attributes, 2)
	testing.expect_value(t, declarations, 1)
	testing.expect_value(t, body_obligations, 1)
	testing.expect_value(t, value_count, 2)
	for value, i in values {
		testing.expect_value(t, value.base, u8(16))
		testing.expect_value(t, value.digits[0], u8(i + 1))
		testing.expect_value(t, value.digits[1], u8(0))
	}
}

@(test)
clean_file_attribute_outlines_do_not_discharge_expression_findings :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input", "package main; @(custom=1 +) x::3", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	raw: [64]lexer.Token
	tokens: [64]parser.Input_Token
	nodes: [64]syntax.Node
	messages: [64]diagnostic.Message
	scratch: [64]syntax.Token_Index
	lexical, lexical_error := lexer.scan(snapshot, raw[:], messages[:])
	if !testing.expect_value(t, lexical_error, lexer.Error.None) {return}
	input, input_error := parser.normalize_input(snapshot, raw[:lexical.token_count], tokens[:], messages[:])
	if !testing.expect_value(t, input_error, parser.Input_Error.None) {return}
	outlined, outline_error := parser.outline(snapshot, tokens[:input.token_count], scratch[:], false, nodes[:], messages[:])
	if !testing.expect_value(t, outline_error, parser.Outline_Error.None) {return}
	testing.expect(t, !outlined.has_errors)
	selected: syntax.Token_Range
	for node in nodes[:outlined.node_count] {
		if node.kind == .Value_Region && nodes[int(node.parent) - 1].kind == .Attribute_Entry {selected = node.tokens}
	}
	workspace, workspace_error := parser.create_expression_workspace(input.token_count, context.allocator)
	if !testing.expect_value(t, workspace_error, parser.Expression_Error.None) {return}
	defer parser.destroy_expression_workspace(&workspace)
	parsed, error := parser.parse_expression(snapshot, tokens[:input.token_count], selected, workspace, false, false, nodes[:], messages[:])
	if !testing.expect_value(t, error, parser.Expression_Error.None) {return}
	testing.expect(t, parsed.has_errors)
	testing.expect_value(t, parsed.diagnostic_count, 1)
	testing.expect_value(t, messages[0].code, "PAR013")
}
