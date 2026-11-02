package parser

import "../syntax"
import "core:testing"

@(test)
postfix_chains_preserve_callee_arguments_and_source_order :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	text := "object.factory(1, 2).items[index]^.method(3)"
	if !make_expression(t, text, &f) {return}
	testing.expect(t, !f.result.has_errors)
	testing.expect_value(t, f.result.region_count, 0)
	testing.expect_value(t, expression_text(&f, f.result.expression), text)
	root, _ := syntax.node(f.tree, f.result.expression)
	testing.expect_value(t, root.kind, syntax.Kind.Call_Expression)
	callee, _ := syntax.first_child(f.tree, f.result.expression)
	arguments, _ := syntax.next_sibling(f.tree, callee)
	testing.expect_value(t, expression_text(&f, callee), "object.factory(1, 2).items[index]^.method")
	testing.expect_value(t, expression_text(&f, arguments), "(3)")
	callee_node, _ := syntax.node(f.tree, callee)
	testing.expect_value(t, callee_node.kind, syntax.Kind.Selector_Expression)
}

@(test)
call_argument_kinds_are_explicit_and_keep_written_order :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "f(1 + 2, name = g(3), ..values,)", &f) {return}
	testing.expect(t, !f.result.has_errors)
	testing.expect_value(t, f.result.region_count, 0)
	callee, _ := syntax.first_child(f.tree, f.result.expression)
	list, _ := syntax.next_sibling(f.tree, callee)
	list_node, _ := syntax.node(f.tree, list)
	testing.expect_value(t, list_node.kind, syntax.Kind.Argument_List)
	argument, _ := syntax.first_child(f.tree, list)
	expected := [?]syntax.Kind{.Binary_Expression, .Named_Argument, .Spread_Argument}
	texts := [?]string{"1 + 2", "name = g(3)", "..values"}
	count := 0
	for argument != 0 {
		node, _ := syntax.node(f.tree, argument)
		if testing.expect(t, count < len(expected)) {
			testing.expect_value(t, node.kind, expected[count])
			testing.expect_value(t, expression_text(&f, argument), texts[count])
		}
		argument, _ = syntax.next_sibling(f.tree, argument)
		count += 1
	}
	testing.expect_value(t, count, len(expected))
}

