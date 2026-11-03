package driver

import "../parser"
import "../syntax"
import "../literal"
import "../diagnostic"
import "core:testing"

@(test)
unroll_body_artifacts_preserve_argument_bound_and_body_literal_ownership :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "proc(){#unroll(0x2) for value,index in 0x0..<0x3 {n:=0x20;_=n}}", &p) {return}
	testing.expect(t, !p.result.has_errors)
	testing.expect_value(t, p.result.region_count, 1)
	region: syntax.Node
	for node in p.nodes[:p.result.node_count] {if node.kind == .Region {region = node}}
	file, _ := syntax.node(p.tree, 1)
	nodes: [128]syntax.Node
	messages: [16]diagnostic.Message
	body, error := parser.parse_body(p.snapshot, p.tokens[:int(file.tokens.end)], region.tokens, p.workspace, p.result.has_errors, nodes[:], messages[:])
	if !testing.expect_value(t, error, parser.Expression_Error.None) {return}
	testing.expect(t, !body.has_errors)
	testing.expect_value(t, body.region_count, 0)
	tree, tree_error := syntax.create_tree(p.snapshot, p.tokens[:int(file.tokens.end)], nodes[:body.node_count], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	storage: [4][8]u8
	values: [4]literal.Number
	count, unrolls, ordinary := 0, 0, 0
	for node in nodes[:body.node_count] {
		if node.kind == .Unroll_For_Statement {
			unrolls += 1
			token, _ := syntax.token(tree, node.tokens.start)
			testing.expect_value(t, token.span, p.raw[int(token.origin)].span)
		}
		if node.kind == .Range_For_Statement {ordinary += 1}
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
	testing.expect_value(t, unrolls, 1)
	testing.expect_value(t, ordinary, 0)
	testing.expect_value(t, count, 4)
	expected := [?]u8{2, 0, 3, 2}
	for value, i in values {
		testing.expect_value(t, value.base, u8(16))
		testing.expect_value(t, value.digits[0], expected[i])
	}
	testing.expect_value(t, values[3].digits[1], u8(0))
}

@(test)
unroll_grammar_cannot_discharge_argument_literal_findings :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "proc(){#unroll(0b2) for in 0..<2 {}}", &p) {return}
	region: syntax.Node
	for node in p.nodes[:p.result.node_count] {if node.kind == .Region {region = node}}
	file, _ := syntax.node(p.tree, 1)
	nodes: [64]syntax.Node
	messages: [8]diagnostic.Message
	body, error := parser.parse_body(p.snapshot, p.tokens[:int(file.tokens.end)], region.tokens, p.workspace, p.result.has_errors, nodes[:], messages[:])
	if !testing.expect_value(t, error, parser.Expression_Error.None) {return}
	testing.expect(t, !body.has_errors)
	testing.expect_value(t, body.region_count, 0)
	failures := 0
	for node in nodes[:body.node_count] {
		if node.kind != .Literal_Expression {continue}
		token := p.tokens[int(node.tokens.start)]
		decoded, literal_error := literal.measure_number(p.snapshot, p.raw[int(token.origin)])
		testing.expect_value(t, literal_error, literal.Error.None)
		if decoded.has_errors {
			testing.expect_value(t, decoded.diagnostic.primary.start, node.span.start)
			testing.expect_value(t, decoded.diagnostic.primary.end, node.span.start)
			failures += 1
		}
	}
	testing.expect_value(t, failures, 1)
}
