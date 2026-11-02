package driver

import "../source"
import "../lexer"
import "../parser"
import "../syntax"
import "../literal"
import "../diagnostic"
import "core:testing"

@(test)
foreign_body_composition_keeps_scope_provenance_owned_literals_and_nested_body_obligations :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input", "foreign {when false {@(link_name=\"sym\\x00\") f::proc()->int{local:=0x20;return local}} else {g::proc() ---}}", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	raw: [256]lexer.Token
	tokens: [256]parser.Input_Token
	nodes: [256]syntax.Node
	messages: [32]diagnostic.Message
	lexical, lexical_error := lexer.scan(snapshot, raw[:], messages[:])
	if !testing.expect_value(t, lexical_error, lexer.Error.None) {return}
	input, input_error := parser.normalize_input(snapshot, raw[:lexical.token_count], tokens[:], messages[:])
	if !testing.expect_value(t, input_error, parser.Input_Error.None) {return}
	end := input.token_count - 1
	if tokens[end - 1].synthetic {end -= 1}
	workspace, workspace_error := parser.create_expression_workspace(input.token_count, context.allocator)
	if !testing.expect_value(t, workspace_error, parser.Expression_Error.None) {return}
	defer parser.destroy_expression_workspace(&workspace)
	header, header_error := parser.parse_foreign(snapshot, tokens[:input.token_count], {0, syntax.Token_Index(end)}, workspace, lexical.has_errors || input.has_errors, nodes[:], messages[:])
	if !testing.expect_value(t, header_error, parser.Expression_Error.None) {return}
	testing.expect(t, !header.has_errors)
	testing.expect_value(t, header.region_count, 1)
	header_tree, header_tree_error := syntax.create_tree(snapshot, tokens[:input.token_count], nodes[:header.node_count], context.allocator)
	if !testing.expect_value(t, header_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&header_tree)
	selected: syntax.Node
	for node in nodes[:header.node_count] {if node.kind == .Foreign_Body_Region {selected = node}}
	body, body_error := parser.parse_foreign_body(snapshot, tokens[:input.token_count], selected.tokens, workspace, header.has_errors, .File, nodes[:], messages[:])
	if !testing.expect_value(t, body_error, parser.Expression_Error.None) {return}
	testing.expect(t, !body.has_errors)
	testing.expect_value(t, body.scope, parser.Foreign_Body_Scope.File)
	testing.expect_value(t, body.region_count, 1)
	tree, tree_error := syntax.create_tree(snapshot, tokens[:input.token_count], nodes[:body.node_count], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	parsed, _ := syntax.node(tree, body.body)
	testing.expect_value(t, parsed.span, selected.span)
	testing.expect_value(t, parsed.tokens, selected.tokens)
	text: [16]u8
	text_count, foreign_count, when_count := 0, 0, 0
	nested: syntax.Node
	for node in nodes[:body.node_count] {
		if node.kind == .Foreign_Value_Declaration {foreign_count += 1}
		if node.kind == .When_Statement {when_count += 1}
		if node.kind == .Region {nested = node}
		if node.kind != .Literal_Expression {continue}
		token, _ := syntax.token(tree, node.tokens.start)
		original := raw[int(token.origin)]
		testing.expect_value(t, original.span, node.span)
		decoded, literal_error := literal.decode_text(snapshot, original, text[:])
		if !testing.expect_value(t, literal_error, literal.Error.None) {return}
		testing.expect(t, !decoded.has_errors)
		text_count = decoded.byte_count
	}
	procedure, procedure_error := parser.parse_body(snapshot, tokens[:input.token_count], nested.tokens, workspace, body.has_errors, nodes[:], messages[:])
	if !testing.expect_value(t, procedure_error, parser.Expression_Error.None) {return}
	testing.expect(t, !procedure.has_errors)
	testing.expect_value(t, procedure.region_count, 0)
	procedure_tree, procedure_tree_error := syntax.create_tree(snapshot, tokens[:input.token_count], nodes[:procedure.node_count], context.allocator)
	if !testing.expect_value(t, procedure_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&procedure_tree)
	local_count := 0
	digits: [8]u8
	number: literal.Number
	for node in nodes[:procedure.node_count] {
		if node.kind == .Local_Declaration {local_count += 1}
		testing.expect(t, node.kind != .Foreign_Value_Declaration)
		if node.kind != .Literal_Expression {continue}
		token, _ := syntax.token(procedure_tree, node.tokens.start)
		decoded, literal_error := literal.decode_number(snapshot, raw[int(token.origin)], digits[:])
		if !testing.expect_value(t, literal_error, literal.Error.None) {return}
		testing.expect(t, !decoded.has_errors)
		number = decoded.number
	}
	syntax.destroy_tree(&header_tree)
	syntax.destroy_tree(&tree)
	parser.destroy_expression_workspace(&workspace)
	source.destroy_snapshot(&snapshot)
	retained, _ := syntax.node(procedure_tree, procedure.body)
	testing.expect_value(t, retained.span, nested.span)
	testing.expect_value(t, retained.tokens, nested.tokens)
	testing.expect_value(t, foreign_count, 2)
	testing.expect_value(t, when_count, 1)
	testing.expect_value(t, local_count, 1)
	testing.expect_value(t, string(text[:text_count]), "sym\x00")
	testing.expect_value(t, number.base, u8(16))
	testing.expect_value(t, number.digits[0], u8(2))
	testing.expect_value(t, number.digits[1], u8(0))
}

@(test)
foreign_body_placement_is_explicit_and_keeps_prior_source_errors :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input", "{when false {return}}", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	raw: [64]lexer.Token
	tokens: [64]parser.Input_Token
	nodes: [64]syntax.Node
	messages: [16]diagnostic.Message
	lexical, lexical_error := lexer.scan(snapshot, raw[:], messages[:])
	if !testing.expect_value(t, lexical_error, lexer.Error.None) {return}
	input, input_error := parser.normalize_input(snapshot, raw[:lexical.token_count], tokens[:], messages[:])
	if !testing.expect_value(t, input_error, parser.Input_Error.None) {return}
	end := input.token_count - 1
	if tokens[end - 1].synthetic {end -= 1}
	workspace, workspace_error := parser.create_expression_workspace(input.token_count, context.allocator)
	if !testing.expect_value(t, workspace_error, parser.Expression_Error.None) {return}
	defer parser.destroy_expression_workspace(&workspace)
	for scope in ([?]parser.Foreign_Body_Scope{.File, .Procedure, .File, .Procedure}) {
		parsed, error := parser.parse_foreign_body(snapshot, tokens[:input.token_count], {0, syntax.Token_Index(end)}, workspace, false, scope, nodes[:], messages[:])
		if !testing.expect_value(t, error, parser.Expression_Error.None) {return}
		testing.expect_value(t, parsed.scope, scope)
		testing.expect_value(t, parsed.has_errors, scope == .File)
		testing.expect_value(t, parsed.diagnostic_count, 1 if scope == .File else 0)
		if scope == .File {testing.expect_value(t, messages[0].code, "PAR117")}
	}
	inherited, error := parser.measure_foreign_body(snapshot, tokens[:input.token_count], {0, syntax.Token_Index(end)}, workspace, true, .Procedure)
	testing.expect_value(t, error, parser.Expression_Error.None)
	testing.expect(t, inherited.has_errors)
	testing.expect_value(t, inherited.diagnostic_count, 0)
}

@(test)
foreign_type_parse_preserves_scratch_and_warning_policy :: proc(t: ^testing.T) {
	cases := [?]struct {text: string, accepted: bool}{
		{"int", true},
		{"proc(x: int) -> int", true},
		{"struct #align 16 {x: u8}", false},
	}
	for item in cases {
		fixture: Resolve_Fixture
		if !make_resolve_fixture(t, item.text, &fixture) {destroy_resolve_fixture(&fixture); continue}
		end := len(fixture.input) - 1
		if end > 0 && fixture.input[end - 1].synthetic {end -= 1}
		scratch: [512]syntax.Node
		active: [1]syntax.Node
		state := Check_State{snapshot = fixture.snapshot, tokens = fixture.input, workspace = fixture.workspace, nodes = scratch[:], active = active[:]}
		nodes, root, ok := check_foreign_parse_type(&state, {0, syntax.Token_Index(end)})
		testing.expect_value(t, ok, item.accepted)
		testing.expect(t, len(state.active) == 1 && &state.active[0] == &active[0])
		if ok {
			testing.expect(t, root != 0 && int(root) <= len(nodes))
			testing.expect(t, len(nodes) > 0 && &nodes[0] == &scratch[0])
		}
		state.workspace = nil
		_, _, missing_workspace := check_foreign_parse_type(&state, {0, syntax.Token_Index(end)})
		testing.expect(t, !missing_workspace)
		destroy_resolve_fixture(&fixture)
	}
}
