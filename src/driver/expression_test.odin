package driver

import "../source"
import "../lexer"
import "../parser"
import "../syntax"
import "../literal"
import "../diagnostic"
import "core:testing"

@(private="package")
Expression_Pipeline :: struct {
	snapshot: source.Snapshot,
	workspace: parser.Expression_Workspace,
	tree: syntax.Tree,
	raw: [128]lexer.Token,
	tokens: [128]parser.Input_Token,
	nodes: [128]syntax.Node,
	result: parser.Expression_Result,
}

@(private="package")
destroy_expression_pipeline :: proc(p: ^Expression_Pipeline) {
	syntax.destroy_tree(&p.tree)
	parser.destroy_expression_workspace(&p.workspace)
	source.destroy_snapshot(&p.snapshot)
}

@(private="package", require_results)
expression_pipeline :: proc(t: ^testing.T, text: string, p: ^Expression_Pipeline) -> bool {
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return false}
	p.snapshot = snapshot
	messages: [128]diagnostic.Message
	lexical, lexical_error := lexer.scan(snapshot, p.raw[:], messages[:])
	if !testing.expect_value(t, lexical_error, lexer.Error.None) {return false}
	input, input_error := parser.normalize_input(snapshot, p.raw[:lexical.token_count], p.tokens[:], messages[:])
	if !testing.expect_value(t, input_error, parser.Input_Error.None) {return false}
	end := input.token_count - 1
	if end > 0 && p.tokens[end - 1].synthetic {end -= 1}
	workspace, workspace_error := parser.create_expression_workspace(max(1, end), context.allocator)
	if !testing.expect_value(t, workspace_error, parser.Expression_Error.None) {return false}
	p.workspace = workspace
	result, parse_error := parser.parse_expression(snapshot, p.tokens[:input.token_count], {0, syntax.Token_Index(end)}, workspace, lexical.has_errors || input.has_errors, false, p.nodes[:], messages[:])
	if !testing.expect_value(t, parse_error, parser.Expression_Error.None) {return false}
	p.result = result
	tree, tree_error := syntax.create_tree(snapshot, p.tokens[:input.token_count], p.nodes[:result.node_count], context.allocator)
	p.tree = tree
	return testing.expect_value(t, tree_error, syntax.Error.None)
}

@(test)
exact_literal_digits_use_caller_storage_and_keep_raw_provenance :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "combine(0x20 /* gap */ + 1.25e-3)", &p) {return}
	testing.expect(t, !p.result.has_errors)
	testing.expect_value(t, p.result.region_count, 0)
	storage: [2][64]u8
	values: [2]literal.Number
	spans: [2]source.Span
	count := 0
	for node in p.nodes[:p.result.node_count] {
		if node.kind != .Literal_Expression {continue}
		token, token_error := syntax.token(p.tree, node.tokens.start)
		if !testing.expect_value(t, token_error, syntax.Error.None) {return}
		raw := p.raw[int(token.origin)]
		testing.expect_value(t, raw.span, node.span)
		testing.expect_value(t, raw.kind, token.kind)
		if !testing.expect(t, count < len(values)) {return}
		decoded, error := literal.decode_number(p.snapshot, raw, storage[count][:])
		if !testing.expect_value(t, error, literal.Error.None) {return}
		testing.expect(t, !decoded.has_errors)
		values[count] = decoded.number
		spans[count] = raw.span
		count += 1
	}
	destroy_expression_pipeline(&p)
	if !testing.expect_value(t, count, 2) {return}
	testing.expect_value(t, values[0].base, u8(16))
	testing.expect_value(t, values[0].digits[0], u8(2))
	testing.expect_value(t, values[0].digits[1], u8(0))
	testing.expect_value(t, values[1].fraction_digits, u64(2))
	testing.expect(t, values[1].exponent_negative)
	testing.expect_value(t, values[1].exponent_digits[0], u8(3))
	testing.expect_value(t, spans[0], source.Span{1, 8, 12})
	testing.expect(t, spans[1].start > spans[0].end)
}

@(test)
decoded_text_lives_in_caller_memory_after_syntax_and_source_release :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "\"a\\x00b\"", &p) {return}
	testing.expect(t, !p.result.has_errors)
	node, _ := syntax.node(p.tree, p.result.expression)
	token, _ := syntax.token(p.tree, node.tokens.start)
	storage: [8]u8
	decoded, error := literal.decode_text(p.snapshot, p.raw[int(token.origin)], storage[:])
	testing.expect_value(t, error, literal.Error.None)
	testing.expect(t, !decoded.has_errors)
	destroy_expression_pipeline(&p)
	testing.expect_value(t, decoded.byte_count, 3)
	testing.expect_value(t, string(storage[:decoded.byte_count]), "a\x00b")
}

@(test)
literal_value_errors_prevent_success_after_expression_grammar_succeeds :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "0b2", &p) {return}
	testing.expect(t, !p.result.has_errors)
	testing.expect_value(t, p.result.region_count, 0)
	node, _ := syntax.node(p.tree, p.result.expression)
	token, _ := syntax.token(p.tree, node.tokens.start)
	value, error := literal.measure_number(p.snapshot, p.raw[int(token.origin)])
	testing.expect_value(t, error, literal.Error.None)
	testing.expect(t, value.has_errors)
	testing.expect_value(t, value.diagnostic.code, "LIT001")
	testing.expect_value(t, value.diagnostic.primary, node.span)
}
