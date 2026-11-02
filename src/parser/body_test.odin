package parser

import "../syntax"
import "../diagnostic"
import "core:testing"

@(test)
statement_missing_separator_reports_previous_end_and_token_kind :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string}{
		{"{a:=1 b:=2}", "Syntax Error: Expected ';', got identifier"},
		{"{a:=1 2}", "Syntax Error: Expected ';', got integer"},
		{"{a:=1 2.3}", "Syntax Error: Expected ';', got float"},
		{"{a:=1 2i}", "Syntax Error: Expected ';', got imaginary"},
		{"{a:=1 'a'}", "Syntax Error: Expected ';', got rune"},
		{"{a:=1 \"a\"}", "Syntax Error: Expected ';', got string"},
		{"{a:=1 return}", "Syntax Error: Expected ';', got return"},
		{"{a:=1 {}}", "Syntax Error: Expected ';', got {"},
	}
	for item in cases {
		f: Expression_Fixture
		if make_expression(t, item.text, &f, body_context = true) {
			testing.expect(t, f.result.has_errors)
			if testing.expect(t, f.result.diagnostic_count > 0) {
				testing.expect_value(t, f.messages[0].message, item.message)
				testing.expect_value(t, f.messages[0].primary.start, u64(5))
				testing.expect_value(t, f.messages[0].primary.end, u64(5))
			}
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
recovered_group_separator_ends_its_statement :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{a := (1 + ); b := 2;}", &f, body_context = true) {return}
	testing.expect(t, f.result.has_errors)
	if testing.expect_value(t, f.result.diagnostic_count, 2) {
		testing.expect_value(t, f.messages[0].code, "PAR013")
		testing.expect_value(t, f.messages[1].code, "PAR015")
	}
}

@(test)
bodies_preserve_blocks_declarations_assignments_and_returns :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{a, b := 1, 2; {a: int = 3; a += b} a, b = b, a; return a, b,}", &f, body_context = true) {return}
	testing.expect(t, !f.result.has_errors)
	testing.expect_value(t, f.result.region_count, 0)
	testing.expect_value(t, f.nodes[1].kind, syntax.Kind.Body_Region)
	root, _ := syntax.node(f.tree, f.result.expression)
	testing.expect_value(t, root.kind, syntax.Kind.Block_Statement)
	child, _ := syntax.first_child(f.tree, f.result.expression)
	for expected in ([?]syntax.Kind{.Local_Declaration, .Block_Statement, .Assignment_Statement, .Return_Statement}) {
		node, _ := syntax.node(f.tree, child)
		testing.expect_value(t, node.kind, expected)
		child, _ = syntax.next_sibling(f.tree, child)
	}
	testing.expect_value(t, child, syntax.Node_ID(0))
}

@(test)
foreign_statements_parse_imports_and_blocks_in_procedure_scope :: proc(t: ^testing.T) {
	for text in ([?]string{"{foreign import lib \"system:example\"}", "{foreign import _ \"system:example\"}", "{foreign import \"system:example\"}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {
			testing.expect(t, f.result.has_errors, text)
			testing.expect_value(t, f.result.region_count, 0)
			found := false
			for message in f.messages[:f.result.diagnostic_count] {
				found = found || message.code == "PAR144" || message.code == "PAR145"
			}
			testing.expect(t, found, text)
		}
		destroy_expression_fixture(&f)
	}
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{foreign lib {f :: proc() ---}; after()}", &f, body_context = true) {return}
	testing.expect(t, !f.result.has_errors)
	testing.expect_value(t, f.result.region_count, 1)
	root, _ := syntax.node(f.tree, f.result.expression)
	testing.expect_value(t, root.kind, syntax.Kind.Block_Statement)
	block, _ := syntax.first_child(f.tree, f.result.expression)
	node, _ := syntax.node(f.tree, block)
	testing.expect_value(t, node.kind, syntax.Kind.Foreign_Block_Declaration)
	name, _ := syntax.first_child(f.tree, block)
	value, _ := syntax.node(f.tree, name)
	testing.expect_value(t, value.kind, syntax.Kind.Operator)
	name, _ = syntax.next_sibling(f.tree, name)
	value, _ = syntax.node(f.tree, name)
	testing.expect_value(t, value.kind, syntax.Kind.Name)
	testing.expect_value(t, expression_text(&f, name), "lib")
	name, _ = syntax.next_sibling(f.tree, name)
	value, _ = syntax.node(f.tree, name)
	testing.expect_value(t, value.kind, syntax.Kind.Foreign_Body_Region)
}

