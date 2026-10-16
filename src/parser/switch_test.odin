package parser

import "../syntax"
import "../diagnostic"
import "core:testing"

@(test)
value_switches_preserve_initializers_values_and_ordered_case_roles :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{switch value:=read(); value {case 1, 2: use(value); case: fallback()}}", &f, body_context = true) {return}
	testing.expect(t, !f.result.has_errors)
	testing.expect_value(t, f.result.region_count, 0)
	statement, _ := syntax.first_child(f.tree, f.result.expression)
	node, _ := syntax.node(f.tree, statement)
	testing.expect_value(t, node.kind, syntax.Kind.Switch_Statement)
	child, _ := syntax.first_child(f.tree, statement)
	kinds := [?]syntax.Kind{.Operator, .Local_Declaration, .Operator, .Switch_Value, .Switch_Body}
	texts := [?]string{"switch", "value:=read()", ";", "value", "{case 1, 2: use(value); case: fallback()}"}
	body: syntax.Node_ID
	for kind, i in kinds {
		node, _ = syntax.node(f.tree, child)
		testing.expect_value(t, node.kind, kind)
		testing.expect_value(t, expression_text(&f, child), texts[i])
		body = child
		child, _ = syntax.next_sibling(f.tree, child)
	}
	testing.expect_value(t, child, syntax.Node_ID(0))
	clause, _ := syntax.first_child(f.tree, body)
	op, _ := syntax.first_child(f.tree, clause)
	values, _ := syntax.next_sibling(f.tree, op)
	colon, _ := syntax.next_sibling(f.tree, values)
	statements, _ := syntax.next_sibling(f.tree, colon)
	testing.expect_value(t, expression_text(&f, op), "case")
	testing.expect_value(t, expression_text(&f, values), "1, 2")
	testing.expect_value(t, expression_text(&f, colon), ":")
	node, _ = syntax.node(f.tree, statements)
	testing.expect_value(t, node.kind, syntax.Kind.Case_Body)
	clause, _ = syntax.next_sibling(f.tree, clause)
	op, _ = syntax.first_child(f.tree, clause)
	colon, _ = syntax.next_sibling(f.tree, op)
	testing.expect_value(t, expression_text(&f, colon), ":")
}

@(test)
headerless_and_empty_case_switches_have_no_invented_values_or_bodies :: proc(t: ^testing.T) {
	for text in ([?]string{"{switch {}}", "{switch {case ready: run(); case: return}}", "{switch value:=read(); {case value>0: return}}", "{switch value {case 1: case 2: case:}}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
			for node in f.nodes[:f.result.node_count] {
				testing.expect(t, node.kind != .Condition)
			}
		}
		destroy_expression_fixture(&f)
	}
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{switch {case:}}", &f, body_context = true) {return}
	for node in f.nodes[:f.result.node_count] {
		testing.expect(t, node.kind != .Switch_Value && node.kind != .Case_Body && node.kind != .Expression_List)
	}
}

@(test)
type_switches_have_distinct_binding_and_case_type_roles :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{switch value in input {case int, string: use(value); case: fallback()}}", &f, body_context = true) {return}
	testing.expect(t, !f.result.has_errors)
	testing.expect_value(t, f.result.region_count, 0)
	statement, _ := syntax.first_child(f.tree, f.result.expression)
	node, _ := syntax.node(f.tree, statement)
	testing.expect_value(t, node.kind, syntax.Kind.Type_Switch_Statement)
	op, _ := syntax.first_child(f.tree, statement)
	clause, _ := syntax.next_sibling(f.tree, op)
	node, _ = syntax.node(f.tree, clause)
	testing.expect_value(t, node.kind, syntax.Kind.Type_Switch_Clause)
	bindings, _ := syntax.first_child(f.tree, clause)
	in_operator, _ := syntax.next_sibling(f.tree, bindings)
	value, _ := syntax.next_sibling(f.tree, in_operator)
	testing.expect_value(t, expression_text(&f, bindings), "value")
	testing.expect_value(t, expression_text(&f, in_operator), "in")
	testing.expect_value(t, expression_text(&f, value), "input")
	for text in ([?]string{"{switch _ in input {case ^int: return}}", "{switch a,b in input {case int: return}}", "{switch &value in input {case int: return}}", "{switch value in input {case int in types: return}}"}) {
		f2: Expression_Fixture
		if make_expression(t, text, &f2, body_context = true) {testing.expect(t, !f2.result.has_errors)}
		destroy_expression_fixture(&f2)
	}
}

