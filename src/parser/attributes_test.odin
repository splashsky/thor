package parser

import "../syntax"
import "../diagnostic"
import "core:testing"

@(test)
attributes_retain_ordered_groups_names_values_and_declaration_attachment :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{@cold\n@(custom=0x10, require_results) f::proc()->int{return 1}}", &f, body_context = true) {return}
	testing.expect(t, !f.result.has_errors)
	testing.expect_value(t, f.result.region_count, 1)
	attachment, _ := syntax.first_child(f.tree, f.result.expression)
	node, _ := syntax.node(f.tree, attachment)
	testing.expect_value(t, node.kind, syntax.Kind.Attributed_Declaration)
	list, _ := syntax.first_child(f.tree, attachment)
	declaration, _ := syntax.next_sibling(f.tree, list)
	decl_node, _ := syntax.node(f.tree, declaration)
	testing.expect_value(t, decl_node.kind, syntax.Kind.Local_Declaration)
	testing.expect_value(t, expression_text(&f, declaration), "f::proc()->int{return 1}")
	group, _ := syntax.first_child(f.tree, list)
	at, _ := syntax.first_child(f.tree, group)
	name, _ := syntax.next_sibling(f.tree, at)
	testing.expect_value(t, expression_text(&f, at), "@")
	testing.expect_value(t, expression_text(&f, name), "cold")
	group, _ = syntax.next_sibling(f.tree, group)
	at, _ = syntax.first_child(f.tree, group)
	arguments, _ := syntax.next_sibling(f.tree, at)
	testing.expect_value(t, expression_text(&f, arguments), "(custom=0x10, require_results)")
	entry, _ := syntax.first_child(f.tree, arguments)
	child, _ := syntax.first_child(f.tree, entry)
	for text in ([?]string{"custom", "=", "0x10"}) {
		testing.expect_value(t, expression_text(&f, child), text)
		child, _ = syntax.next_sibling(f.tree, child)
	}
	testing.expect_value(t, child, syntax.Node_ID(0))
	entry, _ = syntax.next_sibling(f.tree, entry)
	testing.expect_value(t, expression_text(&f, entry), "require_results")
	end, _ := syntax.next_sibling(f.tree, group)
	testing.expect_value(t, end, syntax.Node_ID(0))
}

@(test)
attribute_grammar_keeps_name_policy_duplicates_and_values_semantic :: proc(t: ^testing.T) {
	for text in ([?]string{
		"{@() x:=1}", "{@unknown x:=1}", "{@(private=\"file\") x:=1}",
		"{@(cold,cold) f::proc(){}}", "{@(require_results=true) f::proc(){}}",
		"{@(custom=missing(T{1})) x:=0}", "{@() using x:=Record{1}}",
		"{defer @() x:=1}", "{if true {@cold f::proc(){}}}",
		"{switch 1 {case: @() x:=1;_=x}}", "{@(a=(1\n),b=call((2\n)),) x:=0}",
		"{@cold\n@()\n@(a=2\n)\nx:=1}",
	}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {testing.expect(t, !f.result.has_errors, text)}
		destroy_expression_fixture(&f)
	}
}

