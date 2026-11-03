package driver

import "../parser"
import "../syntax"
import "../literal"
import "../diagnostic"
import "core:testing"

@(test)
type_directive_signature_and_body_literals_keep_independent_artifacts_and_storage :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "proc(#no_alias x:#simd [0x4]f32)->#row_major matrix[0x2,0x3]f32 {a:=0x20;_=a}", &p) {return}
	testing.expect(t, !p.result.has_errors)
	testing.expect_value(t, p.result.region_count, 1)
	storage: [4][8]u8
	values: [4]literal.Number
	count, directives, prefixes := 0, 0, 0
	body_region: syntax.Node
	for node in p.nodes[:p.result.node_count] {
		if node.kind == .Region {body_region = node}
		if node.kind == .Parameter_Prefix {prefixes += 1}
		if node.kind == .Type_Directive {
			directives += 1
			hash, _ := syntax.token(p.tree, node.tokens.start)
			testing.expect_value(t, hash.span, p.raw[int(hash.origin)].span)
		}
		if node.kind != .Literal_Expression {continue}
		if !testing.expect(t, count < len(values)) {return}
		token, _ := syntax.token(p.tree, node.tokens.start)
		decoded, error := literal.decode_number(p.snapshot, p.raw[int(token.origin)], storage[count][:])
		if !testing.expect_value(t, error, literal.Error.None) {return}
		testing.expect(t, !decoded.has_errors)
		values[count] = decoded.number
		count += 1
	}
	file, _ := syntax.node(p.tree, 1)
	nodes: [128]syntax.Node
	messages: [16]diagnostic.Message
	body, error := parser.parse_body(p.snapshot, p.tokens[:int(file.tokens.end)], body_region.tokens, p.workspace, p.result.has_errors, nodes[:], messages[:])
	if !testing.expect_value(t, error, parser.Expression_Error.None) {return}
	testing.expect(t, !body.has_errors)
	testing.expect_value(t, body.region_count, 0)
	tree, tree_error := syntax.create_tree(p.snapshot, p.tokens[:int(file.tokens.end)], nodes[:body.node_count], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	for node in nodes[:body.node_count] {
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
	testing.expect_value(t, retained.span, body_region.span)
	testing.expect_value(t, retained.tokens, body_region.tokens)
	testing.expect_value(t, count, 4)
	testing.expect_value(t, directives, 2)
	testing.expect_value(t, prefixes, 1)
	expected := [?]u8{4, 2, 3, 2}
	for value, index in values {
		testing.expect_value(t, value.base, u8(16))
		testing.expect_value(t, value.digits[0], expected[index])
	}
	testing.expect_value(t, values[3].digits[1], u8(0))
}

@(test)
type_directive_constructor_grammar_does_not_discharge_bound_literal_diagnostics :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "#simd [0b2]f32", &p) {return}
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
