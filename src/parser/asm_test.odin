package parser

import "../syntax"
import "../diagnostic"
import "core:testing"

@(test)
asm_templates_retain_signature_and_body :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "asm(x: i32) -> i32 {}", &f) {return}
	testing.expect(t, !f.result.has_errors)
	testing.expect_value(t, f.result.region_count, 1)
	root, _ := syntax.node(f.tree, f.result.expression)
	testing.expect_value(t, root.kind, syntax.Kind.Asm_Template)
	child, _ := syntax.first_child(f.tree, f.result.expression)
	node, _ := syntax.node(f.tree, child)
	testing.expect_value(t, node.kind, syntax.Kind.Operator)
	testing.expect_value(t, expression_text(&f, child), "asm")
	found_body := false
	found_parameters := false
	for child != 0 {
		node, _ = syntax.node(f.tree, child)
		if node.kind == .Asm_Body_Region {found_body = true}
		if node.kind == .Parameter_List {found_parameters = true}
		child, _ = syntax.next_sibling(f.tree, child)
	}
	testing.expect(t, found_body)
	testing.expect(t, found_parameters)
}

@(test)
asm_template_and_group_layouts_parse_clean :: proc(t: ^testing.T) {
	Layout :: struct {text: string, regions: int}
	for layout in ([?]Layout{
		{"asm() {}", 1}, {"asm () {}", 1}, {"asm\n() {}", 1},
		{"asm(x: i32) {}", 1}, {"asm(x: i32, y: f32) -> (a: i32) {}", 1},
		{"asm() { mov eax, 1 }", 1}, {"asm() { x := \"{\" }", 1},
		{"asm { x }", 0}, {"asm { x, y }", 0}, {"asm { x, }", 0}, {"asm{\nx\n}", 0},
	}) {
		f: Expression_Fixture
		if make_expression(t, layout.text, &f) {
			testing.expect(t, !f.result.has_errors, layout.text)
			testing.expect_value(t, f.result.region_count, layout.regions)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
asm_template_findings_identify_structure_and_restrictions :: proc(t: ^testing.T) {
	Example :: struct {text, code: string}
	for example in ([?]Example{
		{"asm", "PAR142"}, {"asm()", "PAR142"}, {"asm() -> i32", "PAR142"},
		{"asm(x := 3) {}", "PAR142"}, {"asm(x: i32) -> i32 where x > 0 {}", "PAR142"},
		{"asm \"c\" (x: i32) {}", "PAR142"},
		{"asm {}", "PAR143"}, {"asm {", "PAR143"}, {"asm { x", "PAR143"},
		{"asm { x y }", "PAR143"}, {"asm {,}", "PAR143"},
	}) {
		f: Expression_Fixture
		if make_expression(t, example.text, &f) {
			testing.expect(t, f.result.has_errors, example.text)
			testing.expect_value(t, f.messages[0].code, example.code)
			testing.expect_value(t, f.messages[0].severity, diagnostic.Severity.Error)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
asm_templates_hand_off_whole_selections_in_type_context :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "asm() {}", &f, type_context = true) {return}
	testing.expect_value(t, f.result.expression, syntax.Node_ID(0))
	testing.expect_value(t, f.result.region_count, 1)
}

@(test)
asm_publication_is_atomic_and_independent_of_workspace_reuse :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "asm(x := 3) {}", &f) {return}
	nodes := make([]syntax.Node, f.result.node_count)
	defer delete(nodes)
	nodes[0].kind = .Invalid
	messages: [1]diagnostic.Message
	messages[0].code = "sentinel"
	for short_nodes in ([?]bool{true, false}) {
		result, error := parse_expression(f.snapshot, f.tokens, f.range, f.workspace, false, false, nodes[:len(nodes)-1] if short_nodes else nodes, messages[:] if short_nodes else messages[:0])
		testing.expect_value(t, error, Expression_Error.Insufficient_Buffers)
		testing.expect_value(t, result.diagnostic_count, 1)
		testing.expect_value(t, result.node_count, f.result.node_count)
		testing.expect(t, result.has_errors)
		testing.expect_value(t, nodes[0].kind, syntax.Kind.Invalid)
		testing.expect_value(t, messages[0].code, "sentinel")
	}
	_, reuse := measure_type(f.snapshot, f.tokens, {1, 2}, f.workspace, false)
	testing.expect_value(t, reuse, Expression_Error.None)
	destroy_expression_workspace(&f.workspace)
	root, _ := syntax.node(f.tree, f.result.expression)
	testing.expect_value(t, root.kind, syntax.Kind.Asm_Template)
	testing.expect_value(t, f.messages[0].code, "PAR142")
}

@(test)
asm_templates_keep_prior_errors_without_hiding_regions :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "asm(x: i32) {}", &f, upstream_has_errors = true) {return}
	testing.expect(t, f.result.has_errors)
	testing.expect_value(t, f.result.region_count, 1)
	testing.expect_value(t, f.result.diagnostic_count, 0)
	root, _ := syntax.node(f.tree, f.result.expression)
	testing.expect_value(t, root.kind, syntax.Kind.Asm_Template)
}

@(test)
deep_asm_groups_and_bodies_use_bounded_explicit_scratch :: proc(t: ^testing.T) {
	bytes := make([]u8, 100000)
	defer delete(bytes)
	length := copy(bytes, "asm {a")
	for _ in 0..<2000 {length += copy(bytes[length:], ",a")}
	length += copy(bytes[length:], "}")
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if make_expression(t, string(bytes[:length]), &f) {
		testing.expect(t, !f.result.has_errors)
		testing.expect_value(t, f.result.region_count, 0)
	}
	body := make([]u8, 100000)
	defer delete(body)
	used := copy(body, "asm() {")
	for _ in 0..<2000 {used += copy(body[used:], "mov eax, 1\n")}
	used += copy(body[used:], "}")
	g: Expression_Fixture
	defer destroy_expression_fixture(&g)
	if make_expression(t, string(body[:used]), &g) {
		testing.expect(t, !g.result.has_errors)
		testing.expect_value(t, g.result.region_count, 1)
	}
}
