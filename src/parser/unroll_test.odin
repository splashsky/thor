package parser

import "../syntax"
import "../diagnostic"
import "core:mem"
import "core:testing"

@(test)
unroll_loops_retain_directive_arguments_bindings_input_and_body_roles :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{#unroll(2) for value,index in 0..<4 {_=value}}", &f, body_context = true) {return}
	testing.expect(t, !f.result.has_errors)
	testing.expect_value(t, f.result.region_count, 0)
	loop, _ := syntax.first_child(f.tree, f.result.expression)
	root, _ := syntax.node(f.tree, loop)
	testing.expect_value(t, root.kind, syntax.Kind.Unroll_For_Statement)
	child, _ := syntax.first_child(f.tree, loop)
	for kind in ([?]syntax.Kind{.Operator, .Name, .Argument_List, .Operator, .Name_List, .Operator, .Range_Expression, .Block_Statement}) {
		node, _ := syntax.node(f.tree, child)
		testing.expect_value(t, node.kind, kind)
		child, _ = syntax.next_sibling(f.tree, child)
	}
	testing.expect_value(t, child, syntax.Node_ID(0))
	for text in ([?]string{"{#unroll for in 0..<3 {}}", "{#unroll for x in values {_=x}}", "{#unroll for x,i in values {_,_=x,i}}"}) {
		g: Expression_Fixture
		if make_expression(t, text, &g, body_context = true) {testing.expect(t, !g.result.has_errors, text)}
		destroy_expression_fixture(&g)
	}
}

