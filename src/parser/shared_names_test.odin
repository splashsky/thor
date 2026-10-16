package parser

import "../syntax"
import "../diagnostic"
import "core:testing"

@(test)
shared_name_prefixes_retain_binding_and_metadata_roles_without_flattening :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "proc(#by_ptr a,#no_alias #const b,int_name:int) #bounds_check {}", &f) {return}
	testing.expect(t, !f.result.has_errors)
	testing.expect_value(t, f.result.region_count, 1)
	signature, _ := syntax.first_child(f.tree, f.result.expression)
	keyword, _ := syntax.first_child(f.tree, signature)
	parameters, _ := syntax.next_sibling(f.tree, keyword)
	parameter, _ := syntax.first_child(f.tree, parameters)
	leading, _ := syntax.first_child(f.tree, parameter)
	names, _ := syntax.next_sibling(f.tree, leading)
	testing.expect_value(t, expression_text(&f, leading), "#by_ptr")
	testing.expect_value(t, expression_text(&f, names), "a,#no_alias #const b,int_name")
	name, _ := syntax.first_child(f.tree, names)
	testing.expect_value(t, expression_text(&f, name), "a")
	name, _ = syntax.next_sibling(f.tree, name)
	wrapper, _ := syntax.node(f.tree, name)
	testing.expect_value(t, wrapper.kind, syntax.Kind.Prefixed_Name)
	prefixes, _ := syntax.first_child(f.tree, name)
	binding, _ := syntax.next_sibling(f.tree, prefixes)
	testing.expect_value(t, expression_text(&f, prefixes), "#no_alias #const")
	testing.expect_value(t, expression_text(&f, binding), "b")
	name, _ = syntax.next_sibling(f.tree, name)
	testing.expect_value(t, expression_text(&f, name), "int_name")
	end, _ := syntax.next_sibling(f.tree, name)
	testing.expect_value(t, end, syntax.Node_ID(0))
}

@(test)
initial_shared_name_prefixes_do_not_become_declaration_permissions :: proc(t: ^testing.T) {
	for text in ([?]string{
		"proc(a,#no_capture b:int)", "proc(a,#no_alias b:int)", "proc(a,#subtype b:int)",
		"proc(a,using b:Record)", "proc(#by_ptr a,#by_ptr b:int)",
		"proc()->(a,#const b:int)", "struct(A,#const B:int){x:[A]u8,y:[B]u8}",
		"union(A,using B:typeid){A,B}", "proc($A,#const $B:int)",
		"proc(a,#no_alias\n#const b:int)", "proc(a,#no_alias b:int,callback:proc(c,#const d:int))",
		"proc(x:int,#const a,b:int)",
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
shared_prefix_name_findings_preserve_recovered_source_roles :: proc(t: ^testing.T) {
	Example :: struct {text, code: string}
	for example in ([?]Example{
		{"proc(a,#unknown b:int)", "PAR100"}, {"proc(a,#by_ptr #by_ptr b:int)", "PAR102"},
		{"proc(a,#by_ptr :int)", "PAR103"}, {"proc(x:int,a,#const b:int)", "PAR104"},
		{"proc(A,#const $B:int)", "PAR075"}, {"proc(a,#by_ptr b,:int)", "PAR033"},
		{"proc(int,using Record)", "PAR035"}, {"proc(using Record,int)", "PAR035"},
		{"proc()->(int,using Record)", "PAR044"},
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
shared_name_prefix_blocks_do_not_merge_duplicate_sets_or_prior_error_state :: proc(t: ^testing.T) {
	for prior in ([?]bool{false,true}) {
		f: Expression_Fixture
		if make_expression(t, "proc(#by_ptr a,#by_ptr b,#by_ptr c:int){}", &f, upstream_has_errors = prior) {
			testing.expect_value(t, f.result.has_errors, prior)
			testing.expect_value(t, f.result.diagnostic_count, 0)
			testing.expect_value(t, f.result.region_count, 1)
			wrappers := 0
			for node in f.nodes[:f.result.node_count] {if node.kind == .Prefixed_Name {wrappers += 1}}
			testing.expect_value(t, wrappers, 2)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
shared_name_opaque_types_and_defaults_preserve_whole_selection_obligations :: proc(t: ^testing.T) {
	for text in ([?]string{
		"proc(a,#no_alias b:#soa #opaque_operand []T)", "proc(a,#no_alias #no_alias b:int,x:int=#opaque_operand)",
		"proc(a,#soa #opaque_operand b:int)", "proc(a,#no_alias b:int) #bounds_check {} + #opaque_operand",
		"proc([]int,a:int)", "struct{[]int,x:int}",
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
shared_name_publication_is_atomic_and_survives_workspace_reuse :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "proc(a,#const #const b:int)", &f, type_context = true) {return}
	nodes := make([]syntax.Node, f.result.node_count)
	defer delete(nodes)
	nodes[0].kind = .Invalid
	messages: [1]diagnostic.Message
	messages[0].code = "sentinel"
	for short_nodes in ([?]bool{true,false}) {
		result, error := parse_type(f.snapshot, f.tokens, f.range, f.workspace, false, nodes[:len(nodes)-1] if short_nodes else nodes, messages[:] if short_nodes else messages[:0])
		testing.expect_value(t, error, Expression_Error.Insufficient_Buffers)
		testing.expect_value(t, result.node_count, f.result.node_count)
		testing.expect_value(t, result.diagnostic_count, 1)
		testing.expect(t, result.has_errors)
		testing.expect_value(t, nodes[0].kind, syntax.Kind.Invalid)
		testing.expect_value(t, messages[0].code, "sentinel")
	}
	_, reuse := measure_expression(f.snapshot, f.tokens, {1,2}, f.workspace, false, false)
	testing.expect_value(t, reuse, Expression_Error.None)
	destroy_expression_workspace(&f.workspace)
	root, _ := syntax.node(f.tree, f.result.expression)
	testing.expect_value(t, root.kind, syntax.Kind.Procedure_Type)
	testing.expect_value(t, f.messages[0].code, "PAR102")
}

@(test)
long_shared_prefix_lists_and_nested_signatures_use_bounded_iterative_scratch :: proc(t: ^testing.T) {
	bytes := make([]u8, 100000)
	defer delete(bytes)
	for form in 0..<2 {
		length := copy(bytes, "proc(a" if form == 0 else "")
		for _ in 0..<2000 {length += copy(bytes[length:], ",#by_ptr b" if form == 0 else "proc(a,#by_ptr b:")}
		length += copy(bytes[length:], ":int)" if form == 0 else "int")
		if form == 1 {for _ in 0..<2000 {length += copy(bytes[length:], ")")}}
		f: Expression_Fixture
		if make_expression(t, string(bytes[:length]), &f, type_context = true) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
			wrappers := 0
			for node in f.nodes[:f.result.node_count] {if node.kind == .Prefixed_Name {wrappers += 1}}
			testing.expect_value(t, wrappers, 2000)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
mixed_shared_name_tokens_recover_with_owned_repeatable_outputs :: proc(t: ^testing.T) {
	words := [?]string{"#", "no_alias", "const", "by_ptr", "using", "unknown", "soa", "proc", "struct", "$", "T", "a", "b", "int", "2", "(", ")", "{", "}", "[", "]", ":", ",", ";", "->", "---", "..", "+", "\n", "case"}
	seed: u32 = 0x13acb721
	for _ in 0..<2048 {
		bytes: [2048]u8
		length := copy(bytes[:], "proc(a,#by_ptr ")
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
