package driver

import "../parser"
import "../syntax"
import "../literal"
import "../diagnostic"
import "core:testing"

@(test)
control_directive_defaults_and_labeled_bodies_keep_independent_artifacts_and_values :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "proc(x:[E]int=#partial [E]int{.a=0x7}){outer: #reverse for v in values {n:=0x20;_=n};#partial switch key{case:}}", &p) {return}
	testing.expect(t, !p.result.has_errors)
	testing.expect_value(t, p.result.region_count, 1)
	region: syntax.Node
	storage: [2][8]u8
	values: [2]literal.Number
	count, partials, controls, labels := 0, 0, 0, 0
	for node in p.nodes[:p.result.node_count] {
		if node.kind == .Region {region = node}
		if node.kind == .Partial_Expression {partials += 1}
		if node.kind != .Literal_Expression {continue}
		token, _ := syntax.token(p.tree, node.tokens.start)
		decoded, error := literal.decode_number(p.snapshot, p.raw[int(token.origin)], storage[count][:])
		if !testing.expect_value(t, error, literal.Error.None) {return}
		testing.expect(t, !decoded.has_errors)
		values[count] = decoded.number
		count += 1
	}
	file, _ := syntax.node(p.tree, 1)
	nodes: [192]syntax.Node
	messages: [16]diagnostic.Message
	body, error := parser.parse_body(p.snapshot, p.tokens[:int(file.tokens.end)], region.tokens, p.workspace, p.result.has_errors, nodes[:], messages[:])
	if !testing.expect_value(t, error, parser.Expression_Error.None) {return}
	testing.expect(t, !body.has_errors)
	testing.expect_value(t, body.region_count, 0)
	tree, tree_error := syntax.create_tree(p.snapshot, p.tokens[:int(file.tokens.end)], nodes[:body.node_count], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	for node in nodes[:body.node_count] {
		if node.kind == .Control_Directive_Statement {
			controls += 1
			token, _ := syntax.token(tree, node.tokens.start)
			testing.expect_value(t, token.span, p.raw[int(token.origin)].span)
		}
		if node.kind == .Labeled_Statement {labels += 1}
		if node.kind != .Literal_Expression {continue}
		if !testing.expect(t, count < len(values)) {return}
		token, _ := syntax.token(tree, node.tokens.start)
		decoded, literal_error := literal.decode_number(p.snapshot, p.raw[int(token.origin)], storage[count][:])
		if !testing.expect_value(t, literal_error, literal.Error.None) {return}
		testing.expect(t, !decoded.has_errors)
		values[count] = decoded.number
		count += 1
	}
	destroy_expression_pipeline(&p)
	retained, _ := syntax.node(tree, body.body)
	testing.expect_value(t, retained.span, region.span)
	testing.expect_value(t, retained.tokens, region.tokens)
	testing.expect_value(t, partials, 1)
	testing.expect_value(t, controls, 2)
	testing.expect_value(t, labels, 1)
	testing.expect_value(t, count, 2)
	testing.expect_value(t, values[0].base, u8(16))
	testing.expect_value(t, values[0].digits[0], u8(7))
	testing.expect_value(t, values[1].digits[0], u8(2))
	testing.expect_value(t, values[1].digits[1], u8(0))
}

@(test)
partial_literal_grammar_does_not_discharge_value_findings :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "#partial [E]int{.a=0b2}", &p) {return}
	testing.expect(t, !p.result.has_errors)
	testing.expect_value(t, p.result.region_count, 0)
	count := 0
	for node in p.nodes[:p.result.node_count] {
		if node.kind != .Literal_Expression {continue}
		token, _ := syntax.token(p.tree, node.tokens.start)
		decoded, error := literal.measure_number(p.snapshot, p.raw[int(token.origin)])
		testing.expect_value(t, error, literal.Error.None)
		testing.expect(t, decoded.has_errors)
		testing.expect_value(t, decoded.diagnostic.primary.start, node.span.start)
		testing.expect_value(t, decoded.diagnostic.primary.end, node.span.start)
		count += 1
	}
	testing.expect_value(t, count, 1)
}
