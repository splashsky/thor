package parser

import "../syntax"
import "../diagnostic"
import "core:testing"

@(test)
parameter_prefixes_keep_order_hashes_names_and_declaration_roles :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "proc(#no_alias #by_ptr p:^int, #const n:int=0x10) #bounds_check {}", &f) {return}
	testing.expect(t, !f.result.has_errors)
	testing.expect_value(t, f.result.region_count, 1)
	signature, _ := syntax.first_child(f.tree, f.result.expression)
	keyword, _ := syntax.first_child(f.tree, signature)
	parameters, _ := syntax.next_sibling(f.tree, keyword)
	parameter, _ := syntax.first_child(f.tree, parameters)
	child, _ := syntax.first_child(f.tree, parameter)
	kinds := [?]syntax.Kind{.Parameter_Prefix_List, .Name_List, .Operator, .Pointer_Type}
	texts := [?]string{"#no_alias #by_ptr", "p", ":", "^int"}
	for i in 0..<len(kinds) {
		node, _ := syntax.node(f.tree, child)
		testing.expect_value(t, node.kind, kinds[i])
		testing.expect_value(t, expression_text(&f, child), texts[i])
		if i == 0 {
			prefix, _ := syntax.first_child(f.tree, child)
			for name in ([?]string{"no_alias", "by_ptr"}) {
				entry, _ := syntax.node(f.tree, prefix)
				testing.expect_value(t, entry.kind, syntax.Kind.Parameter_Prefix)
				hash, _ := syntax.first_child(f.tree, prefix)
				identifier, _ := syntax.next_sibling(f.tree, hash)
				end, _ := syntax.next_sibling(f.tree, identifier)
				testing.expect_value(t, expression_text(&f, hash), "#")
				testing.expect_value(t, expression_text(&f, identifier), name)
				testing.expect_value(t, end, syntax.Node_ID(0))
				prefix, _ = syntax.next_sibling(f.tree, prefix)
			}
			testing.expect_value(t, prefix, syntax.Node_ID(0))
		}
		child, _ = syntax.next_sibling(f.tree, child)
	}
	testing.expect_value(t, child, syntax.Node_ID(0))
	parameter, _ = syntax.next_sibling(f.tree, parameter)
	testing.expect_value(t, expression_text(&f, parameter), "#const n:int=0x10")
}

@(test)
parameter_prefix_families_do_not_resolve_types_aliases_or_calling_conventions :: proc(t: ^testing.T) {
	for text in ([?]string{
		"proc(#no_alias p:^int)", "proc(#no_alias p:int)", "proc(#no_capture p:^int)",
		"proc(#c_vararg args:..any)", "proc(#const n:=2)", "proc(#any_int n:i32)",
		"proc(#by_ptr n:[4]int)", "proc(#no_broadcast n:[4]int)",
		"proc(#no_alias a,b:^int)", "proc(#no_alias ^int, #const int)",
		"proc(x:int, #no_alias p:^int)", "proc(#no_alias p:^$T)->$T",
		"proc(using #by_ptr value:Record)", "proc(#by_ptr using value:Record)",
		"struct{callback:proc(#no_alias p:^int)}", "[]proc(#any_int n:i32)",
	}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, type_context = true) {
			testing.expect(t, !f.result.has_errors, text)
			testing.expect_value(t, f.result.region_count, 0)
			testing.expect(t, f.result.expression != 0)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
using_prefix_entries_and_unnamed_parameters_have_no_invented_names :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "proc(using #by_ptr Record)", &f, type_context = true) {return}
	testing.expect(t, !f.result.has_errors)
	names, entries := 0, 0
	for i in 0..<f.result.node_count {
		node := f.nodes[i]
		if node.kind == .Name_List {names += 1}
		if node.kind != .Parameter_Prefix {continue}
		operator, _ := syntax.first_child(f.tree, syntax.Node_ID(i + 1))
		if entries == 0 {
			testing.expect_value(t, expression_text(&f, operator), "using")
			end, _ := syntax.next_sibling(f.tree, operator)
			testing.expect_value(t, end, syntax.Node_ID(0))
		}
		entries += 1
	}
	testing.expect_value(t, names, 0)
	testing.expect_value(t, entries, 2)
}

