package parser

import "../syntax"
import "../diagnostic"
import "core:testing"

@(test)
attribute_groups_retain_entries_names_values_and_order :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "(a = 1, b, c = f(2))", &f, group_context = true) {return}
	testing.expect(t, !f.result.has_errors)
	testing.expect_value(t, f.result.region_count, 0)
	root, _ := syntax.node(f.tree, f.result.expression)
	testing.expect_value(t, root.kind, syntax.Kind.Attribute_Argument_List)
	child, _ := syntax.first_child(f.tree, f.result.expression)
	texts := [?]string{"a = 1", "b", "c = f(2)"}
	for i in 0..<len(texts) {
		node, _ := syntax.node(f.tree, child)
		testing.expect_value(t, node.kind, syntax.Kind.Attribute_Entry)
		testing.expect_value(t, expression_text(&f, child), texts[i])
		child, _ = syntax.next_sibling(f.tree, child)
	}
	testing.expect_value(t, child, syntax.Node_ID(0))
}

@(test)
attribute_group_values_keep_where_constraints_and_nested_bodies :: proc(t: ^testing.T) {
	for text in ([?]string{
		"(a = proc($T: typeid) where T == int { return nil })",
		"(a = proc(x: $T) where T == int, T != string { return x }, b = 2)",
		"()",
		"(a,)",
		"(a = 1,\nb = 2\n)",
	}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, group_context = true) {
			testing.expect(t, !f.result.has_errors, text)
		}
		destroy_expression_fixture(&f)
	}
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "(a = proc(x: int) -> int { return x })", &f, group_context = true) {return}
	testing.expect(t, !f.result.has_errors)
	testing.expect_value(t, f.result.region_count, 1)
}

@(test)
attribute_group_findings_identify_names_separators_and_closers :: proc(t: ^testing.T) {
	Example :: struct {text, code: string}
	for example in ([?]Example{
		{"(,)", "PAR106"}, {"(1 = 2)", "PAR106"}, {"(a b)", "PAR107"},
		{"(a = 1 b = 2)", "PAR107"}, {"(a = 1; b = 2)", "PAR107"},
		{"(a = x where y == 1)", "PAR107"}, {"(a = 1", "PAR107"},
		{"(a = )", "PAR013"},
	}) {
		f: Expression_Fixture
		if make_expression(t, example.text, &f, group_context = true) {
			testing.expect(t, f.result.has_errors, example.text)
			testing.expect_value(t, f.messages[0].code, example.code)
			testing.expect_value(t, f.messages[0].severity, diagnostic.Severity.Error)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
attribute_group_publication_is_atomic_and_independent_of_workspace_reuse :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "(a = 1 b = 2)", &f, group_context = true) {return}
	nodes := make([]syntax.Node, f.result.node_count)
	defer delete(nodes)
	nodes[0].kind = .Invalid
	messages: [1]diagnostic.Message
	messages[0].code = "sentinel"
	for short_nodes in ([?]bool{true, false}) {
		result, error := parse_attribute_group(f.snapshot, f.tokens, f.range, f.workspace, false, nodes[:len(nodes)-1] if short_nodes else nodes, messages[:] if short_nodes else messages[:0])
		testing.expect_value(t, error, Expression_Error.Insufficient_Buffers)
		testing.expect_value(t, result.diagnostic_count, 1)
		testing.expect_value(t, result.node_count, f.result.node_count)
		testing.expect(t, result.has_errors)
		testing.expect_value(t, nodes[0].kind, syntax.Kind.Invalid)
		testing.expect_value(t, messages[0].code, "sentinel")
	}
	_, reuse := measure_attribute_group(f.snapshot, f.tokens, f.range, f.workspace, false)
	testing.expect_value(t, reuse, Expression_Error.None)
	destroy_expression_workspace(&f.workspace)
	root, _ := syntax.node(f.tree, f.result.expression)
	testing.expect_value(t, root.kind, syntax.Kind.Attribute_Argument_List)
	testing.expect_value(t, f.messages[0].code, "PAR107")
}

@(test)
attribute_group_opaque_values_preserve_whole_selection_and_prior_errors :: proc(t: ^testing.T) {
	for text in ([?]string{"(a = #opaque_operand)", "(a = 1, b = #opaque_operand)"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, group_context = true, upstream_has_errors = true) {
			testing.expect(t, f.result.has_errors)
			testing.expect_value(t, f.result.expression, syntax.Node_ID(0))
			testing.expect_value(t, f.result.region_count, 1)
			testing.expect_value(t, f.result.diagnostic_count, 0)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
deep_attribute_group_entries_use_bounded_explicit_scratch :: proc(t: ^testing.T) {
	bytes := make([]u8, 100000)
	defer delete(bytes)
	length := copy(bytes, "(a = 1")
	for _ in 0..<2000 {length += copy(bytes[length:], ",b = 2")}
	length += copy(bytes[length:], ")")
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if make_expression(t, string(bytes[:length]), &f, group_context = true) {
		testing.expect(t, !f.result.has_errors)
		testing.expect_value(t, f.result.region_count, 0)
	}
}

@(test)
mixed_attribute_group_tokens_recover_deterministically :: proc(t: ^testing.T) {
	words := [?]string{"@", "(", ")", "a", "b", "=", ",", ";", "1", "where", "proc", "{", "}", "\n", "=="}
	seed: u32 = 0x77c2a591
	for _ in 0..<2048 {
		bytes: [2048]u8
		length := copy(bytes[:], "(a = ")
		for _ in 0..<64 {
			seed = seed ~ (seed << 13); seed = seed ~ (seed >> 17); seed = seed ~ (seed << 5)
			length += copy(bytes[length:], words[int(seed % u32(len(words)))])
			bytes[length] = ' '; length += 1
		}
		f: Expression_Fixture
		_ = make_expression(t, string(bytes[:length]), &f, group_context = true)
		destroy_expression_fixture(&f)
	}
}
