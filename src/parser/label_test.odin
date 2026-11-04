package parser

import "../syntax"
import "../diagnostic"
import "core:testing"

@(test)
labels_preserve_declaration_colon_and_each_eligible_attachment :: proc(t: ^testing.T) {
	Example :: struct {text: string, kind: syntax.Kind}
	for example in ([?]Example{
		{"{exit: {break exit}}", .Block_Statement},
		{"{exit: if ready {break exit} else {fallback()}}", .If_Statement},
		{"{exit: for {break exit}}", .For_Statement},
		{"{exit: for value in values {break exit}}", .Range_For_Statement},
		{"{exit: switch value {case: break exit}}", .Switch_Statement},
		{"{exit: switch value in input {case int: break exit}}", .Type_Switch_Statement},
	}) {
		f: Expression_Fixture
		if make_expression(t, example.text, &f, body_context = true) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
			statement, _ := syntax.first_child(f.tree, f.result.expression)
			node, _ := syntax.node(f.tree, statement)
			testing.expect_value(t, node.kind, syntax.Kind.Labeled_Statement)
			declaration, _ := syntax.first_child(f.tree, statement)
			attachment, _ := syntax.next_sibling(f.tree, declaration)
			node, _ = syntax.node(f.tree, declaration)
			testing.expect_value(t, node.kind, syntax.Kind.Label_Declaration)
			testing.expect_value(t, expression_text(&f, declaration), "exit:")
			name, _ := syntax.first_child(f.tree, declaration)
			colon, _ := syntax.next_sibling(f.tree, name)
			node, _ = syntax.node(f.tree, name)
			testing.expect_value(t, node.kind, syntax.Kind.Name)
			testing.expect_value(t, expression_text(&f, name), "exit")
			testing.expect_value(t, expression_text(&f, colon), ":")
			node, _ = syntax.node(f.tree, attachment)
			testing.expect_value(t, node.kind, example.kind)
			following, _ := syntax.next_sibling(f.tree, attachment)
			testing.expect_value(t, following, syntax.Node_ID(0))
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
label_definitions_and_branch_names_keep_independent_source_roles :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{outer: for {inner: {break outer}; value:=call() or_continue outer; break inner}}", &f, body_context = true) {return}
	testing.expect(t, !f.result.has_errors)
	labels, branches, optional := 0, 0, 0
	for node, i in f.nodes[:f.result.node_count] {
		if node.kind == .Label_Declaration {labels += 1}
		if node.kind == .Branch_Statement || node.kind == .Or_Branch_Expression {
			name, _ := syntax.first_child(f.tree, syntax.Node_ID(i + 1))
			for name != 0 {
				child, _ := syntax.node(f.tree, name)
				if child.kind == .Name {
					branches += 1
					token, _ := syntax.token(f.tree, child.tokens.start)
					testing.expect_value(t, token.span, child.span)
					testing.expect(t, expression_text(&f, name) == "outer" || expression_text(&f, name) == "inner")
				}
				name, _ = syntax.next_sibling(f.tree, name)
			}
		}
		if node.kind == .Or_Branch_Expression {optional += 1}
	}
	testing.expect_value(t, labels, 2)
	testing.expect_value(t, branches, 3)
	testing.expect_value(t, optional, 1)
}

@(test)
labels_attach_to_whole_conditional_and_keep_nested_exit_structure :: proc(t: ^testing.T) {
	for text in ([?]string{"{exit: if ready {break exit} else if other {break exit} else {fallback()}}", "{outer: for {inner: switch value {case: break outer}; continue outer}}", "{outer: {inner: {break outer}; break outer}}", "{if ready do exit: for do break exit}", "{defer exit: {break exit}}"}) {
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
label_separators_respect_colon_newlines_and_consumed_do_terminators :: proc(t: ^testing.T) {
	for text in ([?]string{"{exit:\nfor {break exit}}", "{exit: /* retain */\n{break exit}}", "{exit: {break exit}\neffect()}", "{exit: {break exit}; effect()}", "{exit: for do break exit; effect()}", "{exit: if ready do break exit; effect()}", "{exit: for do break exit;; effect()}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {testing.expect(t, !f.result.has_errors)}
		destroy_expression_fixture(&f)
	}
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{exit: {break exit} effect()}", &f, body_context = true) {return}
	testing.expect(t, f.result.has_errors)
	testing.expect_value(t, f.messages[0].code, "PAR048")
}

@(test)
label_recognition_keeps_declarations_headers_and_opaque_directives_distinct :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{value:int; constant::1; typed:int=2; callback:proc(); exit:{break exit}}", &f, body_context = true) {return}
	testing.expect(t, !f.result.has_errors)
	declarations, labels := 0, 0
	for node in f.nodes[:f.result.node_count] {
		if node.kind == .Local_Declaration {declarations += 1}
		if node.kind == .Label_Declaration {labels += 1}
	}
	testing.expect_value(t, declarations, 4)
	testing.expect_value(t, labels, 1)
	for text in ([?]string{"{if exit: for {} {}}", "{for exit: for {} {}}", "{exit: #reverse #opaque_operand for value in values {}}", "{exit: #partial #opaque_operand switch value {case:}}", "{exit:{#bounds_check #opaque_operand()}}"}) {
		f2: Expression_Fixture
		if make_expression(t, text, &f2, upstream_has_errors = true, body_context = true) {
			testing.expect(t, f2.result.has_errors)
			testing.expect_value(t, f2.result.expression, syntax.Node_ID(0))
			testing.expect_value(t, f2.result.region_count, 1)
			testing.expect_value(t, f2.result.diagnostic_count, 0)
		}
		destroy_expression_fixture(&f2)
	}
}

@(test)
label_recovery_preserves_invalid_names_prefixes_and_attachments :: proc(t: ^testing.T) {
	Example :: struct {text, code: string}
	for example in ([?]Example{
		{"{a,b: for {break}}", "PAR072"},
		{"{using exit: for {break}}", "PAR073"}, {"{exit: when ready {}}", "PAR073"},
		{"{exit: return}", "PAR073"}, {"{exit: do return}", "PAR073"},
		{"{exit: defer effect()}", "PAR073"}, {"{exit: break}", "PAR073"},
	}) {
		f: Expression_Fixture
		if make_expression(t, example.text, &f, body_context = true) {
			testing.expect(t, f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
			testing.expect(t, f.result.diagnostic_count > 0)
			testing.expect_value(t, f.messages[0].code, example.code)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
label_names_preserve_single_expressions_for_semantic_validation :: proc(t: ^testing.T) {
	Example :: struct {text: string, kind: syntax.Kind}
	for example in ([?]Example{
		{"{(exit): for {break}}", .Parenthesized_Expression},
		{"{1: for {break}}", .Literal_Expression},
		{"{thing.exit: for {break}}", .Selector_Expression},
	}) {
		f: Expression_Fixture
		if make_expression(t, example.text, &f, body_context = true) {
			testing.expect(t, !f.result.has_errors)
			statement, _ := syntax.first_child(f.tree, f.result.expression)
			declaration, _ := syntax.first_child(f.tree, statement)
			name, _ := syntax.first_child(f.tree, declaration)
			node, _ := syntax.node(f.tree, name)
			testing.expect_value(t, node.kind, example.kind)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
labels_preserve_semantic_name_scope_and_target_obligations :: proc(t: ^testing.T) {
	for text in ([?]string{"{_: for {break}}", "{exit: {}; exit: {}}", "{exit: {exit: {break exit}; break exit}}", "{exit: {continue exit}}", "{exit: if false {missing(); break exit}}", "{exit: switch value {case: continue exit}}", "{break missing; exit: {}}", "{exit: {_=exit; break exit}}", "{exit: for {break exit}; break exit}"}) {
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
labeled_constructs_keep_nested_body_regions_and_prior_errors :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{exit: if ready {first::proc(){}} else {second::proc(){}; break exit}}", &f, upstream_has_errors = true, body_context = true) {return}
	testing.expect(t, f.result.has_errors)
	testing.expect_value(t, f.result.diagnostic_count, 0)
	testing.expect_value(t, f.result.region_count, 2)
	testing.expect(t, f.result.expression != 0)
}

@(test)
label_publication_is_atomic_and_survives_workspace_reuse :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{a,b: for {break}}", &f, body_context = true) {return}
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
deep_labels_and_invalid_label_chains_use_only_explicit_scratch :: proc(t: ^testing.T) {
	bytes := make([]u8, 70000)
	defer delete(bytes)
	for form in 0..<3 {
		length := copy(bytes, "{")
		for _ in 0..<2000 {length += copy(bytes[length:], "exit:{" if form == 0 else "exit:for do " if form == 1 else "(exit):for do ")}
		length += copy(bytes[length:], "break exit")
		if form == 0 {for _ in 0..<2000 {length += copy(bytes[length:], "};")}}
		bytes[length] = '}'; length += 1
		f: Expression_Fixture
		if make_expression(t, string(bytes[:length]), &f, body_context = true) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
mixed_label_tokens_have_bounded_repeatable_recovery :: proc(t: ^testing.T) {
	words := [?]string{"exit", "outer", "using", "for", "if", "when", "switch", "case", "do", "return", "defer", "break", "continue", "true", "x", "0", "!", "{", "}", "(", ")", "[", "]", "=", ":", ",", ";", "or_break", "\n", "+=", "proc", "struct", "union"}
	seed: u32 = 0x7915c8af
	for _ in 0..<2048 {
		bytes: [1024]u8
		length := copy(bytes[:], "{exit: ")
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
