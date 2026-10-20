package parser

import "../syntax"
import "../diagnostic"
import "core:testing"

@(test)
for_headers_preserve_each_written_role_without_invented_defaults :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{for i:=0; i<3; i+=1 {use(i)}}", &f, body_context = true) {return}
	testing.expect(t, !f.result.has_errors)
	testing.expect_value(t, f.result.region_count, 0)
	statement, _ := syntax.first_child(f.tree, f.result.expression)
	node, _ := syntax.node(f.tree, statement)
	testing.expect_value(t, node.kind, syntax.Kind.For_Statement)
	kinds := [?]syntax.Kind{.Operator, .Local_Declaration, .Operator, .Condition, .Operator, .Assignment_Statement, .Block_Statement}
	texts := [?]string{"for", "i:=0", ";", "i<3", ";", "i+=1", "{use(i)}"}
	child, _ := syntax.first_child(f.tree, statement)
	for kind, i in kinds {
		node, _ = syntax.node(f.tree, child)
		testing.expect_value(t, node.kind, kind)
		testing.expect_value(t, expression_text(&f, child), texts[i])
		child, _ = syntax.next_sibling(f.tree, child)
	}
	testing.expect_value(t, child, syntax.Node_ID(0))
	for text in ([?]string{"{for {break}}", "{for ready {run()}}", "{for ;; {break}}", "{for ; ready; {run()}}", "{for ;; step() {break}}", "{for i:=0; ; i+=1 {break}}", "{for prepare(); ready; step() {}}"}) {
		f2: Expression_Fixture
		if make_expression(t, text, &f2, body_context = true) {testing.expect(t, !f2.result.has_errors)}
		destroy_expression_fixture(&f2)
	}
}

@(test)
iteration_loops_preserve_bindings_range_and_optional_initializer :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{for offset:=2; value, index in values {use(offset+value+index)}}", &f, body_context = true) {return}
	testing.expect(t, !f.result.has_errors)
	statement, _ := syntax.first_child(f.tree, f.result.expression)
	node, _ := syntax.node(f.tree, statement)
	testing.expect_value(t, node.kind, syntax.Kind.Range_For_Statement)
	child, _ := syntax.first_child(f.tree, statement)
	kinds := [?]syntax.Kind{.Operator, .Local_Declaration, .Operator, .Iteration_Clause, .Block_Statement}
	iteration: syntax.Node_ID
	for kind in kinds {
		node, _ = syntax.node(f.tree, child)
		testing.expect_value(t, node.kind, kind)
		if kind == .Iteration_Clause {iteration = child}
		child, _ = syntax.next_sibling(f.tree, child)
	}
	bindings, _ := syntax.first_child(f.tree, iteration)
	op, _ := syntax.next_sibling(f.tree, bindings)
	value, _ := syntax.next_sibling(f.tree, op)
	testing.expect_value(t, expression_text(&f, bindings), "value, index")
	testing.expect_value(t, expression_text(&f, op), "in")
	testing.expect_value(t, expression_text(&f, value), "values")
	for text in ([?]string{"{for i in 0..<4 {use(i)}}", "{for i in 0..=4 {use(i)}}", "{for &value, index in values {}}", "{for _ in values {}}", "{for ; value in values {}}"}) {
		f2: Expression_Fixture
		if make_expression(t, text, &f2, body_context = true) {testing.expect(t, !f2.result.has_errors); testing.expect_value(t, f2.result.region_count, 0)}
		destroy_expression_fixture(&f2)
	}
}