@(test)
switch_header_and_case_expression_contexts_restore_independently :: proc(t: ^testing.T) {
	for text in ([?]string{
		"{switch cast(int) value {case 0..<3, 4..=6: run()}}",
		"{switch (Point{1}) {case Point{1}: return}}",
		"{switch select(Point{1}) {case call(Point{1}): return}}",
		"{switch values[Point{1}.x] {case 1: return}}",
		"{switch (value in set) {case true: return}}",
		"{switch {case value in set: return}}",
		"{switch value {case ready ? 1 : 2: return}}",
		"{switch value in input {case []int, map[string]int: return}}",
		"{switch value {case values[0:2]: return}}",
	}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {testing.expect(t, !f.result.has_errors); testing.expect_value(t, f.result.region_count, 0)}
		destroy_expression_fixture(&f)
	}
}

@(test)
switch_newline_rules_keep_headers_case_lists_and_statements_separate :: proc(t: ^testing.T) {
	for text in ([?]string{"{switch value\n{case 1:\nrun()\ncase:\nreturn\n}}", "{switch value:=read();\nvalue\n{case 1,\n2:\nreturn\n}}", "{switch value in input\n{case int:\nreturn\n}}", "{switch value {case (1\n): return}}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {testing.expect(t, !f.result.has_errors)}
		destroy_expression_fixture(&f)
	}
}

@(test)
switch_recovery_reports_header_case_and_body_constraints :: proc(t: ^testing.T) {
	Example :: struct {text, code: string}
	for example in ([?]Example{
		{"{switch value=true {case:}}", "PAR066"}, {"{switch ; true {case:}}", "PAR066"},
		{"{switch in input {case int:}}", "PAR067"},
		{"{switch value {case 1 return}}", "PAR068"}, {"{switch value {case 1\n: return}}", "PAR068"},
		{"{switch value do return}", "PAR069"}, {"{switch value {effect(); case: return}}", "PAR070"},
		{"{switch }", "PAR069"},
		{"{switch value {case: return", "PAR071"},
		{"{switch value:=read()\nvalue {case:}}", "PAR057"},
		{"{switch value {case 1,: return}}", "PAR013"},
		{"{switch value in input {case 0..<2: return}}", "PAR068"},
		{"{switch init(); value in input {case int: return}}", "PAR069"},
		{"{switch value {case 1: local:=union{!}; _=local; case: return}}", "PAR025"},
	}) {
		f: Expression_Fixture
		if make_expression(t, example.text, &f, body_context = true) {
			testing.expect(t, f.result.has_errors)
			testing.expect(t, f.result.diagnostic_count > 0)
			testing.expect_value(t, f.messages[0].code, example.code)
			testing.expect_value(t, f.result.region_count, 0)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
case_delimiters_survive_missing_statement_separators :: proc(t: ^testing.T) {
	for text in ([?]string{"{switch value {case 1: run() case 2: return}}", "{switch value {case 1: return case 2: return}}", "{switch value {case 1: x:= case 2: return}}", "{switch value {case 1: run( case 2: return}}", "{switch value {case 1: x:=Point{ case 2: return}}", "{switch value {case 1: x:=proc( case 2: return}}", "{switch value {case 1: if ready {run() case 2: return}}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {
			testing.expect(t, f.result.has_errors)
			count := 0
			for node in f.nodes[:f.result.node_count] {if node.kind == .Case_Clause {count += 1}}
			testing.expect_value(t, count, 2)
			testing.expect_value(t, f.result.region_count, 0)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
switches_preserve_all_cases_without_semantic_selection_or_branch_guesses :: proc(t: ^testing.T) {
	for text in ([?]string{"{switch 1 {case 2: missing()}}", "{switch 1 {case 1: run(); case 1: other()}}", "{switch 1 {case: run(); case: other()}}", "{switch input {case: fallthrough}}", "{switch value in input {case int: fallthrough; case string: run()}}", "{switch input {case 0: return; effect()}}"}) {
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
switches_keep_nested_procedure_obligations_and_opaque_handoffs :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{switch callback:=(proc()->int{return 1}); callback() {case 0: first::proc(){}; case: second::proc(){}}}", &f, upstream_has_errors = true, body_context = true) {return}
	testing.expect(t, f.result.has_errors)
	testing.expect_value(t, f.result.diagnostic_count, 0)
	testing.expect_value(t, f.result.region_count, 3)
	testing.expect(t, f.result.expression != 0)
	for text in ([?]string{"{switch #opaque_operand(value) {case:}}", "{switch value {case #opaque_operand: return}}", "{switch value {case: outer: {#bounds_check #opaque_operand(); break outer}}}", "{switch value {case: #bounds_check #opaque_operand()}}", "{#partial #opaque_operand switch value {case:}}"}) {
		f2: Expression_Fixture
		if make_expression(t, text, &f2, upstream_has_errors = true, body_context = true) {
			testing.expect(t, f2.result.has_errors)
			testing.expect_value(t, f2.result.region_count, 1)
			testing.expect_value(t, f2.result.expression, syntax.Node_ID(0))
			testing.expect_value(t, f2.result.diagnostic_count, 0)
		}
		destroy_expression_fixture(&f2)
	}
}

@(test)
switch_publication_is_atomic_and_independent_of_scratch_reuse :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{switch value {case 1 return}}", &f, body_context = true) {return}
	nodes := make([]syntax.Node, f.result.node_count)
	defer delete(nodes)
	nodes[0].kind = .Invalid
	messages: [2]diagnostic.Message
	messages[0].code = "sentinel"
	required, error := parse_body(f.snapshot, f.tokens, f.range, f.workspace, false, nodes, messages[:0])
	testing.expect_value(t, error, Expression_Error.Insufficient_Buffers)
	testing.expect_value(t, required.node_count, f.result.node_count)
	testing.expect_value(t, nodes[0].kind, syntax.Kind.Invalid)
	testing.expect_value(t, messages[0].code, "sentinel")
	_, reuse_error := measure_type(f.snapshot, f.tokens, {1, 2}, f.workspace, false)
	testing.expect_value(t, reuse_error, Expression_Error.None)
	destroy_expression_workspace(&f.workspace)
	root, _ := syntax.node(f.tree, f.result.expression)
	testing.expect_value(t, root.kind, syntax.Kind.Block_Statement)
}

@(test)
deep_switches_empty_cases_and_missing_colon_recovery_use_explicit_scratch :: proc(t: ^testing.T) {
	bytes := make([]u8, 60000)
	defer delete(bytes)
	for form in 0..<3 {
		length := copy(bytes, "{" if form == 0 else "{switch x {")
		for _ in 0..<2000 {length += copy(bytes[length:], "switch x {case 1:" if form == 0 else "case:" if form == 1 else "case x ")}
		if form == 0 {
			length += copy(bytes[length:], "return")
			for _ in 0..<2000 {bytes[length] = '}'; length += 1}
		} else {bytes[length] = '}'; length += 1}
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
mixed_switch_tokens_have_bounded_repeatable_recovery :: proc(t: ^testing.T) {
	words := [?]string{"switch", "case", "in", "for", "if", "else", "return", "fallthrough", "true", "x", "0", "!", "{", "}", "(", ")", "[", "]", "=", ":", ",", ";", "..<", "..=", "\n", "+=", "proc", "struct", "union", "enum", "cast", "defer"}
	seed: u32 = 0x395a0b17
	for _ in 0..<2048 {
		bytes: [1024]u8
		length := copy(bytes[:], "{switch ")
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
