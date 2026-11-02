package parser

import "../source"
import "../syntax"
import "../diagnostic"
import "core:testing"

@(test)
procedure_list_separators_report_reference_positions :: proc(t: ^testing.T) {
	Example :: struct {text, message: string, offset: u64}
	for example in ([?]Example{
		{"proc(a: int\nb: int) {}", "Syntax Error: Expected a comma, got a newline", 11},
		{"proc(a: int;b: int) {}", "Syntax Error: Expected a comma, got a ;", 11},
		{"proc() -> (a: int\nb: int) {}", "Syntax Error: Expected a comma, got a newline", 17},
	}) {
		f: Expression_Fixture
		if make_expression(t, example.text, &f) {
			testing.expect_value(t, f.result.diagnostic_count, 1)
			testing.expect_value(t, f.messages[0].code, "PAR038")
			testing.expect_value(t, f.messages[0].message, example.message)
			testing.expect_value(t, f.messages[0].primary.start, example.offset)
			testing.expect_value(t, f.messages[0].primary.end, example.offset)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
procedure_types_preserve_signature_forms_without_resolving_types_or_abi :: proc(t: ^testing.T) {
	for text in ([?]string{
		"proc()", "proc(int, string) -> (int, bool)",
		"proc(x, y: int, text: string) -> (value: int, ok: bool)",
		"proc(x := 4, y: int = 3) -> (value: int = 1)",
		"proc(rest: ..int, scale: int = 1) -> int",
		"proc(..int)", "proc \"c\" (int) -> int", "proc `contextless` ()",
		"proc() -> ()", "proc() -> !", "proc() -> proc(int) -> int",
		"^proc(callback: proc(int) -> int) -> []int",
		"struct {callback: proc(x: int) -> int}",
		"proc(Unknown, Unknown) -> Missing", "proc \"unknown\" ()",
	}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, type_context = true) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
			testing.expect(t, f.result.expression != 0)
			testing.expect_value(t, expression_text(&f, f.result.expression), text)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
procedure_signature_children_distinguish_convention_parameters_arrow_and_results :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "proc \"c\" (x, y: int, text := \"hi\") -> (value: int, ok: bool)", &f) {return}
	testing.expect(t, !f.result.has_errors)
	child, _ := syntax.first_child(f.tree, f.result.expression)
	kinds := [?]syntax.Kind{.Operator, .Calling_Convention, .Parameter_List, .Operator, .Result_List}
	texts := [?]string{"proc", "\"c\"", "(x, y: int, text := \"hi\")", "->", "(value: int, ok: bool)"}
	for i in 0..<len(kinds) {
		node, _ := syntax.node(f.tree, child)
		testing.expect_value(t, node.kind, kinds[i])
		testing.expect_value(t, expression_text(&f, child), texts[i])
		if node.kind == .Parameter_List {
			parameter, _ := syntax.first_child(f.tree, child)
			name_list, _ := syntax.first_child(f.tree, parameter)
			name, _ := syntax.first_child(f.tree, name_list)
			testing.expect_value(t, expression_text(&f, name), "x")
			name, _ = syntax.next_sibling(f.tree, name)
			testing.expect_value(t, expression_text(&f, name), "y")
			parameter, _ = syntax.next_sibling(f.tree, parameter)
			testing.expect_value(t, expression_text(&f, parameter), "text := \"hi\"")
		}
		child, _ = syntax.next_sibling(f.tree, child)
	}
	testing.expect_value(t, child, syntax.Node_ID(0))
}

@(test)
unnamed_parameters_keep_types_without_invented_name_nodes :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "proc(int, ^Record) -> bool", &f) {return}
	testing.expect(t, !f.result.has_errors)
	op, _ := syntax.first_child(f.tree, f.result.expression)
	parameters, _ := syntax.next_sibling(f.tree, op)
	parameter, _ := syntax.first_child(f.tree, parameters)
	for text in ([?]string{"int", "^Record"}) {
		type_node, _ := syntax.first_child(f.tree, parameter)
		testing.expect_value(t, expression_text(&f, type_node), text)
		end, _ := syntax.next_sibling(f.tree, type_node)
		testing.expect_value(t, end, syntax.Node_ID(0))
		parameter, _ = syntax.next_sibling(f.tree, parameter)
	}
	for node in f.nodes[:f.result.node_count] {testing.expect(t, node.kind != .Name_List && node.kind != .Name)}
}

