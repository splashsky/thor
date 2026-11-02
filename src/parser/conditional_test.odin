package parser

import "../syntax"
import "../diagnostic"
import "core:testing"

@(test)
conditional_statements_preserve_keyword_condition_and_all_branches :: proc(t: ^testing.T) {
	for text in ([?]string{"{if ready {first()} else if other {second()} else {third()}}", "{when enabled {first()} else when other {second()} else {third()}}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
			statement, _ := syntax.first_child(f.tree, f.result.expression)
			op, _ := syntax.first_child(f.tree, statement)
			condition, _ := syntax.next_sibling(f.tree, op)
			body, _ := syntax.next_sibling(f.tree, condition)
			otherwise, _ := syntax.next_sibling(f.tree, body)
			alternative, _ := syntax.next_sibling(f.tree, otherwise)
			value, _ := syntax.node(f.tree, statement)
			expected := syntax.Kind.If_Statement if text[1] == 'i' else syntax.Kind.When_Statement
			testing.expect_value(t, value.kind, expected)
			value, _ = syntax.node(f.tree, condition)
			testing.expect_value(t, value.kind, syntax.Kind.Condition)
			testing.expect_value(t, expression_text(&f, body), "{first()}")
			testing.expect_value(t, expression_text(&f, otherwise), "else")
			value, _ = syntax.node(f.tree, alternative)
			testing.expect_value(t, value.kind, expected)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
if_initializers_and_explicit_separators_keep_distinct_header_roles :: proc(t: ^testing.T) {
	Example :: struct {text: string, initializer: syntax.Kind}
	examples := [?]Example{
		{"{if value := read(); value > 0 {use(value)} else {fallback()}}", .Local_Declaration},
		{"{if a, b := pair(); a == b {}}", .Local_Declaration},
		{"{if value = read(); value > 0 {}}", .Assignment_Statement},
		{"{if prepare(); ready {}}", .Expression_Statement},
		{"{if value: int = read(); value > 0 {}}", .Local_Declaration},
		{"{if value :: 1; value == 1 {}}", .Local_Declaration},
	}
	for example in examples {
		f: Expression_Fixture
		if make_expression(t, example.text, &f, body_context = true) {
			testing.expect(t, !f.result.has_errors)
			statement, _ := syntax.first_child(f.tree, f.result.expression)
			op, _ := syntax.first_child(f.tree, statement)
			initializer, _ := syntax.next_sibling(f.tree, op)
			separator, _ := syntax.next_sibling(f.tree, initializer)
			condition, _ := syntax.next_sibling(f.tree, separator)
			value, _ := syntax.node(f.tree, initializer)
			testing.expect_value(t, value.kind, example.initializer)
			testing.expect_value(t, expression_text(&f, separator), ";")
			value, _ = syntax.node(f.tree, condition)
			testing.expect_value(t, value.kind, syntax.Kind.Condition)
		}
		destroy_expression_fixture(&f)
	}
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{if ; ready {}}", &f, body_context = true) {return}
	testing.expect(t, !f.result.has_errors)
}

@(test)
condition_headers_stop_before_branch_braces_and_restore_nested_value_context :: proc(t: ^testing.T) {
	for text in ([?]string{
		"{if ready {}}", "{if !ready {}}", "{if a && b || c {}}",
		"{if ready ? left : right {}}", "{if left if ready else right {}}",
		"{if flags & {.Read, .Write} == {} {}}",
		"{switch flags & {.Read, .Write} {}}",
		"{if (Point{1}).x > 0 {}}", "{if accept(Point{1}) {}}",
		"{if values[Point{1}.x] > 0 {}}", "{if value := (Point{1}); value.x > 0 {}}",
		"{if cast(bool) value {}}", "{if value.(bool) {}}",
		"{when accept(Point{1}) {}}", "{if [2]int == Type {}}",
	}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
		}
		destroy_expression_fixture(&f)
	}
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{if ready {} values := []int{1, 2}; _ = values}", &f, body_context = true) {return}
	testing.expect(t, !f.result.has_errors)
}

@(test)
conditional_newline_rules_distinguish_body_braces_initializer_and_else :: proc(t: ^testing.T) {
	for text in ([?]string{"{if ready\n{}\nelse {}}", "{when enabled\n{}\nelse when other {}}", "{if value := read();\nvalue > 0\n{}}", "{if (ready\n) {}}", "{if !\nready {}}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {testing.expect(t, !f.result.has_errors)}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{"{if ready {}; else {}}", "{if value := read()\nvalue > 0 {}}", "{when enabled; {}}", "{if ready\ndo run()}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {testing.expect(t, f.result.has_errors)}
		destroy_expression_fixture(&f)
	}
}

@(test)
do_bodies_keep_their_keyword_and_single_statement_scope :: proc(t: ^testing.T) {
	for text in ([?]string{"{if ready do run(); else do fallback()}", "{when enabled do run(); else do fallback()}", "{if ready do return}", "{if ready do if other {run()} else {fallback()}}", "{if ready do defer run()}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {
			testing.expect(t, !f.result.has_errors)
			count := 0
			for node, i in f.nodes[:f.result.node_count] {
				if node.kind != .Do_Body {continue}
				count += 1
				op, _ := syntax.first_child(f.tree, syntax.Node_ID(i + 1))
				testing.expect_value(t, expression_text(&f, op), "do")
			}
			testing.expect(t, count > 0)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
conditional_recovery_preserves_storage_and_identifies_header_and_body_errors :: proc(t: ^testing.T) {
	Example :: struct {text, code: string}
	examples := [?]Example{
		{"{if {}}", "PAR055"}, {"{when {}}", "PAR055"},
		{"{if value := true {}}", "PAR055"}, {"{if value = true {}}", "PAR055"},
		{"{if ready return}", "PAR056"}, {"{when value :: true; value {}}", "PAR056"},
		{"{if value := read()\nvalue > 0 {}}", "PAR057"},
		{"{if ready {} else when other {}}", "PAR058"},
		{"{when ready {} else if other {}}", "PAR058"},
		{"{if ready {} else}", "PAR058"},
		{"{if ready do\nrun()}", "PAR059"},
		{"{if ready {} else do\nrun()}", "PAR059"},
		{"{if ready do {}}", "PAR060"}, {"{when ready do;}", "PAR060"},
		{"{if ready do}", "PAR060"}, {"{if a, b {}}", "PAR049"},
		{"{if (ready {}}", "PAR015"},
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
conditionals_preserve_every_branch_without_type_or_liveness_guesses :: proc(t: ^testing.T) {
	for text in ([?]string{"{if false {missing()} else {effect()}}", "{when false {missing()} else {effect()}}", "{if 1 {effect()}}", "{when runtime_value {effect()}}", "{if ready {return} else {return}; effect()}"}) {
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
conditional_branches_preserve_nested_body_obligations_and_prior_errors :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{if ready {first :: proc(){}} else {second :: proc(){}}}", &f, upstream_has_errors = true, body_context = true) {return}
	testing.expect(t, f.result.has_errors)
	testing.expect_value(t, f.result.diagnostic_count, 0)
	testing.expect_value(t, f.result.region_count, 2)
	f3: Expression_Fixture
	defer destroy_expression_fixture(&f3)
	if make_expression(t, "{if callback := (proc() -> bool {return true}); callback() {}}", &f3, body_context = true) {
		testing.expect(t, !f3.result.has_errors)
		testing.expect_value(t, f3.result.region_count, 1)
		testing.expect(t, f3.result.expression != 0)
	}
	for text in ([?]string{"{if ready {for #opaque_operand(ready) {break}}}", "{when enabled {#bounds_check #opaque_operand()}}", "{if value := #opaque_operand; ready {}}", "{if ready {first::proc(){}} else {#partial #opaque_operand switch value {}}}"}) {
		f2: Expression_Fixture
		if make_expression(t, text, &f2, body_context = true) {
			testing.expect_value(t, f2.result.region_count, 1)
			testing.expect_value(t, f2.result.expression, syntax.Node_ID(0))
			testing.expect_value(t, f2.result.diagnostic_count, 0)
		}
		destroy_expression_fixture(&f2)
	}
}

@(test)
conditional_publication_is_atomic_and_independent_of_workspace_reuse :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{if value := ready {} else {effect()}}", &f, body_context = true) {return}
	nodes := make([]syntax.Node, f.result.node_count)
	defer delete(nodes)
	nodes[0].kind = .Invalid
	messages: [2]diagnostic.Message
	messages[0].code = "sentinel"
	_, error := parse_body(f.snapshot, f.tokens, f.range, f.workspace, false, nodes, messages[:0])
	testing.expect_value(t, error, Expression_Error.Insufficient_Buffers)
	testing.expect_value(t, nodes[0].kind, syntax.Kind.Invalid)
	testing.expect_value(t, messages[0].code, "sentinel")
	_, reuse_error := measure_type(f.snapshot, f.tokens, {1, 2}, f.workspace, false)
	testing.expect_value(t, reuse_error, Expression_Error.None)
	destroy_expression_workspace(&f.workspace)
	root, _ := syntax.node(f.tree, f.result.expression)
	testing.expect_value(t, root.kind, syntax.Kind.Block_Statement)
}

@(test)
deep_conditionals_chains_and_do_recovery_use_only_explicit_scratch :: proc(t: ^testing.T) {
	bytes := make([]u8, 40000)
	defer delete(bytes)
	for form in 0..<3 {
		length := copy(bytes, "{")
		for _ in 0..<2000 {
			length += copy(bytes[length:], "if x {" if form == 0 else "if x {} else " if form == 1 else "if x = y do ")
		}
		length += copy(bytes[length:], "effect()" if form != 1 else "{}")
		if form == 0 {for _ in 0..<2000 {bytes[length] = '}'; length += 1}}
		bytes[length] = '}'; length += 1
		f: Expression_Fixture
		if make_expression(t, string(bytes[:length]), &f, body_context = true) {
			testing.expect_value(t, f.result.has_errors, form == 2)
			testing.expect_value(t, f.result.region_count, 0)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
mixed_conditional_tokens_have_bounded_repeatable_recovery :: proc(t: ^testing.T) {
	words := [?]string{"if", "when", "else", "do", "return", "defer", "true", "x", "0", "!", "{", "}", "(", ")", "[", "]", "=", ":", ",", ";", "?", "or_else", "\n", "+="}
	seed: u32 = 0x58a20e91
	for _ in 0..<2048 {
		bytes: [1024]u8
		length := copy(bytes[:], "{if ")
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
