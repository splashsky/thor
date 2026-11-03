package driver

import "../source"
import "../lexer"
import "../parser"
import "../syntax"
import "../literal"
import "../diagnostic"
import "core:testing"

@(test)
file_when_conditions_and_branch_values_compose_through_driver_ranges :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input", "package main\nwhen 1 + 1 == 2 {\nv :: 0x7\n}\n", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	raw: [256]lexer.Token
	tokens: [256]parser.Input_Token
	nodes: [256]syntax.Node
	messages: [64]diagnostic.Message
	parse_text: [8192]u8
	lexical, lexical_error := lexer.scan(snapshot, raw[:], messages[:])
	if !testing.expect_value(t, lexical_error, lexer.Error.None) {return}
	input, input_error := parser.normalize_input(snapshot, raw[:lexical.token_count], tokens[:], messages[:])
	if !testing.expect_value(t, input_error, parser.Input_Error.None) {return}
	outlined, outline_error := parser.parse_file(snapshot, raw[:lexical.token_count], tokens[:input.token_count], nodes[:], messages[:], nil, parse_text[:], decode_parser_text, context.allocator)
	if !testing.expect_value(t, outline_error, parser.Expression_Error.None) {return}
	testing.expect(t, !outlined.has_errors)
	outline, tree_error := syntax.create_tree(snapshot, tokens[:input.token_count], nodes[:outlined.node_count], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&outline)
	whens, conditions, blocks, declarations := 0, 0, 0, 0
	cond_region := syntax.Node{kind = .Invalid}
	decl_region := syntax.Node{kind = .Invalid}
	for node in nodes[:outlined.node_count] {
		#partial switch node.kind {
		case .When_Statement:
			whens += 1
		case .Condition:
			conditions += 1
		case .Block_Statement:
			blocks += 1
		case .Value_Declaration:
			declarations += 1
		case .Value_Region:
			if node.parent != 0 {
				parent := nodes[int(node.parent) - 1]
				if parent.kind == .Condition {
					cond_region = node
				} else if parent.kind == .Value_Declaration {
					decl_region = node
				}
			}
		}
	}
	testing.expect_value(t, whens, 1)
	testing.expect_value(t, conditions, 1)
	testing.expect_value(t, blocks, 1)
	testing.expect_value(t, declarations, 1)
	testing.expect(t, cond_region.kind == .Value_Region)
	testing.expect(t, decl_region.kind == .Value_Region)
	workspace, workspace_error := parser.create_expression_workspace(input.token_count, context.allocator)
	if !testing.expect_value(t, workspace_error, parser.Expression_Error.None) {return}
	defer parser.destroy_expression_workspace(&workspace)
	condition, condition_error := parser.parse_expression(snapshot, tokens[:input.token_count], cond_region.tokens, workspace, outlined.has_errors, false, nodes[:], messages[:])
	if !testing.expect_value(t, condition_error, parser.Expression_Error.None) {return}
	testing.expect(t, !condition.has_errors)
	testing.expect(t, condition.expression != 0)
	testing.expect_value(t, condition.region_count, 0)
	condition_tree, condition_tree_error := syntax.create_tree(snapshot, tokens[:input.token_count], nodes[:condition.node_count], context.allocator)
	if !testing.expect_value(t, condition_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&condition_tree)
	value, value_error := parser.parse_expression(snapshot, tokens[:input.token_count], decl_region.tokens, workspace, outlined.has_errors || condition.has_errors, false, nodes[:], messages[:])
	if !testing.expect_value(t, value_error, parser.Expression_Error.None) {return}
	testing.expect(t, !value.has_errors)
	testing.expect(t, value.expression != 0)
	value_tree, value_tree_error := syntax.create_tree(snapshot, tokens[:input.token_count], nodes[:value.node_count], context.allocator)
	if !testing.expect_value(t, value_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&value_tree)
	storage: [1][8]u8
	values := 0
	for node in nodes[:value.node_count] {
		if node.kind != .Literal_Expression {continue}
		token, _ := syntax.token(value_tree, node.tokens.start)
		original := raw[int(token.origin)]
		testing.expect_value(t, original.span, node.span)
		decoded, literal_error := literal.decode_number(snapshot, original, storage[values][:])
		if !testing.expect_value(t, literal_error, literal.Error.None) {return}
		testing.expect(t, !decoded.has_errors)
		testing.expect_value(t, decoded.number.base, u8(16))
		testing.expect_value(t, decoded.number.digits[0], u8(7))
		values += 1
	}
	testing.expect_value(t, values, 1)
}