@(test)
variadic_parameters_keep_markers_and_following_defaults_in_written_order :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "proc(using point: Point, rest: ..int, scale := 2)", &f) {return}
	testing.expect(t, !f.result.has_errors)
	seen_using, seen_variadic, seen_default := false, false, false
	for node, i in f.nodes[:f.result.node_count] {
		if node.kind == .Variadic_Type {
			testing.expect_value(t, expression_text(&f, syntax.Node_ID(i + 1)), "..int")
			marker, _ := syntax.first_child(f.tree, syntax.Node_ID(i + 1))
			testing.expect_value(t, expression_text(&f, marker), "..")
			seen_variadic = true
		}
		if node.kind == .Operator && expression_text(&f, syntax.Node_ID(i + 1)) == "using" {seen_using = true}
		if node.kind == .Literal_Expression && expression_text(&f, syntax.Node_ID(i + 1)) == "2" {seen_default = true}
	}
	testing.expect(t, seen_using && seen_variadic && seen_default)
}

@(test)
result_lists_distinguish_absent_empty_diverging_and_named_defaults :: proc(t: ^testing.T) {
	for text in ([?]string{"proc()", "proc() -> ()", "proc() -> !", "proc() -> (value := 3)"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {
			testing.expect(t, !f.result.has_errors)
			count := 0
			for node, i in f.nodes[:f.result.node_count] {
				if node.kind != .Result_List {continue}
				count += 1
				child, _ := syntax.first_child(f.tree, syntax.Node_ID(i + 1))
				if text == "proc() -> ()" {testing.expect_value(t, child, syntax.Node_ID(0))}
				if text == "proc() -> !" {testing.expect_value(t, expression_text(&f, child), "!")}
			}
			testing.expect_value(t, count, 0 if text == "proc()" else 1)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
signature_lists_and_defaults_own_their_newline_context :: proc(t: ^testing.T) {
	for text in ([?]string{"proc(x: int,\ny: int\n)", "proc(int\n)", "proc(x: int = (1\n), y := 2)", "proc() ->\nint", "proc() -> (x: int,\ny: bool\n)", "proc() -> int\n{return 3}", "(proc(x: (^\nint)))"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {testing.expect(t, !f.result.has_errors)}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{"(proc(x: int\ny: int))", "proc()\n-> int", "(proc(x: int = 1\ny: int = 2))", "proc(x: [2\n]int)", "proc() -> (int\nbool)", "proc(int;)"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {testing.expect(t, f.result.has_errors)}
		destroy_expression_fixture(&f)
	}
}

@(test)
signature_recovery_preserves_storage_and_reports_specific_constraints :: proc(t: ^testing.T) {
	Example :: struct {text, code: string}
	examples := [?]Example{
		{"proc", "PAR036"}, {"proc(int", "PAR037"},
		{"proc(x: int y: int)", "PAR038"}, {"proc(x: int, y)", "PAR038"},
		{"proc(x, y: int = 1)", "PAR039"}, {"proc(x, y: ..int)", "PAR040"},
		{"proc(x: ..int, y: int)", "PAR040"}, {"proc(..int, ..int)", "PAR040"},
		{"proc() -> (..int)", "PAR040"}, {"proc(x: int `tag`)", "PAR041"},
		{"proc(int = 1)", "PAR042"}, {"proc() {return 1", "PAR043"},
		{"proc() -> (using value: int)", "PAR044"},
		{"proc(x,: int)", "PAR033"}, {"proc(using x, y: Point)", "PAR035"},
		{"proc(!)", "PAR025"}, {"proc(x:)", "PAR025"},
		{"proc(x :=)", "PAR013"}, {"proc() ->", "PAR025"},
	}
	for example in examples {
		f: Expression_Fixture
		if make_expression(t, example.text, &f) {
			testing.expect(t, f.result.has_errors)
			testing.expect(t, f.result.diagnostic_count > 0)
			testing.expect_value(t, f.messages[0].code, example.code)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
invalid_signature_type_keeps_the_offending_token_span :: proc(t: ^testing.T) {
	for example in ([?]string{"proc(p: {", "proc(p: +) {}"}) {
		f: Expression_Fixture
		if make_expression(t, example, &f) {
			testing.expect(t, f.result.has_errors)
			if testing.expect(t, f.result.diagnostic_count > 0) {
				message := f.messages[0]
				testing.expect_value(t, message.code, "PAR025")
				testing.expect_value(t, message.message, "Syntax Error: Expected a type")
				testing.expect_value(t, message.primary.start, u64(8))
				testing.expect_value(t, message.primary.end, u64(9))
			}
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
procedure_bodies_are_counted_regions_with_separate_signature_structure :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "proc(x: int) -> int\n{ if x > 0 {return x}; return 0b2 + }", &f) {return}
	testing.expect(t, !f.result.has_errors)
	testing.expect_value(t, f.result.region_count, 1)
	root, _ := syntax.node(f.tree, f.result.expression)
	testing.expect_value(t, root.kind, syntax.Kind.Procedure_Expression)
	signature, _ := syntax.first_child(f.tree, f.result.expression)
	body, _ := syntax.next_sibling(f.tree, signature)
	testing.expect_value(t, expression_text(&f, signature), "proc(x: int) -> int")
	testing.expect_value(t, expression_text(&f, body), "{ if x > 0 {return x}; return 0b2 + }")
	node, _ := syntax.node(f.tree, body)
	testing.expect_value(t, node.kind, syntax.Kind.Region)
	child, _ := syntax.first_child(f.tree, body)
	testing.expect_value(t, child, syntax.Node_ID(0))
	f2: Expression_Fixture
	defer destroy_expression_fixture(&f2)
	if !make_expression(t, "[]proc(){proc(){}, proc(){}}", &f2) {return}
	testing.expect(t, !f2.result.has_errors)
	testing.expect_value(t, f2.result.region_count, 2)
	count := 0
	for published in f2.nodes[:f2.result.node_count] {if published.kind == .Region {count += 1}}
	testing.expect_value(t, count, f2.result.region_count)
}

@(test)
body_regions_do_not_hide_signature_errors_or_prior_findings :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "proc(x: int\ny: int) {}", &f) {return}
	testing.expect(t, f.result.has_errors)
	testing.expect_value(t, f.result.region_count, 1)
	testing.expect_value(t, f.messages[0].code, "PAR038")
	f2: Expression_Fixture
	defer destroy_expression_fixture(&f2)
	if !make_expression(t, "proc() {}", &f2, upstream_has_errors = true) {return}
	testing.expect(t, f2.result.has_errors)
	testing.expect_value(t, f2.result.diagnostic_count, 0)
	testing.expect_value(t, f2.result.region_count, 1)
}

@(test)
procedure_type_context_leaves_bodies_separate_and_bodyless_markers_explicit :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "proc() {}", &f, type_context = true) {return}
	testing.expect(t, f.result.has_errors)
	testing.expect_value(t, f.messages[0].code, "PAR026")
	testing.expect_value(t, f.result.region_count, 0)
	root, _ := syntax.node(f.tree, f.result.expression)
	testing.expect_value(t, root.kind, syntax.Kind.Procedure_Type)
	f2: Expression_Fixture
	defer destroy_expression_fixture(&f2)
	if !make_expression(t, "proc() ---", &f2) {return}
	testing.expect(t, !f2.result.has_errors)
	testing.expect_value(t, f2.result.region_count, 0)
	signature, _ := syntax.first_child(f2.tree, f2.result.expression)
	marker, _ := syntax.next_sibling(f2.tree, signature)
	testing.expect_value(t, expression_text(&f2, marker), "---")
}

@(test)
complex_signature_productions_retain_whole_selection_obligations :: proc(t: ^testing.T) {
	for text in ([?]string{"proc($T: typeid, #no_alias x: #soa #opaque_operand []T) -> T", "proc(x: $T = #opaque_operand) #bounds_check {}", "proc(#no_alias x: #soa #opaque_operand []T)", "proc(#no_alias p:#soa #opaque_operand []T) #bounds_check {}", "proc() where #opaque_operand(predicate) {}", "proc(x: int = #opaque_operand)", "proc() do return", "f(proc(){}, #opaque_operand)"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, upstream_has_errors = true) {
			testing.expect(t, f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 1)
			testing.expect_value(t, f.result.expression, syntax.Node_ID(0))
			testing.expect_value(t, f.result.diagnostic_count, 0)
			testing.expect_value(t, expression_text(&f, 3), text)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
signature_publication_is_atomic_and_survives_workspace_reuse :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "proc(x, y: int = 1) {}", &f) {return}
	nodes := make([]syntax.Node, f.result.node_count)
	defer delete(nodes)
	nodes[0].kind = .Invalid
	messages: [1]diagnostic.Message
	messages[0].code = "sentinel"
	required, short := parse_expression(f.snapshot, f.tokens, f.range, f.workspace, false, false, nodes, messages[:0])
	testing.expect_value(t, short, Expression_Error.Insufficient_Buffers)
	testing.expect_value(t, required.region_count, 1)
	testing.expect_value(t, nodes[0].kind, syntax.Kind.Invalid)
	testing.expect_value(t, messages[0].code, "sentinel")
	_, short_nodes := parse_expression(f.snapshot, f.tokens, f.range, f.workspace, false, false, nodes[:len(nodes)-1], messages[:])
	testing.expect_value(t, short_nodes, Expression_Error.Insufficient_Buffers)
	signature, _ := syntax.first_child(f.tree, f.result.expression)
	signature_node, _ := syntax.node(f.tree, signature)
	_, type_error := parse_type(f.snapshot, f.tokens, signature_node.tokens, f.workspace, false, nodes, messages[:])
	testing.expect_value(t, type_error, Expression_Error.None)
	destroy_expression_workspace(&f.workspace)
	root, _ := syntax.node(f.tree, f.result.expression)
	testing.expect_value(t, root.kind, syntax.Kind.Procedure_Expression)
	testing.expect_value(t, f.result.region_count, 1)
}

@(test)
deep_signatures_and_long_parameter_lists_use_explicit_scratch :: proc(t: ^testing.T) {
	bytes := make([]u8, 24000)
	defer delete(bytes)
	length := 0
	for _ in 0..<2000 {length += copy(bytes[length:], "proc() -> ")}
	length += copy(bytes[length:], "int")
	f: Expression_Fixture
	if make_expression(t, string(bytes[:length]), &f, type_context = true) {
		testing.expect(t, !f.result.has_errors)
		testing.expect_value(t, f.result.region_count, 0)
	}
	destroy_expression_fixture(&f)
	length = copy(bytes, "proc(")
	for _ in 0..<2000 {length += copy(bytes[length:], "int,")}
	bytes[length] = ')'; length += 1
	f2: Expression_Fixture
	if make_expression(t, string(bytes[:length]), &f2) {
		testing.expect(t, !f2.result.has_errors)
		testing.expect_value(t, f2.result.region_count, 0)
	}
	destroy_expression_fixture(&f2)
	length = copy(bytes, "proc(){")
	for _ in 0..<2000 {bytes[length] = '{'; length += 1}
	for _ in 0..<2001 {bytes[length] = '}'; length += 1}
	f3: Expression_Fixture
	if make_expression(t, string(bytes[:length]), &f3) {
		testing.expect(t, !f3.result.has_errors)
		testing.expect_value(t, f3.result.region_count, 1)
	}
	destroy_expression_fixture(&f3)
}

@(test)
mixed_signature_tokens_have_bounded_repeatable_recovery :: proc(t: ^testing.T) {
	words := [?]string{"proc", "using", "int", "x", "typeid", "0", "..", "->", "!", "{}", "{", "}", "(", ")", "[", "]", "=", ":", ",", ";", "+", "\n", "`tag`", "---"}
	seed: u32 = 0x581bd407
	for _ in 0..<1024 {
		bytes: [1024]u8
		length := copy(bytes[:], "proc(")
		for _ in 0..<64 {
			seed = seed ~ (seed << 13)
			seed = seed ~ (seed >> 17)
			seed = seed ~ (seed << 5)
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

@(test)
declaration_signature_and_body_ranges_preserve_full_stream_coordinates :: proc(t: ^testing.T) {
	f: Outline_Fixture
	defer source.destroy_snapshot(&f.snapshot)
	if !make_outline(t, "package main\napply :: proc(x: int = 1 /* keep */) -> int\n{return x}\nmain :: proc() {}", &f) {return}
	region: syntax.Token_Range
	for node in f.nodes[:f.result.node_count] {
		if node.kind == .Value_Region {region = node.tokens; break}
	}
	testing.expect(t, region.start > 0)
	workspace, creation_error := create_expression_workspace(int(region.end - region.start), context.allocator)
	if !testing.expect_value(t, creation_error, Expression_Error.None) {return}
	defer destroy_expression_workspace(&workspace)
	nodes: [64]syntax.Node
	messages: [8]diagnostic.Message
	result, error := parse_expression(f.snapshot, f.tokens[:f.input.token_count], region, workspace, f.result.has_errors, false, nodes[:], messages[:])
	if !testing.expect_value(t, error, Expression_Error.None) {return}
	testing.expect(t, !result.has_errors)
	testing.expect_value(t, result.region_count, 1)
	tree, tree_error := syntax.create_tree(f.snapshot, f.tokens[:f.input.token_count], nodes[:result.node_count], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	signature, _ := syntax.first_child(tree, result.expression)
	body, _ := syntax.next_sibling(tree, signature)
	for id in ([?]syntax.Node_ID{signature, body}) {
		node, _ := syntax.node(tree, id)
		token, _ := syntax.token(tree, node.tokens.start)
		testing.expect_value(t, token, f.tokens[int(node.tokens.start)])
		testing.expect(t, token.origin > 0)
	}
}
