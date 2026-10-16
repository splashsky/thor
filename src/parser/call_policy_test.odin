package parser

import "../syntax"
import "../diagnostic"
import "core:testing"

@(test)
call_policy_statements_retain_hash_name_and_call_roles :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{#force_inline f(1)}", &f, body_context = true) {return}
	testing.expect(t, !f.result.has_errors)
	testing.expect_value(t, f.result.region_count, 0)
	statement, _ := syntax.first_child(f.tree, f.result.expression)
	root, _ := syntax.node(f.tree, statement)
	testing.expect_value(t, root.kind, syntax.Kind.Call_Policy_Statement)
	child, _ := syntax.first_child(f.tree, statement)
	kinds := [?]syntax.Kind{.Operator, .Name, .Expression_Statement}
	texts := [?]string{"#", "force_inline", "f(1)"}
	for i in 0..<len(kinds) {
		node, _ := syntax.node(f.tree, child)
		testing.expect_value(t, node.kind, kinds[i])
		testing.expect_value(t, expression_text(&f, child), texts[i])
		child, _ = syntax.next_sibling(f.tree, child)
	}
	testing.expect_value(t, child, syntax.Node_ID(0))
}

@(test)
call_policy_value_forms_keep_call_and_proc_literal_operands :: proc(t: ^testing.T) {
	for text in ([?]string{
		"#force_inline f(1)", "#force_no_inline f(1)", "#must_tail f(1)",
		"(#force_inline f(1))", "#force_inline f(1) + 1",
		"#force_inline pkg.f(1)", "#must_tail f(1) or_return",
		"f(#force_inline g(1))",
	}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {
			testing.expect(t, !f.result.has_errors, text)
			testing.expect_value(t, f.result.region_count, 0)
		}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{
		"{y := #force_inline f(1)}", "{return #must_tail f(1)}",
		"{defer #force_inline f(1)}",
		"{#force_inline #force_inline f(1)}", "{#force_inline #must_tail f(1)}",
		"{#must_tail #must_tail f(1)}", "{#force_no_inline #must_tail f(1)}",
	}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {
			testing.expect(t, !f.result.has_errors, text)
			testing.expect_value(t, f.result.region_count, 0)
		}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{
		"#force_inline proc(){}", "#force_inline proc(x: int) -> int { return x }",
	}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {
			testing.expect(t, !f.result.has_errors, text)
			testing.expect_value(t, f.result.region_count, 1)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
call_policy_findings_identify_binding_conflicts_and_newlines :: proc(t: ^testing.T) {
	Example :: struct {text, code: string}
	for example in ([?]Example{
		{"{#force_inline}", "PAR133"}, {"{#force_inline;}", "PAR133"},
		{"{#force_inline\nf(1)}", "PAR133"}, {"{#force_inline x}", "PAR133"},
		{"{#force_inline f}", "PAR133"}, {"{#force_inline return f(1)}", "PAR133"},
		{"{#force_inline if x {f(1)}}", "PAR133"},
		{"{#force_inline #force_no_inline f(1)}", "PAR134"},
		{"{#force_no_inline #force_inline f(1)}", "PAR134"},
		{"{#force_inline (#force_no_inline f(1))}", "PAR134"},
		{"#force_inline x", "PAR133"}, {"#force_inline 1 + 2", "PAR133"},
		{"#must_tail", "PAR013"},
	}) {
		f: Expression_Fixture
		body := example.text[0] == '{'
		if make_expression(t, example.text, &f, body_context = body) {
			testing.expect(t, f.result.has_errors, example.text)
			testing.expect_value(t, f.messages[0].code, example.code)
			testing.expect_value(t, f.messages[0].severity, diagnostic.Severity.Error)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
call_policy_publication_is_atomic_and_independent_of_workspace_reuse :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{#force_inline #force_no_inline f(1)}", &f, body_context = true) {return}
	nodes := make([]syntax.Node, f.result.node_count)
	defer delete(nodes)
	nodes[0].kind = .Invalid
	messages: [1]diagnostic.Message
	messages[0].code = "sentinel"
	for short_nodes in ([?]bool{true, false}) {
		result, error := parse_body(f.snapshot, f.tokens, f.range, f.workspace, false, nodes[:len(nodes)-1] if short_nodes else nodes, messages[:] if short_nodes else messages[:0])
		testing.expect_value(t, error, Expression_Error.Insufficient_Buffers)
		testing.expect_value(t, result.diagnostic_count, 1)
		testing.expect_value(t, result.node_count, f.result.node_count)
		testing.expect(t, result.has_errors)
		testing.expect_value(t, nodes[0].kind, syntax.Kind.Invalid)
		testing.expect_value(t, messages[0].code, "sentinel")
	}
	_, reuse := measure_body(f.snapshot, f.tokens, f.range, f.workspace, false)
	testing.expect_value(t, reuse, Expression_Error.None)
	destroy_expression_workspace(&f.workspace)
	root, _ := syntax.node(f.tree, f.result.expression)
	testing.expect_value(t, root.kind, syntax.Kind.Block_Statement)
	testing.expect_value(t, f.messages[0].code, "PAR134")
}

@(test)
call_policy_opaque_operands_preserve_whole_selection_and_prior_errors :: proc(t: ^testing.T) {
	for text in ([?]string{
		"#force_inline #opaque_operand", "{#force_inline #opaque_operand}",
		"{#must_tail f(#opaque_operand)}",
	}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = text[0] == '{', upstream_has_errors = true) {
			testing.expect(t, f.result.has_errors)
			testing.expect_value(t, f.result.expression, syntax.Node_ID(0))
			testing.expect_value(t, f.result.region_count, 1)
			testing.expect_value(t, f.result.diagnostic_count, 0)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
deep_call_policy_directives_use_bounded_explicit_scratch :: proc(t: ^testing.T) {
	bytes := make([]u8, 100000)
	defer delete(bytes)
	length := copy(bytes, "{")
	for _ in 0..<2000 {length += copy(bytes[length:], "#force_inline ")}
	length += copy(bytes[length:], "f(1)}")
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if make_expression(t, string(bytes[:length]), &f, body_context = true) {
		testing.expect(t, !f.result.has_errors)
		testing.expect_value(t, f.result.region_count, 0)
	}
}

@(test)
mixed_call_policy_tokens_recover_deterministically_in_both_entry_contexts :: proc(t: ^testing.T) {
	words := [?]string{"#", "force_inline", "force_no_inline", "must_tail", "unknown", "f", "proc", "return", "defer", "1", "(", ")", "{", "}", "[", "]", ":", ",", ";", "+", "\n", "or_return"}
	seed: u32 = 0x51ab3c07
	for _ in 0..<2048 {
		bytes: [2048]u8
		length := copy(bytes[:], "#force_inline ")
		for _ in 0..<64 {
			seed = seed ~ (seed << 13); seed = seed ~ (seed >> 17); seed = seed ~ (seed << 5)
			length += copy(bytes[length:], words[int(seed % u32(len(words)))])
			bytes[length] = ' '; length += 1
		}
		for mode in ([?]bool{false, true}) {
			f: Expression_Fixture
			_ = make_expression(t, string(bytes[:length]), &f, body_context = mode)
			destroy_expression_fixture(&f)
		}
	}
}
