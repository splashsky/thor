package driver

import "../parser"
import "../syntax"
import "../literal"
import "../diagnostic"
import "core:testing"

@(test)
checking_statement_artifacts_keep_signature_policy_and_literal_ownership_separate :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "proc() #bounds_check {#no_bounds_check {a:=0x20;_=a} #type_assert {b:=0x10;_=b}}", &p) {return}
	testing.expect(t, !p.result.has_errors)
	testing.expect_value(t, p.result.region_count, 1)
	region: syntax.Node
	tags := 0
	for node in p.nodes[:p.result.node_count] {
		if node.kind == .Region {region = node}
		if node.kind == .Procedure_Tag {tags += 1}
	}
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
	storage: [2][8]u8
	values: [2]literal.Number
	count, directives := 0, 0
	for node in nodes[:body.node_count] {
		if node.kind == .Checking_Statement {
			directives += 1
			token, _ := syntax.token(tree, node.tokens.start)
			testing.expect_value(t, token.span, p.raw[int(token.origin)].span)
		}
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
	testing.expect_value(t, tags, 1)
	testing.expect_value(t, directives, 2)
	testing.expect_value(t, count, 2)
	for value, index in values {
		testing.expect_value(t, value.base, u8(16))
		testing.expect_value(t, value.digits[0], u8(2-index))
		testing.expect_value(t, value.digits[1], u8(0))
	}
}

@(test)
checking_policy_grammar_cannot_discharge_literal_findings :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "proc(){#no_bounds_check x:=0b2;_=x}", &p) {return}
	region: syntax.Node
	for node in p.nodes[:p.result.node_count] {if node.kind == .Region {region = node}}
	file, _ := syntax.node(p.tree, 1)
	nodes: [64]syntax.Node
	messages: [8]diagnostic.Message
	body, error := parser.parse_body(p.snapshot, p.tokens[:int(file.tokens.end)], region.tokens, p.workspace, p.result.has_errors, nodes[:], messages[:])
	if !testing.expect_value(t, error, parser.Expression_Error.None) {return}
	testing.expect(t, !body.has_errors)
	testing.expect_value(t, body.region_count, 0)
	count := 0
	for node in nodes[:body.node_count] {
		if node.kind != .Literal_Expression {continue}
		token := p.tokens[int(node.tokens.start)]
		decoded, literal_error := literal.measure_number(p.snapshot, p.raw[int(token.origin)])
		testing.expect_value(t, literal_error, literal.Error.None)
		testing.expect(t, decoded.has_errors)
		testing.expect_value(t, decoded.diagnostic.primary.start, node.span.start)
		testing.expect_value(t, decoded.diagnostic.primary.end, node.span.start)
		count += 1
	}
	testing.expect_value(t, count, 1)
}
