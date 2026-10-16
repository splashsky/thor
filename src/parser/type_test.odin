package parser

import "../syntax"
import "../source"
import "../diagnostic"
import "core:testing"

@(test)
type_constructors_preserve_parameters_element_types_and_source_order :: proc(t: ^testing.T) {
	Example :: struct {text: string, kind: syntax.Kind}
	examples := [?]Example{
		{"^int", .Pointer_Type}, {"[^]u8", .Multi_Pointer_Type},
		{"[]int", .Slice_Type}, {"[1 + 2]int", .Array_Type},
		{"[?]int", .Array_Type}, {"[dynamic]int", .Dynamic_Array_Type},
		{"[dynamic; 8]int", .Fixed_Dynamic_Array_Type},
		{"[dynamic;]int", .Dynamic_Array_Type},
		{"map[string][]pkg.Value", .Map_Type}, {"distinct int", .Distinct_Type},
		{"^map[string][dynamic; 8][]pkg.Value", .Pointer_Type},
		{"pkg.Type(N)", .Call_Expression}, {"(pkg.Type)", .Parenthesized_Expression},
	}
	for example in examples {
		f: Expression_Fixture
		if make_expression(t, example.text, &f, type_context = true) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
			testing.expect_value(t, f.nodes[1].kind, syntax.Kind.Type_Region)
			root, _ := syntax.node(f.tree, f.result.expression)
			testing.expect_value(t, root.kind, example.kind)
			testing.expect_value(t, expression_text(&f, f.result.expression), example.text)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
types_in_value_expressions_preserve_pointer_conversion_binding :: proc(t: ^testing.T) {
	Example :: struct {text: string, kind: syntax.Kind}
	examples := [?]Example{
		{"^int(nil)", .Pointer_Type}, {"(^int)(nil)", .Call_Expression},
		{"[]int", .Slice_Type}, {"[dynamic; 4]int", .Fixed_Dynamic_Array_Type},
		{"map[string][]int", .Map_Type}, {"distinct pkg.Type", .Distinct_Type},
	}
	for example in examples {
		f: Expression_Fixture
		if make_expression(t, example.text, &f) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
			root, _ := syntax.node(f.tree, f.result.expression)
			testing.expect_value(t, root.kind, example.kind)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
cast_and_assertion_destination_types_are_explicit_syntax_children :: proc(t: ^testing.T) {
	Example :: struct {text: string, kind: syntax.Kind}
	examples := [?]Example{
		{"cast(^int) nil", .Cast_Expression},
		{"transmute(u32) value", .Cast_Expression},
		{"cast(f64) value.x[0]", .Cast_Expression},
		{"variant.(^pkg.Type)", .Type_Assertion_Expression},
		{"variant.(map[string][]int).field", .Selector_Expression},
		{"cast(int) 1 + 2", .Binary_Expression},
	}
	for example in examples {
		f: Expression_Fixture
		if make_expression(t, example.text, &f) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
			root, _ := syntax.node(f.tree, f.result.expression)
			testing.expect_value(t, root.kind, example.kind)
			if example.kind == .Cast_Expression {
				op, _ := syntax.first_child(f.tree, f.result.expression)
				type_arg, _ := syntax.next_sibling(f.tree, op)
				value, _ := syntax.node(f.tree, type_arg)
				testing.expect_value(t, value.kind, syntax.Kind.Type_Argument)
			}
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
type_and_cast_newline_contexts_remain_local :: proc(t: ^testing.T) {
	for text in ([?]string{"(int\n)", "[dynamic\n]int", "[dynamic;\n4]int"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, type_context = true) {testing.expect(t, !f.result.has_errors)}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{"[]\nint", "^\nint", "[2\n]int", "map[string\n]int"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, type_context = true) {testing.expect(t, f.result.has_errors)}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{"(^\nint)", "([]\nint)", "[2\n]int", "(cast(int)\n1)", "cast((int\n)) 1"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {testing.expect(t, !f.result.has_errors)}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{"cast(int)\n1", "(variant.(int\n))"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {testing.expect(t, f.result.has_errors)}
		destroy_expression_fixture(&f)
	}
}

@(test)
type_syntax_does_not_resolve_names_or_apply_semantic_type_rules :: proc(t: ^testing.T) {
	for text in ([?]string{"Unknown", "1", "(1 + 2)", "map[]int", "[?]int"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, type_context = true) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
		}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{"struct($T: typeid) #packed {x: #soa #opaque_operand []T}", "proc($T: typeid, #no_alias p:#soa #opaque_operand []T) #bounds_check", "union #no_nil {#simd #opaque_operand [4]f32, string}", "#soa #opaque_operand []Record"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, type_context = true) {
			testing.expect_value(t, f.result.region_count, 1)
			testing.expect_value(t, f.result.expression, syntax.Node_ID(0))
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
type_recovery_publishes_valid_storage_and_human_findings :: proc(t: ^testing.T) {
	Example :: struct {text, code: string}
	examples := [?]Example{
		{"", "PAR025"}, {"^ ", "PAR025"}, {"[] ", "PAR025"},
		{".Red", "PAR025"}, {"int + int", "PAR026"}, {"[2 int", "PAR027"},
		{"map ", "PAR027"}, {"map int", "PAR027"},
		{"[dynamic, 4]int", "PAR028"},
	}
	for example in examples {
		f: Expression_Fixture
		if make_expression(t, example.text, &f, type_context = true) {
			testing.expect(t, f.result.has_errors)
			testing.expect_value(t, f.messages[0].code, example.code)
		}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{"cast() 1", "cast(int)", "cast int 1", "cast(int 1", "variant.()", "variant.(int", "f() or_return.(int)"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {testing.expect(t, f.result.has_errors)}
		destroy_expression_fixture(&f)
	}
}

@(test)
type_api_failures_preserve_outputs_and_report_exact_required_counts :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "[]", &f, type_context = true) {return}
	nodes := [?]syntax.Node{{kind = .Invalid}}
	messages := [?]diagnostic.Message{{code = "sentinel"}}
	required, short_nodes := parse_type(f.snapshot, f.tokens, f.range, f.workspace, false, nodes[:], messages[:])
	_, short_messages := parse_type(f.snapshot, f.tokens, f.range, f.workspace, false, f.nodes, nil)
	_, no_source := parse_type(nil, f.tokens, f.range, f.workspace, false, nodes[:], messages[:])
	_, no_workspace := parse_type(f.snapshot, f.tokens, f.range, nil, false, nodes[:], messages[:])
	_, bad_range := parse_type(f.snapshot, f.tokens, {1, 0}, f.workspace, false, nodes[:], messages[:])
	_, no_eof := parse_type(f.snapshot, f.tokens[:len(f.tokens)-1], f.range, f.workspace, false, nodes[:], messages[:])
	small, creation_error := create_expression_workspace(1, context.allocator)
	testing.expect_value(t, creation_error, Expression_Error.None)
	defer destroy_expression_workspace(&small)
	_, short_workspace := parse_type(f.snapshot, f.tokens, f.range, small, false, nodes[:], messages[:])
	testing.expect_value(t, required.node_count, f.result.node_count)
	testing.expect_value(t, required.diagnostic_count, f.result.diagnostic_count)
	testing.expect_value(t, short_nodes, Expression_Error.Insufficient_Buffers)
	testing.expect_value(t, short_messages, Expression_Error.Insufficient_Buffers)
	testing.expect_value(t, no_source, Expression_Error.Invalid_Source)
	testing.expect_value(t, no_workspace, Expression_Error.Invalid_Workspace)
	testing.expect_value(t, bad_range, Expression_Error.Invalid_Range)
	testing.expect_value(t, no_eof, Expression_Error.Invalid_Stream)
	testing.expect_value(t, short_workspace, Expression_Error.Insufficient_Workspace)
	testing.expect_value(t, nodes[0].kind, syntax.Kind.Invalid)
	testing.expect_value(t, messages[0].code, "sentinel")
}

@(test)
deep_type_and_cast_chains_use_the_explicit_workspace :: proc(t: ^testing.T) {
	bytes := make([]u8, 12001)
	defer delete(bytes)
	for i in 0..<2000 {bytes[i] = '^'}
	length := 2000 + copy(bytes[2000:], "int")
	f: Expression_Fixture
	if make_expression(t, string(bytes[:length]), &f, type_context = true) {
		testing.expect(t, !f.result.has_errors)
		testing.expect_value(t, f.result.region_count, 0)
	}
	destroy_expression_fixture(&f)
	length = 0
	for _ in 0..<1000 {length += copy(bytes[length:], "cast(int) ")}
	bytes[length] = '1'; length += 1
	f2: Expression_Fixture
	if make_expression(t, string(bytes[:length]), &f2) {testing.expect(t, !f2.result.has_errors)}
	destroy_expression_fixture(&f2)
}

@(test)
mixed_type_tokens_have_bounded_recovery_and_valid_preorder_storage :: proc(t: ^testing.T) {
	words := [?]string{"map", "cast", "transmute", "distinct", "dynamic", "int", "[", "]", "(", ")", "^", "?", ";", ",", "1", "+", "\n"}
	seed: u32 = 0x72fabc19
	for _ in 0..<512 {
		bytes: [1024]u8
		length := 0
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
type_parsing_propagates_prior_errors_without_adding_diagnostics :: proc(t: ^testing.T) {
	for text in ([?]string{"[]int", "struct {x: int}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, upstream_has_errors = true, type_context = true) {
			testing.expect(t, f.result.has_errors)
			testing.expect_value(t, f.result.diagnostic_count, 0)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
declaration_type_regions_keep_full_stream_coordinates_and_raw_origins :: proc(t: ^testing.T) {
	f: Outline_Fixture
	defer source.destroy_snapshot(&f.snapshot)
	if !make_outline(t, "package main\nitems: map[string][dynamic; 8]^int\nmain :: proc() {}", &f) {return}
	region: syntax.Token_Range
	for node in f.nodes[:f.result.node_count] {
		if node.kind == .Type_Region {region = node.tokens; break}
	}
	testing.expect(t, region.start > 0)
	workspace, creation_error := create_expression_workspace(int(region.end-region.start), context.allocator)
	if !testing.expect_value(t, creation_error, Expression_Error.None) {return}
	defer destroy_expression_workspace(&workspace)
	nodes: [128]syntax.Node
	messages: [8]diagnostic.Message
	result, error := parse_type(f.snapshot, f.tokens[:f.input.token_count], region, workspace, f.result.has_errors, nodes[:], messages[:])
	if !testing.expect_value(t, error, Expression_Error.None) {return}
	testing.expect(t, !result.has_errors)
	testing.expect_value(t, result.region_count, 0)
	testing.expect_value(t, nodes[1].tokens, region)
	tree, tree_error := syntax.create_tree(f.snapshot, f.tokens[:f.input.token_count], nodes[:result.node_count], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	type_node, _ := syntax.node(tree, result.type_node)
	testing.expect_value(t, type_node.kind, syntax.Kind.Map_Type)
	token, _ := syntax.token(tree, type_node.tokens.start)
	testing.expect_value(t, token.origin, f.tokens[int(region.start)].origin)
}