@(test)
parameter_prefix_findings_distinguish_names_repetitions_and_list_permissions :: proc(t: ^testing.T) {
	Example :: struct {text, code: string}
	for example in ([?]Example{
		{"proc(#)", "PAR099"}, {"proc(#unknown p:int)", "PAR100"},
		{"proc(#no_alias #no_alias p:^int)", "PAR102"}, {"proc(using using p:Record)", "PAR102"},
		{"proc(#subtype p:int)", "PAR101"}, {"proc()->(#no_alias p:int)", "PAR101"},
		{"proc()->(#const int)", "PAR101"}, {"struct(#any_int N:int){}", "PAR101"},
		{"proc(using a,b:Record)", "PAR035"}, {"proc()->(using p:Record)", "PAR044"},
		{"struct(using T:typeid){}", "PAR079"}, {"proc(#const)", "PAR025"},
	}) {
		f: Expression_Fixture
		if make_expression(t, example.text, &f, type_context = true) {
			testing.expect(t, f.result.has_errors, example.text)
			testing.expect_value(t, f.messages[0].code, example.code)
			testing.expect_value(t, f.messages[0].severity, diagnostic.Severity.Error)
			testing.expect_value(t, f.result.region_count, 0)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
prefix_newlines_remain_local_to_signature_entries :: proc(t: ^testing.T) {
	for text in ([?]string{
		"proc(#no_alias\np:^int)", "proc(#no_alias\n#by_ptr p:^int)",
		"proc(#by_ptr using\np:Record)", "proc(#no_alias\n^int)",
		"(proc(#const\nn:int=2,\n#any_int x:i32))",
	}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, type_context = true) {testing.expect(t, !f.result.has_errors, text)}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{"proc(#no_alias p:^int\n#const n:int)", "proc(#const;n:int)", "proc(#const n:int=1\n2)"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, type_context = true) {testing.expect(t, f.result.has_errors || f.result.expression == 0, text)}
		destroy_expression_fixture(&f)
	}
}

@(test)
prefix_type_directives_and_defaults_remain_explicit_obligations :: proc(t: ^testing.T) {
	for text in ([?]string{
		"proc(#soa #opaque_operand []T)", "proc(#type #opaque_operand int)", "proc(#row_major #opaque_operand matrix[2,3]f32)",
		"proc(#no_alias p:#soa #opaque_operand []T)", "proc(#const n:int=#opaque_operand)",
		"proc(#no_alias #no_alias p:#simd #opaque_operand [4]f32)",
		"proc(a,#no_alias b:^int,x:int=#opaque_operand)", "proc() #bounds_check {} + #opaque_operand",
	}) {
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
prefix_publication_preserves_prior_errors_and_is_atomic_across_reuse :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "proc(#const #const n:int=2){}", &f, upstream_has_errors = true) {return}
	testing.expect(t, f.result.has_errors)
	testing.expect_value(t, f.result.region_count, 1)
	testing.expect_value(t, f.result.diagnostic_count, 1)
	nodes := make([]syntax.Node, f.result.node_count)
	defer delete(nodes)
	nodes[0].kind = .Invalid
	messages: [1]diagnostic.Message
	messages[0].code = "sentinel"
	for short_nodes in ([?]bool{true,false}) {
		result, error := parse_expression(f.snapshot, f.tokens, f.range, f.workspace, true, false, nodes[:len(nodes)-1] if short_nodes else nodes, messages[:] if short_nodes else messages[:0])
		testing.expect_value(t, error, Expression_Error.Insufficient_Buffers)
		testing.expect_value(t, result, f.result)
		testing.expect_value(t, nodes[0].kind, syntax.Kind.Invalid)
		testing.expect_value(t, messages[0].code, "sentinel")
	}
	_, reuse := measure_type(f.snapshot, f.tokens, {1,2}, f.workspace, false)
	testing.expect_value(t, reuse, Expression_Error.None)
	destroy_expression_workspace(&f.workspace)
	root, _ := syntax.node(f.tree, f.result.expression)
	testing.expect_value(t, root.kind, syntax.Kind.Procedure_Expression)
	testing.expect_value(t, f.messages[0].code, "PAR102")
}

@(test)
deep_prefixed_procedure_types_and_repeated_prefixes_use_bounded_scratch :: proc(t: ^testing.T) {
	bytes := make([]u8, 100000)
	defer delete(bytes)
	for form in 0..<3 {
		length := copy(bytes, "" if form == 1 else "proc(")
		for _ in 0..<2000 {length += copy(bytes[length:], "#by_ptr " if form == 0 else "proc(#by_ptr p:" if form == 1 else "#subtype ")}
		length += copy(bytes[length:], "int" if form == 1 else "int)")
		if form == 1 {for _ in 0..<2000 {length += copy(bytes[length:], ")")}}
		f: Expression_Fixture
		if make_expression(t, string(bytes[:length]), &f, type_context = true) {
			testing.expect_value(t, f.result.has_errors, form != 1)
			testing.expect_value(t, f.result.diagnostic_count, 1 if form == 0 else 0 if form == 1 else 2)
			testing.expect_value(t, f.result.region_count, 0)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
mixed_parameter_prefix_tokens_have_repeatable_bounded_recovery :: proc(t: ^testing.T) {
	words := [?]string{"#", "no_alias", "no_capture", "c_vararg", "const", "any_int", "subtype", "by_ptr", "no_broadcast", "unknown", "soa", "using", "proc", "struct", "where", "$", "T", "x", "int", "2", "(", ")", "{", "}", "[", "]", ":", ",", ";", "->", "---", "..", "+", "\n", "case"}
	seed: u32 = 0x61c27ea1
	for _ in 0..<2048 {
		bytes: [2048]u8
		length := copy(bytes[:], "proc(#")
		for _ in 0..<64 {
			seed = seed ~ (seed << 13); seed = seed ~ (seed >> 17); seed = seed ~ (seed << 5)
			length += copy(bytes[length:], words[int(seed % u32(len(words)))])
			bytes[length] = ' '; length += 1
		}
		for mode in ([?]bool{false,true}) {
			f: Expression_Fixture
			_ = make_expression(t, string(bytes[:length]), &f, type_context = mode)
			destroy_expression_fixture(&f)
		}
	}
}