@(test)
loop_headers_keep_brace_and_membership_context_local :: proc(t: ^testing.T) {
	for text in ([?]string{
		"{for !ready {}}", "{for a && b {}}", "{for ready ? a : b {}}",
		"{for cast(bool) value {}}", "{for (x in set) {break}}", "{for (x not_in set) {break}}",
		"{for accept(Point{1}) {}}", "{for values[Point{1}.x] {}}",
		"{for value in ([]int{1,2}) {}}", "{for i in start()..<end() {}}",
		"{for value:=test(x in set); value; step() {}}",
		"{for value in (choose(a in b)) {}}", "{for value in values {} x:=Point{1}}",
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
	if !make_expression(t, "{for x in []int{1} {_=x}}", &f, body_context = true) {return}
	statement, _ := syntax.first_child(f.tree, f.result.expression)
	op, _ := syntax.first_child(f.tree, statement)
	iteration, _ := syntax.next_sibling(f.tree, op)
	body, _ := syntax.next_sibling(f.tree, iteration)
	testing.expect_value(t, expression_text(&f, body), "{1}")
}

@(test)
loop_body_lines_and_do_statements_keep_their_own_terminators :: proc(t: ^testing.T) {
	for text in ([?]string{"{for ready\n{}}", "{for x in values\n{}}", "{for i:=0;\ni<3;\ni+=1\n{}}", "{for do break}", "{for ready do return}", "{for x in values do use(x)}", "{for ready do if other {run()} else {fallback()}}", "{for ready do for other do break}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {testing.expect(t, !f.result.has_errors)}
		destroy_expression_fixture(&f)
	}
}

@(test)
loop_recovery_identifies_missing_header_roles_and_invalid_do_bodies :: proc(t: ^testing.T) {
	Example :: struct {text, code: string}
	for example in ([?]Example{
		{"{for in values {}}", "PAR061"},
		{"{for i:=0; i<3 {}}", "PAR062"}, {"{for i:=0; {}}", "PAR062"},
		{"{for i:=0\ni<3; i+=1 {}}", "PAR062"}, {"{for i:=0; i<3\ni+=1 {}}", "PAR062"},
		{"{for value=true {}}", "PAR063"}, {"{for i:=0; i=1; i+=1 {}}", "PAR063"},
		{"{for i:=0;; {}}", "PAR064"}, {"{for ready return}", "PAR065"},
		{"{for true do\nrun()}", "PAR059"}, {"{for\ntrue do run()}", "PAR059"},
		{"{for true do {}}", "PAR060"}, {"{for do;}", "PAR060"}, {"{for do}", "PAR060"},
		{"{for x in {}}", "PAR013"}, {"{for x in values, other {}}", "PAR065"},
		{"{for a,b {}}", "PAR049"}, {"{for x not_in values {}}", "PAR065"},
		{"{for v in [3]int{1, 2, 3} {}}", "PAR049"},
	}) {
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
loops_preserve_checking_and_effect_syntax_without_semantic_guesses :: proc(t: ^testing.T) {
	for text in ([?]string{"{for false {missing()}}", "{for 1 {effect()}}", "{for a,b,c in values {}}", "{for i:=0; i<1; j:=0 {}}", "{for i in missing() {return; effect()}}", "{for value in values {defer effect(); continue; effect()}}", "{for {break missing}}"}) {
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
loops_keep_nested_procedure_obligations_and_opaque_body_handoffs :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{for callback:=(proc()->bool{return true}); callback(); step() {nested::proc(){}}}", &f, upstream_has_errors = true, body_context = true) {return}
	testing.expect(t, f.result.has_errors)
	testing.expect_value(t, f.result.diagnostic_count, 0)
	testing.expect_value(t, f.result.region_count, 2)
	testing.expect(t, f.result.expression != 0)
	for text in ([?]string{"{for #opaque_operand(ready) {}}", "{for x in values {#partial #opaque_operand switch x {}}}", "{for i:=0;; {#bounds_check #opaque_operand()}}", "{outer: for {#bounds_check #opaque_operand(); break outer}}", "{#reverse #opaque_operand for x in values {}}"}) {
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
loop_publication_is_atomic_and_independent_of_scratch_reuse :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{for i:=0;; {break}}", &f, body_context = true) {return}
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
	_, reuse_error := measure_expression(f.snapshot, f.tokens, {1, 2}, f.workspace, false, false)
	testing.expect_value(t, reuse_error, Expression_Error.None)
	destroy_expression_workspace(&f.workspace)
	root, _ := syntax.node(f.tree, f.result.expression)
	testing.expect_value(t, root.kind, syntax.Kind.Block_Statement)
}

@(test)
deep_loop_bodies_and_do_recovery_use_only_explicit_scratch :: proc(t: ^testing.T) {
	bytes := make([]u8, 70000)
	defer delete(bytes)
	for form in 0..<3 {
		length := copy(bytes, "{")
		for _ in 0..<2000 {length += copy(bytes[length:], "for x in a {" if form == 0 else "for do " if form == 1 else "for i:=0;; do ")}
		length += copy(bytes[length:], "break")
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
mixed_loop_tokens_have_bounded_repeatable_recovery :: proc(t: ^testing.T) {
	words := [?]string{"for", "in", "not_in", "if", "else", "do", "return", "defer", "true", "x", "0", "!", "{", "}", "(", ")", "[", "]", "=", ":", ",", ";", "..<", "..=", "\n", "+="}
	seed: u32 = 0x6aa139e2
	for _ in 0..<2048 {
		bytes: [1024]u8
		length := copy(bytes[:], "{for ")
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