@(test)
unroll_argument_syntax_keeps_named_roles_and_semantic_count_obligations :: proc(t: ^testing.T) {
	for text in ([?]string{"{#unroll(2,) for i in values {_=i}}", "{#unroll(2\n) for i in values {_=i}}", "{#unroll(2,\n3) for i in values {_=i}}", "{#unroll(count=2) for i in values {_=i}}", "{#unroll(0) for i in values {_=i}}", "{#unroll(false) for i in values {_=i}}", "{#unroll(f((1\n+2))) for i in values {_=i}}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {
			testing.expect(t, !f.result.has_errors, text)
			testing.expect_value(t, f.result.region_count, 0)
		}
		destroy_expression_fixture(&f)
	}
	Example :: struct {text, code: string}
	for example in ([?]Example{{"{#unroll() for in values {}}", "PAR128"}, {"{#unroll(2\n3) for in values {}}", "PAR128"}, {"{#unroll(2;3) for in values {}}", "PAR128"}, {"{#unroll((count)=2) for in values {}}", "PAR129"}, {"{#unroll(2 for in values {}}", "PAR128"}}) {
		f: Expression_Fixture
		if make_expression(t, example.text, &f, body_context = true) {
			testing.expect(t, f.result.has_errors)
			testing.expect_value(t, f.messages[0].code, example.code)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
unroll_headers_reject_nonidentifier_bindings_and_missing_keywords :: proc(t: ^testing.T) {
	for text in ([?]string{"{#unroll for a,b,c in values {}}", "{#unroll for (a) in values {}}", "{#unroll for x.field in values {}}", "{#unroll for x, in values {}}", "{#unroll for {}}", "{#unroll for true {}}", "{#unroll for i:=0;i<3;i+=1 {}}", "{#unroll i in values {}}", "{#unroll for i values {}}", "{#unroll\nfor i in values {}}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {testing.expect(t, f.result.has_errors, text)}
		destroy_expression_fixture(&f)
	}
}

@(test)
unroll_input_and_do_bodies_keep_frame_local_context_and_for_line :: proc(t: ^testing.T) {
	for text in ([?]string{"{#unroll for\ni in 0..<3 {_=i}}", "{#unroll for i in values\n{_=i}}", "{#unroll for i in (1 in values) {_=i}}", "{#unroll for i in ([3]int{1,2,3}) {_=i}}", "{#unroll for i in values do effect(i)}", "{#unroll(2,\n) for i in values do effect(i)}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {testing.expect(t, !f.result.has_errors, text)}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{"{#unroll for i in 1 in values {}}", "{#unroll for i in values do\neffect(i)}", "{#unroll for i in values do {}}", "{#unroll for i in values do;}", "{#unroll for i in values do #bounds_check {}}", "{for i in values do #bounds_check {}}", "{if ready do #bounds_check {}}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {testing.expect(t, f.result.has_errors, text)}
		destroy_expression_fixture(&f)
	}
}

@(test)
unroll_statements_preserve_checking_attribute_foreign_and_defer_constraints :: proc(t: ^testing.T) {
	for text in ([?]string{"{#bounds_check #unroll for i in values {_=i}}", "{defer #unroll for i in values {_=i}}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {testing.expect(t, !f.result.has_errors)}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{"{#reverse #unroll for i in values {_=i}}", "{@() #unroll for i in values {_=i}}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {
			testing.expect(t, f.result.has_errors)
			testing.expect_value(t, f.messages[0].code, "PAR108" if text[1] == '@' else "PAR125")
		}
		destroy_expression_fixture(&f)
	}
	for scope in ([?]Foreign_Body_Scope{.File, .Procedure}) {
		for text in ([?]string{"{when false {#unroll for i in values {_=i}}}", "{when false {#unroll for i in values do x=1}}"}) {
			f: Expression_Fixture
			if make_expression(t, text, &f, foreign_body = true, foreign_scope = scope) {
				testing.expect_value(t, f.result.has_errors, scope == .File)
				testing.expect_value(t, f.result.region_count, 0)
			}
			destroy_expression_fixture(&f)
		}
	}
}

@(test)
unroll_handoffs_keep_prior_errors_and_nested_body_obligations :: proc(t: ^testing.T) {
	for inherited in ([?]bool{false, true}) {
		for text in ([?]string{"{#unroll(#opaque_operand) for i in values {}}", "{#unroll for i in #opaque_operand {}}", "{#unroll() for i in values {#opaque_operand}}", "{outer: #unroll for i in values {}}", "#unroll"}) {
			f: Expression_Fixture
			if make_expression(t, text, &f, body_context = text[0] == '{', upstream_has_errors = inherited) {
				testing.expect_value(t, f.result.expression, syntax.Node_ID(0))
				testing.expect_value(t, f.result.region_count, 1)
				testing.expect_value(t, f.result.diagnostic_count, 0)
				testing.expect_value(t, f.result.has_errors, inherited)
			}
			destroy_expression_fixture(&f)
		}
	}
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if make_expression(t, "{#unroll(proc(){}) for i in values {f:=proc(){}}}", &f, body_context = true) {
		testing.expect(t, !f.result.has_errors)
		testing.expect_value(t, f.result.region_count, 2)
	}
}

@(test)
unroll_findings_preserve_atomic_buffers_and_reusable_grammar_context :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{#unroll() for in values {}}", &f, body_context = true, upstream_has_errors = true) {return}
	nodes := make([]syntax.Node, f.result.node_count)
	defer delete(nodes)
	sentinel := syntax.Node{kind = .Invalid, span = {77, 1, 2}}
	for &node in nodes {node = sentinel}
	messages: [1]diagnostic.Message
	messages[0].code = "sentinel"
	previous := context.allocator
	context.allocator = mem.panic_allocator()
	a, short_nodes := parse_body(f.snapshot, f.tokens, f.range, f.workspace, true, nodes[:len(nodes)-1], messages[:])
	b, short_messages := parse_body(f.snapshot, f.tokens, f.range, f.workspace, true, nodes, nil)
	context.allocator = previous
	testing.expect_value(t, short_nodes, Expression_Error.Insufficient_Buffers)
	testing.expect_value(t, short_messages, Expression_Error.Insufficient_Buffers)
	testing.expect_value(t, a, b)
	for node in nodes {testing.expect_value(t, node, sentinel)}
	testing.expect_value(t, messages[0].code, "sentinel")
	for _ in 0..<3 {
		_, other := measure_type(f.snapshot, f.tokens, f.range, f.workspace, false)
		testing.expect_value(t, other, Expression_Error.None)
		parsed, error := parse_body(f.snapshot, f.tokens, f.range, f.workspace, true, nodes, messages[:])
		testing.expect_value(t, error, Expression_Error.None)
		testing.expect_value(t, parsed, a)
		testing.expect_value(t, messages[0].code, "PAR128")
		for node, i in nodes {testing.expect_value(t, node, f.nodes[i])}
	}
}

@(test)
deep_and_generated_unroll_loops_publish_valid_bounded_storage :: proc(t: ^testing.T) {
	bytes := make([]u8, 120000)
	defer delete(bytes)
	count := copy(bytes, "{")
	for _ in 0..<2000 {count += copy(bytes[count:], "#unroll(2) for i in values {")}
	for _ in 0..<2001 {bytes[count] = '}';count += 1}
	f: Expression_Fixture
	if make_expression(t, string(bytes[:count]), &f, body_context = true) {testing.expect(t, !f.result.has_errors)}
	destroy_expression_fixture(&f)
	words := [?]string{"#unroll", "#bounds_check", "#opaque_operand", "for", "in", "do", "x", "1", "proc", "return", "(", ")", "[", "]", "{", "}", ",", ";", ":", "=", "..", "..<", "+", "\n"}
	seed: u32 = 0x157cba93
	for index in 0..<1024 {
		count = copy(bytes, "{#unroll(" if index%2 == 0 else "{#unroll for ")
		for _ in 0..<36 {
			seed = seed ~ (seed << 13);seed = seed ~ (seed >> 17);seed = seed ~ (seed << 5)
			count += copy(bytes[count:], words[int(seed % u32(len(words)))])
			bytes[count] = ' ';count += 1
		}
		g: Expression_Fixture
		_ = make_expression(t, string(bytes[:count]), &g, body_context = true)
		destroy_expression_fixture(&g)
	}
}
