package parser

import "../syntax"
import "../diagnostic"
import "core:testing"

@(test)
procedure_groups_retain_operator_and_ordered_entries :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "proc{add_int, pkg.add_f32}", &f) {return}
	testing.expect(t, !f.result.has_errors)
	testing.expect_value(t, f.result.region_count, 0)
	root, _ := syntax.node(f.tree, f.result.expression)
	testing.expect_value(t, root.kind, syntax.Kind.Procedure_Group)
	child, _ := syntax.first_child(f.tree, f.result.expression)
	kinds := [?]syntax.Kind{.Operator, .Identifier_Expression, .Selector_Expression}
	texts := [?]string{"proc", "add_int", "pkg.add_f32"}
	for i in 0..<len(kinds) {
		node, _ := syntax.node(f.tree, child)
		testing.expect_value(t, node.kind, kinds[i])
		testing.expect_value(t, expression_text(&f, child), texts[i])
		child, _ = syntax.next_sibling(f.tree, child)
	}
	testing.expect_value(t, child, syntax.Node_ID(0))
}

@(test)
procedure_group_layouts_keep_source_order_and_newline_roles :: proc(t: ^testing.T) {
	for text in ([?]string{
		"proc{a}", "proc {a}", "proc{a,}", "proc{a,b,c}",
		"proc{a,\nb}", "proc{\na,\nb,\n}", "proc{(a)}", "proc{pkg.a}",
	}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {
			testing.expect(t, !f.result.has_errors, text)
			testing.expect_value(t, f.result.region_count, 0)
		}
		destroy_expression_fixture(&f)
	}
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "proc{a}", &f, type_context = true) {return}
	testing.expect_value(t, f.result.expression, syntax.Node_ID(0))
	testing.expect_value(t, f.result.region_count, 1)
}

@(test)
procedure_group_findings_identify_structure_and_entry_roles :: proc(t: ^testing.T) {
	Example :: struct {text, code: string}
	for example in ([?]Example{
		{"proc{,}", "PAR135"}, {"proc{a", "PAR135"},
		{"proc{a b}", "PAR135"}, {"proc{a; b}", "PAR135"}, {"proc{a,,b}", "PAR135"},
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
procedure_group_entries_parse_without_eager_findings :: proc(t: ^testing.T) {
	// Empty groups and non-name entries keep their nodes with no
	// grammar findings: membership validity is a checking
	// obligation, so the driver reports those shapes.
	for text in ([?]string{
		"proc{}", "proc{a(1)}", "proc{1}",
		"proc{-a}", "proc{a + b}", "proc{(a)}", "proc{proc(x: int) -> int { return x }}",
	}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {
			testing.expect(t, !f.result.has_errors, text)
			testing.expect_value(t, f.result.diagnostic_count, 0)
			root, _ := syntax.node(f.tree, f.result.expression)
			testing.expect_value(t, root.kind, syntax.Kind.Procedure_Group)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
procedure_group_publication_is_atomic_and_independent_of_workspace_reuse :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "proc{a", &f) {return}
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
	testing.expect_value(t, root.kind, syntax.Kind.Procedure_Group)
	testing.expect_value(t, f.messages[0].code, "PAR135")
}

@(test)
procedure_groups_keep_prior_errors_without_hiding_valid_entries :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "proc{first, second}", &f, upstream_has_errors = true) {return}
	testing.expect(t, f.result.has_errors)
	testing.expect_value(t, f.result.region_count, 0)
	testing.expect_value(t, f.result.diagnostic_count, 0)
	root, _ := syntax.node(f.tree, f.result.expression)
	testing.expect_value(t, root.kind, syntax.Kind.Procedure_Group)
}

@(test)
procedure_group_opaque_entries_preserve_whole_selection_and_prior_errors :: proc(t: ^testing.T) {
	for text in ([?]string{"proc{#opaque_operand}", "proc{a, #opaque_operand}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, upstream_has_errors = true) {
			testing.expect(t, f.result.has_errors)
			testing.expect_value(t, f.result.expression, syntax.Node_ID(0))
			testing.expect_value(t, f.result.region_count, 1)
			testing.expect_value(t, f.result.diagnostic_count, 0)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
deep_procedure_group_entries_use_bounded_explicit_scratch :: proc(t: ^testing.T) {
	bytes := make([]u8, 100000)
	defer delete(bytes)
	length := copy(bytes, "proc{a")
	for _ in 0..<2000 {length += copy(bytes[length:], ",a")}
	length += copy(bytes[length:], "}")
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if make_expression(t, string(bytes[:length]), &f) {
		testing.expect(t, !f.result.has_errors)
		testing.expect_value(t, f.result.region_count, 0)
	}
}

@(test)
mixed_procedure_group_tokens_recover_deterministically_in_both_entry_contexts :: proc(t: ^testing.T) {
	words := [?]string{"proc", "{", "}", "a", "pkg", ".", ",", ";", ":", "(", ")", "1", "+", "\n", "where"}
	seed: u32 = 0x6d1f04b9
	for _ in 0..<2048 {
		bytes: [2048]u8
		length := copy(bytes[:], "proc{")
		for _ in 0..<64 {
			seed = seed ~ (seed << 13); seed = seed ~ (seed >> 17); seed = seed ~ (seed << 5)
			length += copy(bytes[length:], words[int(seed % u32(len(words)))])
			bytes[length] = ' '; length += 1
		}
		for mode in ([?]bool{false, true}) {
			f: Expression_Fixture
			_ = make_expression(t, string(bytes[:length]), &f, type_context = mode)
			destroy_expression_fixture(&f)
		}
	}
}
