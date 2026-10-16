package parser

import "../syntax"
import "../diagnostic"
import "core:mem"
import "core:testing"

@(test)
type_directives_retain_hash_name_and_constructor_roles_in_both_entries :: proc(t: ^testing.T) {
	Example :: struct {text, name: string, operand: syntax.Kind}
	examples := [?]Example{
		{"#type int", "type", .Identifier_Expression}, {"#simd [4]f32", "simd", .Array_Type},
		{"#soa []Record", "soa", .Slice_Type}, {"#soa ^Record", "soa", .Pointer_Type},
		{"#soa [dynamic]Record", "soa", .Dynamic_Array_Type},
		{"#soa [dynamic;4]Record", "soa", .Fixed_Dynamic_Array_Type},
		{"#row_major matrix[2,3]f32", "row_major", .Matrix_Type},
		{"#column_major matrix[2,3]f32", "column_major", .Matrix_Type},
		{"#sparse [Kind]int", "sparse", .Array_Type},
	}
	for type_context in ([?]bool{false, true}) {
		for example in examples {
			f: Expression_Fixture
			if make_expression(t, example.text, &f, type_context = type_context) {
				testing.expect(t, !f.result.has_errors)
				testing.expect_value(t, f.result.region_count, 0)
				root, _ := syntax.node(f.tree, f.result.expression)
				testing.expect_value(t, root.kind, syntax.Kind.Helper_Type if example.name == "type" else syntax.Kind.Type_Directive)
				hash, _ := syntax.first_child(f.tree, f.result.expression)
				name, _ := syntax.next_sibling(f.tree, hash)
				value, _ := syntax.next_sibling(f.tree, name)
				operand, _ := syntax.node(f.tree, value)
				testing.expect_value(t, expression_text(&f, hash), "#")
				testing.expect_value(t, expression_text(&f, name), example.name)
				testing.expect_value(t, operand.kind, example.operand)
			}
			destroy_expression_fixture(&f)
		}
	}
}

