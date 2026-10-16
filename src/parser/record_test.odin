package parser

import "../syntax"
import "../diagnostic"
import "core:testing"

@(test)
record_headers_retain_parameter_defaults_constraints_and_fields_in_source_order :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "struct(T:typeid/int, N:int=0x10) where N>0, N<0x20 {items:[N]T}", &f, type_context = true) {return}
	testing.expect(t, !f.result.has_errors)
	testing.expect_value(t, f.result.region_count, 0)
	child, _ := syntax.first_child(f.tree, f.result.expression)
	kinds := [?]syntax.Kind{.Operator, .Parameter_List, .Where_Clause, .Field_List}
	texts := [?]string{"struct", "(T:typeid/int, N:int=0x10)", "where N>0, N<0x20", "{items:[N]T}"}
	for i in 0..<len(kinds) {
		node, _ := syntax.node(f.tree, child)
		testing.expect_value(t, node.kind, kinds[i])
		testing.expect_value(t, expression_text(&f, child), texts[i])
		child, _ = syntax.next_sibling(f.tree, child)
	}
	testing.expect_value(t, child, syntax.Node_ID(0))
	counts: [3]int
	for node in f.nodes[:f.result.node_count] {
		if node.kind == .Parameter_Declaration {counts[0] += 1}
		if node.kind == .Typeid_Specialization {counts[1] += 1}
		if node.kind == .Field_Declaration {counts[2] += 1}
	}
	testing.expect_value(t, counts, [3]int{2, 1, 1})
}