@(test)
call_newlines_obey_argument_separator_rules_independently_of_outer_groups :: proc(t: ^testing.T) {
	for text in ([?]string{"f()", "f(1,)", "f(1\n)", "f(\n1,\n2,\n)", "f(1 +\n2)", "f((1\n+2))"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
		}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{"f(1\n2)", "(f(1\n2))", "f(1;2)", "f(1\n,2)"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {
			testing.expect(t, f.result.has_errors)
			testing.expect_value(t, f.messages[0].code, "PAR019")
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
call_newline_error_points_after_the_preceding_argument :: proc(t: ^testing.T) {
	cases := [?]struct {text: string, offset: u64}{
		{"f(1\n2)", 3},
		{"f(1 // comment\n2)", 3},
		{"f(g(1)\r\n2)", 6},
		{"f(name = 1 \n2)", 10},
	}
	for item in cases {
		f: Expression_Fixture
		if make_expression(t, item.text, &f) {
			testing.expect(t, f.result.has_errors, item.text)
			if testing.expect_value(t, f.result.diagnostic_count, 1) {
				testing.expect_value(t, f.messages[0].code, "PAR019")
				testing.expect_value(t, f.messages[0].message, "Syntax Error: Expected a comma, got a newline")
				testing.expect_value(t, f.messages[0].primary.start, item.offset)
				testing.expect_value(t, f.messages[0].primary.end, item.offset)
			}
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
subscript_kinds_and_omitted_slice_bounds_remain_explicit :: proc(t: ^testing.T) {
	Example :: struct {text: string, kind: syntax.Kind, children: int}
	examples := [?]Example{
		{"a[1]", .Index_Expression, 1},
		{"a[:]", .Slice_Expression, 1},
		{"a[1:]", .Slice_Expression, 2},
		{"a[:2]", .Slice_Expression, 2},
		{"a[low:high]", .Slice_Expression, 3},
		{"m[row, column]", .Matrix_Index_Expression, 3},
		{"a[1\n+2\n]", .Index_Expression, 1},
		{"a[ready ? 1 : 2 : end]", .Slice_Expression, 3},
	}
	for example in examples {
		f: Expression_Fixture
		if make_expression(t, example.text, &f) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
			root, _ := syntax.node(f.tree, f.result.expression)
			testing.expect_value(t, root.kind, example.kind)
			base, _ := syntax.first_child(f.tree, f.result.expression)
			subscript, _ := syntax.next_sibling(f.tree, base)
			value, _ := syntax.node(f.tree, subscript)
			testing.expect_value(t, value.kind, syntax.Kind.Subscript)
			child, _ := syntax.first_child(f.tree, subscript)
			count := 0
			for child != 0 {child, _ = syntax.next_sibling(f.tree, child); count += 1}
			testing.expect_value(t, count, example.children)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
postfix_control_and_inferred_assertions_keep_operators_and_labels :: proc(t: ^testing.T) {
	Example :: struct {text: string, kind: syntax.Kind}
	examples := [?]Example{
		{"ptr^^", .Dereference_Expression},
		{"value.?", .Type_Assertion_Expression},
		{"f() or_return", .Or_Return_Expression},
		{"f() or_break outer", .Or_Branch_Expression},
		{"f() or_continue", .Or_Branch_Expression},
		{"(f() or_return).x", .Selector_Expression},
		{"(f() or_break)^", .Dereference_Expression},
		{"object->method(2)", .Call_Expression},
		{"-f().x[1]", .Unary_Expression},
	}
	for example in examples {
		f: Expression_Fixture
		if make_expression(t, example.text, &f) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
			root, _ := syntax.node(f.tree, f.result.expression)
			testing.expect_value(t, root.kind, example.kind)
			testing.expect_value(t, expression_text(&f, f.result.expression), example.text)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
postfix_errors_recover_without_discarding_source_findings :: proc(t: ^testing.T) {
	Example :: struct {text, code: string}
	examples := [?]Example{
		{"value.", "PAR018"}, {"value->", "PAR018"},
		{"f(1 2)", "PAR019"}, {"f(1", "PAR020"},
		{"f(,1)", "PAR013"}, {"f(1:2)", "PAR019"},
		{"f(x=)", "PAR013"}, {"f(=1)", "PAR013"},
		{"a[]", "PAR013"}, {"a[1", "PAR021"},
		{"a[1..<2]", "PAR022"}, {"a[1,]", "PAR022"},
		{"f(..args, 1)", "PAR023"}, {"f(..args, ..other)", "PAR023"},
		{"f(..name=args)", "PAR023"},
		{"f() or_return.x", "PAR024"}, {"f() or_break[0]", "PAR024"},
		{"f() or_continue()", "PAR024"}, {"f() or_return^", "PAR024"},
		{"value++", "PAR017"}, {".Red()", "PAR014"}, {".Red.field", "PAR014"},
	}
	for example in examples {
		f: Expression_Fixture
		if make_expression(t, example.text, &f) {
			testing.expect(t, f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
			testing.expect_value(t, f.messages[0].code, example.code)
			if example.text == "f(..args, 1)" {
				testing.expect_value(t, f.messages[0].primary.start, u64(10))
				testing.expect_value(t, f.messages[0].primary.end, u64(11))
			}
			if example.text == "f(..name=args)" {
				testing.expect_value(t, f.messages[0].primary.start, u64(2))
				testing.expect_value(t, f.messages[0].primary.end, u64(4))
			}
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
invalid_selector_consumes_the_unexpected_token :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "value.+", &f) {return}
	testing.expect_value(t, f.result.diagnostic_count, 1)
	testing.expect_value(t, f.messages[0].code, "PAR018")
	testing.expect_value(t, f.messages[0].message, "Syntax Error: Expected a selector")
	testing.expect_value(t, f.messages[0].primary.start, u64(6))
	testing.expect_value(t, f.messages[0].primary.end, u64(6))
	root, _ := syntax.node(f.tree, f.result.expression)
	testing.expect_value(t, root.kind, syntax.Kind.Selector_Expression)
	testing.expect_value(t, expression_text(&f, f.result.expression), "value.+")
}

@(test)
subscript_range_context_is_restored_for_the_enclosing_expression :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "items[1]..<limit", &f, true) {return}
	testing.expect(t, !f.result.has_errors)
	root, _ := syntax.node(f.tree, f.result.expression)
	testing.expect_value(t, root.kind, syntax.Kind.Range_Expression)
	f2: Expression_Fixture
	defer destroy_expression_fixture(&f2)
	if !make_expression(t, "items[1..<2]", &f2, true) {return}
	testing.expect(t, f2.result.has_errors)
	testing.expect_value(t, f2.messages[0].code, "PAR022")
}

@(test)
deep_calls_and_long_argument_lists_use_only_explicit_scratch :: proc(t: ^testing.T) {
	bytes := make([]u8, 6001)
	defer delete(bytes)
	for i in 0..<2000 {bytes[2*i] = 'f'; bytes[2*i+1] = '('}
	bytes[4000] = '1'
	for i in 4001..<6001 {bytes[i] = ')'}
	f: Expression_Fixture
	if make_expression(t, string(bytes), &f) {
		testing.expect(t, !f.result.has_errors)
		testing.expect_value(t, f.result.region_count, 0)
	}
	destroy_expression_fixture(&f)
	length := copy(bytes, "f(")
	for _ in 0..<2000 {bytes[length] = '1'; bytes[length+1] = ','; length += 2}
	bytes[length] = ')'; length += 1
	f2: Expression_Fixture
	if make_expression(t, string(bytes[:length]), &f2) {
		testing.expect(t, !f2.result.has_errors)
		testing.expect_value(t, f2.result.region_count, 0)
	}
	destroy_expression_fixture(&f2)
}

@(test)
mixed_postfix_tokens_have_bounded_repeatable_recovery :: proc(t: ^testing.T) {
	alphabet := "ab012+-*/~^?:;,().[]= \n"
	seed: u32 = 0x192abc31
	for _ in 0..<1024 {
		bytes: [96]u8
		for &b in bytes {
			seed = seed ~ (seed << 13)
			seed = seed ~ (seed >> 17)
			seed = seed ~ (seed << 5)
			b = alphabet[int(seed % u32(len(alphabet)))]
		}
		f: Expression_Fixture
		_ = make_expression(t, string(bytes[:]), &f, true)
		destroy_expression_fixture(&f)
	}
}
