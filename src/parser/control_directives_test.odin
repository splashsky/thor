package parser

import "../syntax"
import "../diagnostic"
import "core:mem"
import "core:testing"

@(test)
control_statement_wrappers_keep_hash_name_and_loop_switch_roles :: proc(t: ^testing.T) {
	for text in ([?]string{"{#partial switch x {case:}}", "{#partial switch x in value {case int:}}", "{#reverse for x,i in values {_,_=x,i}}", "{#reverse for x in values do effect(x)}", "{#bounds_check #partial switch x {case:}}", "{#reverse #no_bounds_check for x in values {_=x}}", "{outer: #reverse for x in values {break outer}}", "{outer: #partial switch x {case:break outer}}", "{#reverse outer: for x in values {break outer}}", "{#partial outer: switch x {case:break outer}}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {
			testing.expect(t, !f.result.has_errors, text)
			testing.expect_value(t, f.result.region_count, 0)
			count := 0
			for node, i in f.nodes[:f.result.node_count] {
				if node.kind != .Control_Directive_Statement {continue}
				count += 1
				hash, _ := syntax.first_child(f.tree, syntax.Node_ID(i+1))
				name, _ := syntax.next_sibling(f.tree, hash)
				target, _ := syntax.next_sibling(f.tree, name)
				testing.expect_value(t, expression_text(&f, hash), "#")
				testing.expect(t, expression_text(&f, name) == "partial" || expression_text(&f, name) == "reverse")
				testing.expect(t, target != 0)
			}
			testing.expect_value(t, count, 1)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
partial_literal_grammar_retains_full_expression_binding_and_local_newlines :: proc(t: ^testing.T) {
	for annotation in ([?]bool{false, true}) {
		for text in ([?]string{"#partial [E]int{.a=1}", "#partial (S{x=1})", "#partial #partial S{x=1}", "#partial {.a=1}", "#partial [2]int{1}"}) {
			f: Expression_Fixture
			if make_expression(t, text, &f, type_context = annotation) {
				testing.expect(t, !f.result.has_errors, text)
				testing.expect_value(t, f.result.region_count, 0)
				root, _ := syntax.node(f.tree, f.result.expression)
				testing.expect_value(t, root.kind, syntax.Kind.Partial_Expression)
			}
			destroy_expression_fixture(&f)
		}
	}
	for text in ([?]string{"(#partial S{}).x", "(#partial\nS{})", "f(#partial [E]int{.a=1})"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {testing.expect(t, !f.result.has_errors, text)}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{"#partial 1", "#partial S{}.x", "#partial S{}==S{}", "#partial\nS{}", "#partial"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {testing.expect(t, f.result.has_errors, text)}
		destroy_expression_fixture(&f)
	}
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if make_expression(t, "#partial S{}==S{}", &f) {
		testing.expect_value(t, f.messages[0].code, "PAR127")
		hash, _ := syntax.first_child(f.tree, f.result.expression)
		name, _ := syntax.next_sibling(f.tree, hash)
		value, _ := syntax.next_sibling(f.tree, name)
		testing.expect_value(t, expression_text(&f, value), "S{}==S{}")
	}
}

@(test)
control_duplicates_follow_wrappers_and_stop_at_nested_statement_bodies :: proc(t: ^testing.T) {
	for text in ([?]string{"{#partial #partial switch x {case:}}", "{#reverse #reverse for x in values {_=x}}", "{#partial #bounds_check #partial switch x {case:}}", "{#partial outer: #partial switch x {case:break outer}}", "{#reverse outer: #reverse for x in values {break outer}}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {
			testing.expect(t, f.result.has_errors)
			testing.expect_value(t, f.result.diagnostic_count, 1)
			testing.expect_value(t, f.messages[0].code, "PAR126")
		}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{"{#partial switch x {case: #partial switch y {case:}}}", "{#reverse for x in xs {#reverse for y in ys {_,_=x,y}}}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {testing.expect(t, !f.result.has_errors)}
		destroy_expression_fixture(&f)
	}
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if make_expression(t, "{#bounds_check #partial #bounds_check switch x {case:}}", &f, body_context = true) {
		testing.expect_value(t, f.messages[0].code, "PAR123")
	}
}

@(test)
control_attachment_errors_preserve_label_and_statement_context :: proc(t: ^testing.T) {
	for text in ([?]string{"{#partial for x in values {_=x}}", "{#reverse switch x {case:}}", "{#reverse for {break}}", "{#reverse for i:=0;i<3;i+=1 {}}", "{#partial x:=1}", "{#partial S{x=1}}", "{#partial;}", "{#partial\nswitch x {case:}}", "{#reverse\nfor x in values {_=x}}", "{#reverse}", "{when false {#partial for {}}}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {
			testing.expect(t, f.result.has_errors, text)
			testing.expect_value(t, f.result.region_count, 0)
			testing.expect_value(t, f.messages[0].code, "PAR125")
		}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{"{(outer): #reverse for x in values {break outer}}", "{using outer: #partial switch x {case:}}", "{outer:\n#reverse for x in values {break outer}}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {
			testing.expect_value(t, f.result.has_errors, text[1] != 'o')
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
control_attachment_diagnostics_match_directive_and_location :: proc(t: ^testing.T) {
	cases := [?]struct {text, code, message: string, offset: u64}{
		{"{#reverse for {break}}", "PAR125", "Syntax Error: #reverse can only be applied to a 'for in' statement", 1},
		{"{#partial for {}}", "PAR125", "Syntax Error: #partial can only be applied to a switch statement", 1},
		{"{#partial;}", "PAR125", "Syntax Error: #partial cannot be applied to an empty statement ';'", 2},
		{"{#partial\nswitch x {case:}}", "PAR125", "Syntax Error: #partial cannot be followed by a newline", 2},
		{"{#partial #partial switch x {case:}}", "PAR126", "Syntax Error: #partial already applied to a switch statement", 1},
		{"{#reverse #reverse for x in values {_=x}}", "PAR126", "Syntax Error: #reverse already applied to a 'for in' statement", 1},
	}
	for item in cases {
		f: Expression_Fixture
		if make_expression(t, item.text, &f, body_context = true) {
			testing.expect_value(t, f.result.diagnostic_count, 1)
			if f.result.diagnostic_count == 1 {
				testing.expect_value(t, f.messages[0].code, item.code)
				testing.expect_value(t, f.messages[0].message, item.message)
				testing.expect_value(t, f.messages[0].primary.start, item.offset)
				testing.expect_value(t, f.messages[0].primary.end, item.offset)
			}
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
control_wrappers_keep_attribute_foreign_and_defer_constraints_explicit :: proc(t: ^testing.T) {
	for text in ([?]string{"{@() #reverse for x in values {_=x}}", "{@() #partial switch x {case:}}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {
			testing.expect(t, f.result.has_errors)
			testing.expect_value(t, f.messages[0].code, "PAR108")
		}
		destroy_expression_fixture(&f)
	}
	for scope in ([?]Foreign_Body_Scope{.File, .Procedure}) {
		for direct in ([?]bool{false, true}) {
			f: Expression_Fixture
			text := "{#reverse for x in values {_=x}}" if direct else "{when false {#partial switch x {case:}}}"
			if make_expression(t, text, &f, foreign_body = true, foreign_scope = scope) {
				testing.expect_value(t, f.result.has_errors, direct || scope == .File)
				testing.expect_value(t, f.result.region_count, 0)
			}
			destroy_expression_fixture(&f)
		}
	}
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if make_expression(t, "{defer #partial switch x {case:}}", &f, body_context = true) {testing.expect(t, !f.result.has_errors)}
}

@(test)
control_handoffs_preserve_prior_errors_and_nested_body_regions :: proc(t: ^testing.T) {
	for inherited in ([?]bool{false, true}) {
		for text in ([?]string{"#partial #opaque_operand", "{#reverse #opaque_operand}", "{#partial #partial switch #opaque_operand {case:}}", "#reverse", "{outer: #unroll for x in values {}}"}) {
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
	if make_expression(t, "#partial S{callback=proc(){}}", &f) {
		testing.expect(t, !f.result.has_errors)
		testing.expect_value(t, f.result.region_count, 1)
	}
}

@(test)
control_findings_preserve_exact_capacity_and_workspace_reuse :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{#partial #partial switch x {case:}}", &f, body_context = true, upstream_has_errors = true) {return}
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
		testing.expect_value(t, messages[0].code, "PAR126")
		for node, i in nodes {testing.expect_value(t, node, f.nodes[i])}
	}
}

@(test)
deep_and_generated_control_directives_publish_valid_iterative_storage :: proc(t: ^testing.T) {
	bytes := make([]u8, 80000)
	defer delete(bytes)
	for statement in ([?]bool{false, true}) {
		count := copy(bytes, "{" if statement else "")
		for _ in 0..<2000 {count += copy(bytes[count:], "#partial ")}
		count += copy(bytes[count:], "switch x {case:}}" if statement else "S{x=1}")
		f: Expression_Fixture
		if make_expression(t, string(bytes[:count]), &f, body_context = statement) {
			testing.expect_value(t, f.result.has_errors, statement)
			testing.expect_value(t, f.result.diagnostic_count, 1999 if statement else 0)
		}
		destroy_expression_fixture(&f)
	}
	words := [?]string{"#partial", "#reverse", "#bounds_check", "#opaque_operand", "for", "in", "switch", "case", "x", "1", "proc", "return", "(", ")", "[", "]", "{", "}", ",", ";", ":", "=", "+", "\n"}
	seed: u32 = 0x7a193bce
	for index in 0..<1024 {
		count := copy(bytes, "{#reverse " if index%2 == 0 else "#partial ")
		for _ in 0..<36 {
			seed = seed ~ (seed << 13);seed = seed ~ (seed >> 17);seed = seed ~ (seed << 5)
			count += copy(bytes[count:], words[int(seed % u32(len(words)))])
			bytes[count] = ' ';count += 1
		}
		f: Expression_Fixture
		_ = make_expression(t, string(bytes[:count]), &f, body_context = index%2 == 0)
		destroy_expression_fixture(&f)
	}
}