@(test)
record_headers_share_lists_without_procedure_only_restrictions :: proc(t: ^testing.T) {
	for text in ([?]string{"struct(T:typeid){value:T}", "struct($T:typeid,$N:int=2){value:[N]T}", "union(T:typeid/int,N:=2) where N>0 {T,[N]T}", "struct(T,U:typeid){x:T,y:U}", "struct(N:=2){values:[N]int}", "struct where true {x:int}", "union where false {int,string}", "struct(T:typeid){x:T}{1}.x", "union(T:typeid){T,string}", "proc(value:struct(T:typeid){x:T})", "struct(N:int) where {} {x:int}", "proc($N:int) where {} {}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 1 if text == "proc($N:int) where {} {}" else 0)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
unnamed_structure_fields_have_types_without_fabricated_names_or_colons :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "struct {int, []string, ^pkg.Point, struct {x:int}, proc(int)->int}", &f, type_context = true) {return}
	testing.expect(t, !f.result.has_errors)
	testing.expect_value(t, f.result.region_count, 0)
	op, _ := syntax.first_child(f.tree, f.result.expression)
	list, _ := syntax.next_sibling(f.tree, op)
	field, _ := syntax.first_child(f.tree, list)
	for expected in ([?]string{"int", "[]string", "^pkg.Point", "struct {x:int}", "proc(int)->int"}) {
		node, _ := syntax.node(f.tree, field)
		testing.expect_value(t, node.kind, syntax.Kind.Field_Declaration)
		testing.expect_value(t, expression_text(&f, field), expected)
		type_node, _ := syntax.first_child(f.tree, field)
		testing.expect_value(t, expression_text(&f, type_node), expected)
		last, _ := syntax.next_sibling(f.tree, type_node)
		testing.expect_value(t, last, syntax.Node_ID(0))
		field, _ = syntax.next_sibling(f.tree, field)
	}
	testing.expect_value(t, field, syntax.Node_ID(0))
}

@(test)
record_and_field_lists_keep_local_newline_and_header_context :: proc(t: ^testing.T) {
	for text in ([?]string{"(struct(T:typeid,\nN:int=2)\nwhere N>0\n{x:[N]T})", "union(T:typeid) where check((1\n), T), true\n{T,string}", "struct{int,\n[]string\n}", "struct{using Point}", "struct{int,x:int}", "struct(N:int) where test(T{1}), N>0 {values:[N]int}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
		}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{"(struct(T:typeid\nN:int){x:T})", "(struct{int\nstring})", "struct(N:int) where test(1\n2) {}", "(struct{int;})"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {testing.expect(t, f.result.has_errors)}
		destroy_expression_fixture(&f)
	}
}

@(test)
record_recovery_reports_parameter_and_field_errors_with_valid_storage :: proc(t: ^testing.T) {
	Example :: struct {text, code: string}
	for example in ([?]Example{
		{"struct(){}", "PAR078"}, {"union(typeid){int}", "PAR078"},
		{"struct(T:typeid,$N:int){}", "PAR079"}, {"union($T:typeid,N:int){}", "PAR079"},
		{"struct(T,$U,$V:typeid){}", "PAR079"}, {"union($T,U,V:typeid){}", "PAR079"},
		{"struct(using T:typeid){}", "PAR079"}, {"struct(T:..typeid){}", "PAR079"},
		{"struct(T:typeid `tag`){}", "PAR041"}, {"struct(T:typeid {}", "PAR037"},
		{"struct(T:typeid)", "PAR032"}, {"union(T:typeid) where ; {}", "PAR076"},
		{"struct{int `tag`}", "PAR081"}, {"struct{x:int,string}", "PAR080"},
		{"struct{int = 1}", "PAR034"}, {"struct(T:typeid) where true, ; {}", "PAR076"},
		{"struct{+}", "PAR025"}, {"struct{.Name}", "PAR025"},
		{"struct{using Point,int}", "PAR035"},
	}) {
		f: Expression_Fixture
		if make_expression(t, example.text, &f, type_context = true) {
			testing.expect(t, f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
			testing.expect_value(t, f.messages[0].code, example.code)
			if example.text == "struct(T,$U,$V:typeid){}" || example.text == "union($T,U,V:typeid){}" {
				testing.expect_value(t, f.result.diagnostic_count, 2)
				testing.expect_value(t, f.messages[1].code, "PAR079")
			}
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
record_syntax_keeps_semantic_checks_and_nested_body_obligations_separate :: proc(t: ^testing.T) {
	for text in ([?]string{"struct(T:typeid,N:int=missing()) where false {x:Unknown}", "struct(N:int,N:int){x:[-1]Missing}", "struct where false {x:int}", "union(T:typeid/int) {T,T}", "struct{int,int}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, type_context = true) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
		}
		destroy_expression_fixture(&f)
	}
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "struct(F:=proc(){}, N:=2) where test(proc(){}) {callback:proc()}", &f, upstream_has_errors = true) {return}
	testing.expect(t, f.result.has_errors)
	testing.expect_value(t, f.result.diagnostic_count, 0)
	testing.expect_value(t, f.result.region_count, 2)
}

@(test)
record_handoffs_discard_provisional_findings_but_preserve_prior_errors :: proc(t: ^testing.T) {
	for text in ([?]string{"struct(T:typeid,$N:int) #packed {x:#soa #opaque_operand []T}", "union(T:typeid) #no_nil {#simd #opaque_operand [4]T,string}", "struct(T:typeid) where #opaque_operand(T) {x:T}", "struct{[]int,x:int}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, upstream_has_errors = true) {
			testing.expect(t, f.result.has_errors)
			testing.expect_value(t, f.result.diagnostic_count, 0)
			testing.expect_value(t, f.result.region_count, 1)
			testing.expect_value(t, f.result.expression, syntax.Node_ID(0))
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
record_output_capacity_and_workspace_reuse_preserve_owned_tree :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "struct(T:typeid,$N:int) where N>0 {x:[N]T}", &f, type_context = true) {return}
	nodes := make([]syntax.Node, f.result.node_count)
	defer delete(nodes)
	nodes[0].kind = .Invalid
	messages: [1]diagnostic.Message
	messages[0].code = "sentinel"
	result, error := parse_type(f.snapshot, f.tokens, f.range, f.workspace, false, nodes, messages[:0])
	testing.expect_value(t, error, Expression_Error.Insufficient_Buffers)
	testing.expect_value(t, result.diagnostic_count, 1)
	testing.expect_value(t, nodes[0].kind, syntax.Kind.Invalid)
	testing.expect_value(t, messages[0].code, "sentinel")
	_, short := parse_type(f.snapshot, f.tokens, f.range, f.workspace, false, nodes[:len(nodes)-1], messages[:])
	testing.expect_value(t, short, Expression_Error.Insufficient_Buffers)
	_, reuse := measure_type(f.snapshot, f.tokens, {1,2}, f.workspace, false)
	testing.expect_value(t, reuse, Expression_Error.None)
	destroy_expression_workspace(&f.workspace)
	node, _ := syntax.node(f.tree, f.result.expression)
	testing.expect_value(t, node.kind, syntax.Kind.Struct_Type)
}

@(test)
deep_record_headers_unnamed_fields_and_constraints_use_explicit_scratch :: proc(t: ^testing.T) {
	bytes := make([]u8, 80000)
	defer delete(bytes)
	for form in 0..<4 {
		length := copy(bytes, "" if form == 0 else "struct(" if form == 1 else "struct{" if form == 2 else "struct(N:int) where ")
		for _ in 0..<2000 {length += copy(bytes[length:], "struct(T:typeid){" if form == 0 else "N:int," if form == 1 else "int," if form == 2 else "ready,")}
		length += copy(bytes[length:], "int" if form == 0 else "){}" if form == 1 else "}" if form == 2 else "ready {}")
		if form == 0 {for _ in 0..<2000 {length += copy(bytes[length:], "}")}}
		f: Expression_Fixture
		if make_expression(t, string(bytes[:length]), &f, type_context = true) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
mixed_record_tokens_have_bounded_repeatable_recovery :: proc(t: ^testing.T) {
	words := [?]string{"struct", "union", "enum", "$", "T", "N", "typeid", "where", "/", "proc", "using", "int", "x", "0", "..", "->", "{", "}", "(", ")", "[", "]", "=", ":", ",", ";", "+", "\n", "`tag`", "case"}
	seed: u32 = 0x81eb23c7
	for _ in 0..<2048 {
		bytes: [1024]u8
		length := copy(bytes[:], "struct(")
		for _ in 0..<64 {
			seed = seed ~ (seed << 13)
			seed = seed ~ (seed >> 17)
			seed = seed ~ (seed << 5)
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
