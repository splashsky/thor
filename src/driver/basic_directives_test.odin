package driver

import "../parser"
import "../syntax"
import "../literal"
import "../diagnostic"
import "core:testing"

@(test)
basic_directive_defaults_and_body_calls_retain_independent_artifacts_and_text :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "proc(path:string=#config(PATH,\"data\"),loc:=#caller_location){#assert(true);bytes:=#load(\"blob\");_=bytes}", &p) {return}
	testing.expect(t, !p.result.has_errors)
	testing.expect_value(t, p.result.region_count, 1)
	storage: [2][16]u8
	lengths: [2]int
	count, directives := 0, 0
	region: syntax.Node
	for node in p.nodes[:p.result.node_count] {
		if node.kind == .Region {region = node}
		if node.kind == .Basic_Directive {directives += 1}
		if node.kind != .Literal_Expression {continue}
		token, _ := syntax.token(p.tree, node.tokens.start)
		decoded, error := literal.decode_text(p.snapshot, p.raw[int(token.origin)], storage[count][:])
		if !testing.expect_value(t, error, literal.Error.None) {return}
		testing.expect(t, !decoded.has_errors)
		lengths[count] = decoded.byte_count
		count += 1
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
	for node in nodes[:body.node_count] {
		if node.kind == .Basic_Directive {
			directives += 1
			token, _ := syntax.token(tree, node.tokens.start)
			testing.expect_value(t, token.span, p.raw[int(token.origin)].span)
		}
		if node.kind != .Literal_Expression {continue}
		if !testing.expect(t, count < len(storage)) {return}
		token, _ := syntax.token(tree, node.tokens.start)
		decoded, literal_error := literal.decode_text(p.snapshot, p.raw[int(token.origin)], storage[count][:])
		if !testing.expect_value(t, literal_error, literal.Error.None) {return}
		testing.expect(t, !decoded.has_errors)
		lengths[count] = decoded.byte_count
		count += 1
	}
	destroy_expression_pipeline(&p)
	retained, _ := syntax.node(tree, body.body)
	testing.expect_value(t, retained.tokens, region.tokens)
	testing.expect_value(t, retained.span, region.span)
	testing.expect_value(t, directives, 4)
	testing.expect_value(t, count, 2)
	testing.expect_value(t, string(storage[0][:lengths[0]]), "data")
	testing.expect_value(t, string(storage[1][:lengths[1]]), "blob")
}

@(test)
basic_directive_grammar_does_not_discharge_literal_or_external_input_validity :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "#load(\"\\U00110000\")", &p) {return}
	testing.expect(t, !p.result.has_errors)
	testing.expect_value(t, p.result.region_count, 0)
	count := 0
	for node in p.nodes[:p.result.node_count] {
		if node.kind != .Literal_Expression {continue}
		token, _ := syntax.token(p.tree, node.tokens.start)
		decoded, error := literal.measure_text(p.snapshot, p.raw[int(token.origin)])
		testing.expect_value(t, error, literal.Error.None)
		testing.expect(t, decoded.has_errors)
		testing.expect_value(t, decoded.diagnostic.primary.file, node.span.file)
		testing.expect(t, decoded.diagnostic.primary.start >= node.span.start)
		count += 1
	}
	testing.expect_value(t, count, 1)
}