@(test)
attribute_attachment_and_list_recovery_keep_human_source_findings :: proc(t: ^testing.T) {
	Example :: struct {text, code: string}
	for example in ([?]Example{
		{"{@{}}", "PAR105"}, {"{@(42) x:=1}", "PAR106"},
		{"{@(cold require_results) f::proc(){}}", "PAR107"},
		{"{@(cold\nrequire_results) f::proc(){}}", "PAR107"},
		{"{@(cold;) f::proc(){}}", "PAR107"}, {"{@(cold}", "PAR107"},
		{"{@(name=) x:=1}", "PAR013"}, {"{@cold return}", "PAR108"},
		{"{@cold {}}", "PAR108"}, {"{@cold; x:=1}", "PAR108"},
		{"{x:=0;@cold x=1}", "PAR108"}, {"{@cold if true {}}", "PAR108"},
		{"{@cold}", "PAR108"},
	}) {
		f: Expression_Fixture
		if make_expression(t, example.text, &f, body_context = true) {
			testing.expect(t, f.result.has_errors, example.text)
			testing.expect_value(t, f.messages[0].code, example.code)
			testing.expect_value(t, f.messages[0].severity, diagnostic.Severity.Error)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
attribute_values_and_initializers_keep_independent_procedure_body_obligations :: proc(t: ^testing.T) {
	for prior in ([?]bool{false,true}) {
		f: Expression_Fixture
		if make_expression(t, "{@(custom=proc(){}) f::proc(){@cold return}}", &f, body_context = true, upstream_has_errors = prior) {
			testing.expect_value(t, f.result.has_errors, prior)
			testing.expect_value(t, f.result.diagnostic_count, 0)
			testing.expect_value(t, f.result.region_count, 2)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
attributed_opaque_values_headers_and_foreign_forms_preserve_whole_body_obligations :: proc(t: ^testing.T) {
	for text in ([?]string{
		"{@cold x:=#opaque_operand}", "{@(custom=#opaque_operand) x:=0}",
		"{@(42) x:=#opaque_operand}", "{@cold foreign {f::proc() ---}}",
		"{@cold import \"local\"}", "{if @() x:=1;true {}}",
	}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true, upstream_has_errors = true) {
			testing.expect(t, f.result.has_errors)
			testing.expect_value(t, f.result.expression, syntax.Node_ID(0))
			testing.expect_value(t, f.result.region_count, 1)
			testing.expect_value(t, f.result.diagnostic_count, 0)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
attribute_publication_is_atomic_and_independent_of_workspace_reuse :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{@cold return}", &f, body_context = true) {return}
	nodes := make([]syntax.Node, f.result.node_count)
	defer delete(nodes)
	nodes[0].kind = .Invalid
	messages: [1]diagnostic.Message
	messages[0].code = "sentinel"
	for short_nodes in ([?]bool{true,false}) {
		result, error := parse_body(f.snapshot, f.tokens, f.range, f.workspace, false, nodes[:len(nodes)-1] if short_nodes else nodes, messages[:] if short_nodes else messages[:0])
		testing.expect_value(t, error, Expression_Error.Insufficient_Buffers)
		testing.expect_value(t, result.node_count, f.result.node_count)
		testing.expect_value(t, result.diagnostic_count, 1)
		testing.expect(t, result.has_errors)
		testing.expect_value(t, nodes[0].kind, syntax.Kind.Invalid)
		testing.expect_value(t, messages[0].code, "sentinel")
	}
	_, reuse := measure_type(f.snapshot, f.tokens, {1,2}, f.workspace, false)
	testing.expect_value(t, reuse, Expression_Error.None)
	destroy_expression_workspace(&f.workspace)
	root, _ := syntax.node(f.tree, f.result.expression)
	testing.expect_value(t, root.kind, syntax.Kind.Block_Statement)
	testing.expect_value(t, f.messages[0].code, "PAR108")
}

@(test)
long_attribute_chains_and_nested_blocks_use_bounded_explicit_scratch :: proc(t: ^testing.T) {
	bytes := make([]u8, 100000)
	defer delete(bytes)
	for form in 0..<3 {
		length := copy(bytes, "" if form == 2 else "{")
		for _ in 0..<2000 {length += copy(bytes[length:], "@cold " if form == 0 else "@(custom=0) " if form == 1 else "{@cold x:=1;")}
		length += copy(bytes[length:], "x:=1}" if form != 2 else "")
		if form == 2 {for _ in 0..<2000 {length += copy(bytes[length:], "}")}}
		f: Expression_Fixture
		if make_expression(t, string(bytes[:length]), &f, body_context = true) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
			groups := 0
			for node in f.nodes[:f.result.node_count] {if node.kind == .Attribute_Group {groups += 1}}
			testing.expect_value(t, groups, 2000)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
mixed_attribute_tokens_recover_with_owned_repeatable_body_outputs :: proc(t: ^testing.T) {
	words := [?]string{"@", "cold", "private", "custom", "require_results", "x", "int", "2", "\"file\"", "proc", "return", "if", "defer", "import", "foreign", "#", "(", ")", "{", "}", "[", "]", ":", ",", ";", "=", "->", "+", "\n", "case"}
	seed: u32 = 0x419ac731
	for _ in 0..<2048 {
		bytes: [2048]u8
		length := copy(bytes[:], "{@(")
		for _ in 0..<64 {
			seed = seed ~ (seed << 13); seed = seed ~ (seed >> 17); seed = seed ~ (seed << 5)
			length += copy(bytes[length:], words[int(seed % u32(len(words)))])
			bytes[length] = ' '; length += 1
		}
		f: Expression_Fixture
		_ = make_expression(t, string(bytes[:length]), &f, body_context = true)
		destroy_expression_fixture(&f)
	}
}