@(test)
type_directive_chains_keep_written_order_and_helper_type_boundaries :: proc(t: ^testing.T) {
	for text in ([?]string{"#soa #simd [4]Record", "#simd #soa [4]Record", "#simd #simd ([4]f32)", "#type #row_major #column_major matrix[2,3]f32"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, type_context = true) {
			testing.expect(t, !f.result.has_errors)
			last: syntax.Token_Index
			count := 0
			for node in f.nodes[:f.result.node_count] {
				if node.kind != .Type_Directive && node.kind != .Helper_Type {continue}
				testing.expect(t, node.tokens.start >= last)
				last = node.tokens.start
				count += 1
			}
			testing.expect_value(t, count, 3 if text[1] == 't' else 2)
		}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{"#simd int", "#simd [dynamic]f32", "#soa [^]Record", "#row_major [4]f32", "#column_major Matrix", "#sparse Array", "#simd #type [4]f32", "#row_major (#type matrix[2,3]f32)"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, type_context = true) {
			testing.expect(t, f.result.has_errors)
			testing.expect_value(t, f.messages[0].code, "PAR120")
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
type_directive_newline_and_literal_contexts_remain_local :: proc(t: ^testing.T) {
	for text in ([?]string{"(#simd\n[4]f32)", "#simd ([4]\nf32)", "#simd [4]f32{1,2,3,4}", "#soa [2]Record{{1},{2}}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {testing.expect(t, !f.result.has_errors)}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{"#simd\n[4]f32", "(#simd [4]\nf32)", "(#type #simd\n[4]f32)", "#type [2]int{1,2}", "#simd"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {testing.expect(t, f.result.has_errors)}
		destroy_expression_fixture(&f)
	}
}

@(test)
type_directives_and_signature_prefixes_keep_separate_roles :: proc(t: ^testing.T) {
	for text in ([?]string{"proc(#soa []T)", "proc(#type int)", "proc(#row_major matrix[2,3]f32)", "proc(#no_alias p:#soa []T)", "proc()->#simd [4]f32 #bounds_check {}", "struct(T:typeid){x:#soa []T}", "union{#simd [4]f32,string}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {
			testing.expect(t, !f.result.has_errors, text)
			testing.expect(t, f.result.expression != 0, text)
			testing.expect_value(t, f.result.region_count, 1 if text == "proc()->#simd [4]f32 #bounds_check {}" else 0)
			prefixes, directives := 0, 0
			for node in f.nodes[:f.result.node_count] {
				if node.kind == .Parameter_Prefix {prefixes += 1}
				if node.kind == .Type_Directive || node.kind == .Helper_Type {directives += 1}
			}
			testing.expect_value(t, prefixes, 1 if text == "proc(#no_alias p:#soa []T)" else 0)
			testing.expect_value(t, directives, 1)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
type_directive_grammar_keeps_layout_values_and_checking_policy_unresolved :: proc(t: ^testing.T) {
	for text in ([?]string{"#type 17", "#simd []f32", "#sparse []int", "#sparse [4]int", "#simd [get_count()]string", "#soa ^Record", "#soa [dynamic;4]Record", "#column_major matrix[0,3]string"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, type_context = true) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
		}
		destroy_expression_fixture(&f)
	}
	for inherited in ([?]bool{false, true}) {
		f: Expression_Fixture
		if make_expression(t, "#simd #opaque_operand", &f, upstream_has_errors = inherited) {
			testing.expect_value(t, f.result.expression, syntax.Node_ID(0))
			testing.expect_value(t, f.result.region_count, 1)
			testing.expect_value(t, f.result.diagnostic_count, 0)
			testing.expect_value(t, f.result.has_errors, inherited)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
type_directive_recovery_and_reuse_preserve_atomic_publication :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "#simd int", &f, type_context = true, upstream_has_errors = true) {return}
	nodes := make([]syntax.Node, f.result.node_count)
	defer delete(nodes)
	messages := make([]diagnostic.Message, f.result.diagnostic_count)
	defer delete(messages)
	sentinel := syntax.Node{kind = .Invalid, span = {77, 1, 2}}
	for &node in nodes {node = sentinel}
	for &message in messages {message.code = "sentinel"}
	previous := context.allocator
	context.allocator = mem.panic_allocator()
	a, short_nodes := parse_type(f.snapshot, f.tokens, f.range, f.workspace, true, nodes[:len(nodes)-1], messages)
	b, short_messages := parse_type(f.snapshot, f.tokens, f.range, f.workspace, true, nodes, nil)
	context.allocator = previous
	testing.expect_value(t, short_nodes, Expression_Error.Insufficient_Buffers)
	testing.expect_value(t, short_messages, Expression_Error.Insufficient_Buffers)
	testing.expect_value(t, a, b)
	for node in nodes {testing.expect_value(t, node, sentinel)}
	for message in messages {testing.expect_value(t, message.code, "sentinel")}
	for _ in 0..<3 {
		_, expression_error := measure_expression(f.snapshot, f.tokens, f.range, f.workspace, false, false)
		testing.expect_value(t, expression_error, Expression_Error.None)
		parsed, error := parse_type(f.snapshot, f.tokens, f.range, f.workspace, true, nodes, messages)
		testing.expect_value(t, error, Expression_Error.None)
		testing.expect_value(t, parsed, a)
		for node, i in nodes {testing.expect_value(t, node, f.nodes[i])}
	}
}

@(test)
deep_type_directive_chains_preserve_bounded_iterative_storage :: proc(t: ^testing.T) {
	for helper in ([?]bool{false, true}) {
		bytes := make([]u8, 20000)
		count := 0
		for _ in 0..<2000 {count += copy(bytes[count:], "#type " if helper else "#simd ")}
		count += copy(bytes[count:], "[4]f32")
		f: Expression_Fixture
		if make_expression(t, string(bytes[:count]), &f, type_context = true) {testing.expect(t, !f.result.has_errors)}
		destroy_expression_fixture(&f)
		delete(bytes)
	}
}

@(test)
generated_type_directives_publish_valid_recovered_storage :: proc(t: ^testing.T) {
	words := [?]string{"#simd", "#soa", "#type", "#row_major", "#column_major", "#sparse", "#opaque_operand", "x", "int", "4", "matrix", "dynamic", "proc", "(", ")", "[", "]", "{", "}", ",", ";", ":", "+", "\n"}
	seed: u32 = 0x19d47bc3
	for index in 0..<1024 {
		bytes: [768]u8
		count := copy(bytes[:], "#simd ")
		for _ in 0..<36 {
			seed = seed ~ (seed << 13)
			seed = seed ~ (seed >> 17)
			seed = seed ~ (seed << 5)
			count += copy(bytes[count:], words[int(seed % u32(len(words)))])
			bytes[count] = ' '; count += 1
		}
		f: Expression_Fixture
		_ = make_expression(t, string(bytes[:count]), &f, type_context = index%2 == 0)
		destroy_expression_fixture(&f)
	}
}
