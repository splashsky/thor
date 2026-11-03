package driver

import "../source"
import "../lexer"
import "../parser"
import "../syntax"
import "../literal"
import "../diagnostic"
import "core:testing"

@(test)
foreign_file_tree_retains_declarations_and_owned_path_bytes :: proc(t: ^testing.T) {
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
	parsed, parse_error := parser.parse_file(snapshot, raw[:lexical.token_count], tokens[:input.token_count], nodes[:], messages[:], nil, parse_text[:], decode_parser_text, context.allocator)
	if !testing.expect_value(t, parse_error, parser.Expression_Error.None) {return}
	testing.expect(t, !parsed.has_errors)
	tree, tree_error := syntax.create_tree(snapshot, tokens[:input.token_count], nodes[:parsed.node_count], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	declarations: [2]syntax.Node
	ids: [2]syntax.Node_ID
	declaration_count, bodies, decoded_count := 0, 0, 0
	storage: [2][32]u8
	lengths: [2]int
	for node, i in nodes[:parsed.node_count] {
		if node.kind == .Foreign_Import_Declaration || node.kind == .Foreign_Block_Declaration {
			if !testing.expect(t, declaration_count < len(declarations)) {return}
			declarations[declaration_count] = node
			ids[declaration_count] = syntax.Node_ID(i + 1)
			declaration_count += 1
		}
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
	source.destroy_snapshot(&snapshot)
	for declaration, i in declarations {
		retained, error := syntax.node(tree, ids[i])
		testing.expect_value(t, error, syntax.Error.None)
		testing.expect_value(t, retained, declaration)
	}
	testing.expect_value(t, declaration_count, 2)
	testing.expect_value(t, bodies, 1)
	testing.expect_value(t, decoded_count, 2)
	testing.expect_value(t, string(storage[0][:lengths[0]]), "system:a\x00b")
	testing.expect_value(t, string(storage[1][:lengths[1]]), "system:c")
}