@(test)
local_declarations_distinguish_names_type_and_initializer_roles :: proc(t: ^testing.T) {
	Example :: struct {text: string, children: int}
	examples := [?]Example{
		{"{a, b: int = 1, 2}", 5}, {"{a: int}", 3}, {"{a := 1}", 4},
		{"{a, b: int: 1, 2}", 5}, {"{using a := Point{1}}", 5},
	}
	for example in examples {
		f: Expression_Fixture
		if make_expression(t, example.text, &f, body_context = true) {
			testing.expect(t, !f.result.has_errors)
			declaration, _ := syntax.first_child(f.tree, f.result.expression)
			child, _ := syntax.first_child(f.tree, declaration)
			count := 0
			for child != 0 {
				node, _ := syntax.node(f.tree, child)
				if node.kind == .Name_List {
					name, _ := syntax.first_child(f.tree, child)
					value, _ := syntax.node(f.tree, name)
					testing.expect_value(t, value.kind, syntax.Kind.Name)
					testing.expect_value(t, expression_text(&f, name), "a")
				}
				count += 1
				child, _ = syntax.next_sibling(f.tree, child)
			}
			testing.expect_value(t, count, example.children)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
assignments_retain_both_expression_lists_and_the_written_operator :: proc(t: ^testing.T) {
	for text in ([?]string{"{a, b = right(), left()}", "{items[index()] += value()}", "{a <<= 2}", "{a &&= b}", "{a &~= b}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {
			testing.expect(t, !f.result.has_errors)
			assignment, _ := syntax.first_child(f.tree, f.result.expression)
			left, _ := syntax.first_child(f.tree, assignment)
			op, _ := syntax.next_sibling(f.tree, left)
			right, _ := syntax.next_sibling(f.tree, op)
			lhs, _ := syntax.node(f.tree, left)
			rhs, _ := syntax.node(f.tree, right)
			testing.expect_value(t, lhs.kind, syntax.Kind.Expression_List)
			testing.expect_value(t, rhs.kind, syntax.Kind.Expression_List)
			testing.expect(t, lhs.tokens.end <= rhs.tokens.start)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
return_and_branch_syntax_keeps_values_labels_and_following_statements :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{return first(), second(),; return; break outer; continue loop; fallthrough; effect()}", &f, body_context = true) {return}
	testing.expect(t, !f.result.has_errors)
	child, _ := syntax.first_child(f.tree, f.result.expression)
	texts := [?]string{"return first(), second(),", "return", "break outer", "continue loop", "fallthrough", "effect()"}
	for text in texts {
		testing.expect_value(t, expression_text(&f, child), text)
		child, _ = syntax.next_sibling(f.tree, child)
	}
	testing.expect_value(t, child, syntax.Node_ID(0))
}

@(test)
defer_records_registration_structure_without_choosing_execution_order :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{defer effect(1); defer {effect(2); effect(3)} defer value = compute(); using point}", &f, body_context = true) {return}
	testing.expect(t, !f.result.has_errors)
	child, _ := syntax.first_child(f.tree, f.result.expression)
	for expected in ([?]syntax.Kind{.Expression_Statement, .Block_Statement, .Assignment_Statement}) {
		defer_node, _ := syntax.node(f.tree, child)
		testing.expect_value(t, defer_node.kind, syntax.Kind.Defer_Statement)
		op, _ := syntax.first_child(f.tree, child)
		statement, _ := syntax.next_sibling(f.tree, op)
		value, _ := syntax.node(f.tree, statement)
		testing.expect_value(t, value.kind, expected)
		child, _ = syntax.next_sibling(f.tree, child)
	}
	using_node, _ := syntax.node(f.tree, child)
	testing.expect_value(t, using_node.kind, syntax.Kind.Using_Statement)
}

@(test)
body_newline_policy_retains_statement_boundaries_and_inner_expression_context :: proc(t: ^testing.T) {
	for text in ([?]string{"{x := (1\n+ 2); return x}", "{a, b := 1,\n2\nreturn a, b,\n}", "{{} next()}", "{return\nnext()}", "{defer\nnext()}", "{; ;\n{}}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {testing.expect(t, !f.result.has_errors)}
		destroy_expression_fixture(&f)
	}
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{return\nnext()}", &f, body_context = true) {return}
	first, _ := syntax.first_child(f.tree, f.result.expression)
	op, _ := syntax.first_child(f.tree, first)
	values, _ := syntax.next_sibling(f.tree, op)
	testing.expect_value(t, values, syntax.Node_ID(0))
	next, _ := syntax.next_sibling(f.tree, first)
	testing.expect_value(t, expression_text(&f, next), "next()")
}

@(test)
body_syntax_does_not_guess_semantic_validity_or_remove_unreachable_statements :: proc(t: ^testing.T) {
	for text in ([?]string{"{return; missing()}", "{break unknown; continue unknown; fallthrough}", "{1; 2 + 3}", "{a, b += 1, 2}", "{defer value := unknown()}", "{a: Unknown = 0b2}", "{a, b := multi_result()}", "{value.x := 1}", "{*value := 1}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
			testing.expect_value(t, expression_text(&f, f.result.expression), text)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
body_recovery_preserves_storage_and_reports_source_constraints :: proc(t: ^testing.T) {
	Example :: struct {text, code: string}
	examples := [?]Example{
		{"", "PAR045"}, {"value", "PAR045"}, {"{", "PAR047"},
		{"{a:}", "PAR046"}, {"{a := 1 b := 2}", "PAR048"},
		{"{a, b}", "PAR049"}, {"{a := 1, 2}", "PAR050"},
		{"{a, b :: 1}", "PAR050"}, {"{defer return}", "PAR051"},
		{"{defer defer {}}", "PAR051"}, {"{defer;}", "PAR051"},
		{"{defer}", "PAR051"}, {"{value.x :: 1}", "PAR052"},
		{"{} value", "PAR053"}, {"{a =}", "PAR013"},
		{"{a := 1,}", "PAR013"}, {"{a++}", "PAR017"},
		{"{fallthrough label}", "PAR048"}, {"{)}", "PAR054"},
		{"{[]int{}}", "PAR054"}, {"{.Member}", "PAR054"},
	}
	for example in examples {
		f: Expression_Fixture
		if make_expression(t, example.text, &f, body_context = true) {
			testing.expect(t, f.result.has_errors)
			testing.expect(t, f.result.diagnostic_count > 0)
			testing.expect_value(t, f.messages[0].code, example.code)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
control_and_directive_regions_require_their_enclosing_body_grammar :: proc(t: ^testing.T) {
	for text in ([?]string{"{if #opaque_operand(ready) {effect()}}", "{for #opaque_operand(ready) {break}}", "{#partial #opaque_operand switch value {case: return}}", "{when #opaque_operand(enabled) {effect()}}", "{outer: {#bounds_check #opaque_operand(); break outer}}", "{#bounds_check #opaque_operand()}", "{@(tag) x := #opaque_operand}", "{x := #opaque_operand}", "{a := 1, 2; if #opaque_operand(ready) {}}"}) {
		for prior in ([?]bool{false, true}) {
			f: Expression_Fixture
			if make_expression(t, text, &f, upstream_has_errors = prior, body_context = true) {
				testing.expect_value(t, f.result.has_errors, prior)
				testing.expect_value(t, f.result.region_count, 1)
				testing.expect_value(t, f.result.expression, syntax.Node_ID(0))
				testing.expect_value(t, f.result.diagnostic_count, 0)
				testing.expect_value(t, expression_text(&f, 3), text)
			}
			destroy_expression_fixture(&f)
		}
	}
}

@(test)
bodies_keep_nested_procedure_regions_and_propagate_prior_findings :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{first :: proc() {}; second := proc() {return}; first()}", &f, upstream_has_errors = true, body_context = true) {return}
	testing.expect(t, f.result.has_errors)
	testing.expect_value(t, f.result.diagnostic_count, 0)
	testing.expect_value(t, f.result.region_count, 2)
	count := 0
	for node in f.nodes[:f.result.node_count] {if node.kind == .Region {count += 1}}
	testing.expect_value(t, count, f.result.region_count)
}

@(test)
body_publication_validates_inputs_and_is_atomic_across_workspace_reuse :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{a := 1 b := 2}", &f, body_context = true) {return}
	nodes := make([]syntax.Node, f.result.node_count)
	defer delete(nodes)
	nodes[0].kind = .Invalid
	messages: [2]diagnostic.Message
	messages[0].code = "sentinel"
	required, short := parse_body(f.snapshot, f.tokens, f.range, f.workspace, false, nodes, messages[:0])
	testing.expect_value(t, short, Expression_Error.Insufficient_Buffers)
	testing.expect_value(t, required.node_count, f.result.node_count)
	testing.expect_value(t, nodes[0].kind, syntax.Kind.Invalid)
	testing.expect_value(t, messages[0].code, "sentinel")
	_, invalid_range := parse_body(f.snapshot, f.tokens, {0, syntax.Token_Index(len(f.tokens))}, f.workspace, false, nodes, messages[:])
	_, invalid_source := measure_body(nil, f.tokens, f.range, f.workspace, false)
	_, invalid_workspace := measure_body(f.snapshot, f.tokens, f.range, nil, false)
	testing.expect_value(t, invalid_range, Expression_Error.Invalid_Range)
	testing.expect_value(t, invalid_source, Expression_Error.Invalid_Source)
	testing.expect_value(t, invalid_workspace, Expression_Error.Invalid_Workspace)
	_, reuse_error := measure_expression(f.snapshot, f.tokens, f.range, f.workspace, false, false)
	testing.expect_value(t, reuse_error, Expression_Error.None)
	destroy_expression_workspace(&f.workspace)
	root, _ := syntax.node(f.tree, f.result.expression)
	testing.expect_value(t, root.kind, syntax.Kind.Block_Statement)
}

@(test)
deep_blocks_defers_and_long_statement_lists_use_explicit_scratch :: proc(t: ^testing.T) {
	bytes := make([]u8, 20000)
	defer delete(bytes)
	length := 0
	for _ in 0..<2000 {bytes[length] = '{'; length += 1}
	length += copy(bytes[length:], "return")
	for _ in 0..<2000 {bytes[length] = '}'; length += 1}
	f: Expression_Fixture
	if make_expression(t, string(bytes[:length]), &f, body_context = true) {
		testing.expect(t, !f.result.has_errors)
		testing.expect_value(t, f.result.region_count, 0)
	}
	destroy_expression_fixture(&f)
	length = copy(bytes, "{")
	for _ in 0..<2000 {length += copy(bytes[length:], "x=1;")}
	bytes[length] = '}'; length += 1
	f2: Expression_Fixture
	if make_expression(t, string(bytes[:length]), &f2, body_context = true) {testing.expect(t, !f2.result.has_errors)}
	destroy_expression_fixture(&f2)
	length = copy(bytes, "{")
	for _ in 0..<1000 {length += copy(bytes[length:], "defer ")}
	length += copy(bytes[length:], "{}}")
	f3: Expression_Fixture
	if make_expression(t, string(bytes[:length]), &f3, body_context = true) {
		testing.expect(t, f3.result.has_errors)
		testing.expect_value(t, f3.result.diagnostic_count, 999)
	}
	destroy_expression_fixture(&f3)
}

@(test)
mixed_body_tokens_have_bounded_repeatable_recovery :: proc(t: ^testing.T) {
	words := [?]string{"proc", "defer", "return", "break", "continue", "fallthrough", "using", "int", "x", "0", "->", "!", "{", "}", "(", ")", "[", "]", "=", ":", ",", ";", "+", "\n", "++", "+="}
	seed: u32 = 0x17b4960a
	for _ in 0..<2048 {
		bytes: [1024]u8
		length := copy(bytes[:], "{")
		for _ in 0..<64 {
			seed = seed ~ (seed << 13)
			seed = seed ~ (seed >> 17)
			seed = seed ~ (seed << 5)
			length += copy(bytes[length:], words[int(seed % u32(len(words)))])
			bytes[length] = ' '; length += 1
		}
		f: Expression_Fixture
		_ = make_expression(t, string(bytes[:length]), &f, body_context = true)
		destroy_expression_fixture(&f)
	}
}

@(test)
procedure_body_regions_cross_the_body_seam_with_full_stream_provenance :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "proc(x: int) -> int {value := x /* keep */ + 1; return value}", &f) {return}
	signature, _ := syntax.first_child(f.tree, f.result.expression)
	region, _ := syntax.next_sibling(f.tree, signature)
	region_node, _ := syntax.node(f.tree, region)
	testing.expect(t, region_node.tokens.start > 0)
	nodes: [64]syntax.Node
	messages: [8]diagnostic.Message
	result, error := parse_body(f.snapshot, f.tokens, region_node.tokens, f.workspace, f.result.has_errors, nodes[:], messages[:])
	if !testing.expect_value(t, error, Expression_Error.None) {return}
	testing.expect(t, !result.has_errors)
	testing.expect_value(t, result.region_count, 0)
	tree, tree_error := syntax.create_tree(f.snapshot, f.tokens, nodes[:result.node_count], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	body, _ := syntax.node(tree, result.body)
	testing.expect_value(t, body.tokens, region_node.tokens)
	testing.expect_value(t, body.span, region_node.span)
	for node in nodes[:result.node_count] {
		if node.kind != .Literal_Expression {continue}
		token, _ := syntax.token(tree, node.tokens.start)
		testing.expect_value(t, token, f.tokens[int(node.tokens.start)])
		testing.expect(t, token.origin > 0)
	}
	testing.expect_value(t, f.result.region_count, 1)
}
