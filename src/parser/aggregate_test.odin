package parser

import "../syntax"
import "../source"
import "../diagnostic"
import "core:testing"

@(test)
composite_literals_bind_to_the_complete_type_before_postfix_operations :: proc(t: ^testing.T) {
	Example :: struct {text: string, kind: syntax.Kind}
	examples := [?]Example{
		{"{}", .Composite_Expression}, {"{1, {2, 3}}", .Composite_Expression},
		{"Point{x = 1, y = 2}", .Composite_Expression},
		{"[2][2]int{{1, 2}, {3, 4}}", .Composite_Expression},
		{"map[string][]int{\"a\" = {1, 2}}", .Composite_Expression},
		{"[dynamic; 8]int{1, 2}", .Composite_Expression},
		{"(pkg.Type){1}.field[0]", .Index_Expression},
		{"Factory(N){1}", .Composite_Expression},
		{"struct {x: int}{x = 2}.x + 1", .Binary_Expression},
		{"[2]struct {x: int}{{1}, {2}}", .Composite_Expression},
	}
	for example in examples {
		f: Expression_Fixture
		if make_expression(t, example.text, &f) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
			root, _ := syntax.node(f.tree, f.result.expression)
			testing.expect_value(t, root.kind, example.kind)
			testing.expect_value(t, expression_text(&f, f.result.expression), example.text)
		}
		destroy_expression_fixture(&f)
	}
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "[2]int{1, 2}", &f) {return}
	type_node, _ := syntax.first_child(f.tree, f.result.expression)
	list, _ := syntax.next_sibling(f.tree, type_node)
	value, _ := syntax.node(f.tree, type_node)
	testing.expect_value(t, value.kind, syntax.Kind.Array_Type)
	testing.expect_value(t, expression_text(&f, type_node), "[2]int")
	testing.expect_value(t, expression_text(&f, list), "{1, 2}")
}

@(test)
keyed_elements_preserve_ranges_keys_values_and_written_order :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "[6]int{0 = first(), 2..<4 = second(), 4..=5 = third()}", &f) {return}
	testing.expect(t, !f.result.has_errors)
	type_node, _ := syntax.first_child(f.tree, f.result.expression)
	list, _ := syntax.next_sibling(f.tree, type_node)
	element, _ := syntax.first_child(f.tree, list)
	keys := [?]string{"0", "2..<4", "4..=5"}
	values := [?]string{"first()", "second()", "third()"}
	for i in 0..<3 {
		node, _ := syntax.node(f.tree, element)
		testing.expect_value(t, node.kind, syntax.Kind.Element_Value)
		key, _ := syntax.first_child(f.tree, element)
		equal, _ := syntax.next_sibling(f.tree, key)
		value, _ := syntax.next_sibling(f.tree, equal)
		testing.expect_value(t, expression_text(&f, key), keys[i])
		testing.expect_value(t, expression_text(&f, equal), "=")
		testing.expect_value(t, expression_text(&f, value), values[i])
		element, _ = syntax.next_sibling(f.tree, element)
	}
	testing.expect_value(t, element, syntax.Node_ID(0))
}

@(test)
aggregate_types_retain_named_fields_variants_and_enum_bases :: proc(t: ^testing.T) {
	Example :: struct {text: string, kind: syntax.Kind}
	examples := [?]Example{
		{"struct {}", .Struct_Type},
		{"struct {x, y: int, using point: struct {z: int}, label: string `tag`}", .Struct_Type},
		{"union {int, []string, ^struct {x: int}}", .Union_Type},
		{"enum {A, B = 4, C}", .Enum_Type},
		{"enum u8 {A, B = 4, C}", .Enum_Type},
		{"enum (pkg.Base)\n{A, B}", .Enum_Type},
		{"^struct {items: map[string][]union {int, string}}", .Pointer_Type},
	}
	for example in examples {
		f: Expression_Fixture
		if make_expression(t, example.text, &f, type_context = true) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
			root, _ := syntax.node(f.tree, f.result.expression)
			testing.expect_value(t, root.kind, example.kind)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
structure_field_children_distinguish_names_using_types_and_tags :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "struct {x, y: pkg.Point `json`}", &f, type_context = true) {return}
	testing.expect(t, !f.result.has_errors)
	op, _ := syntax.first_child(f.tree, f.result.expression)
	list, _ := syntax.next_sibling(f.tree, op)
	field, _ := syntax.first_child(f.tree, list)
	child, _ := syntax.first_child(f.tree, field)
	kinds := [?]syntax.Kind{.Name_List, .Operator, .Selector_Expression, .Literal_Expression}
	texts := [?]string{"x, y", ":", "pkg.Point", "`json`"}
	for i in 0..<len(kinds) {
		node, _ := syntax.node(f.tree, child)
		testing.expect_value(t, node.kind, kinds[i])
		testing.expect_value(t, expression_text(&f, child), texts[i])
		if node.kind == .Name_List {
			name, _ := syntax.first_child(f.tree, child)
			testing.expect_value(t, expression_text(&f, name), "x")
			name, _ = syntax.next_sibling(f.tree, name)
			testing.expect_value(t, expression_text(&f, name), "y")
		}
		child, _ = syntax.next_sibling(f.tree, child)
	}
	testing.expect_value(t, child, syntax.Node_ID(0))
	f2: Expression_Fixture
	defer destroy_expression_fixture(&f2)
	if !make_expression(t, "struct {using point: pkg.Point}", &f2, type_context = true) {return}
	for node, i in f2.nodes[:f2.result.node_count] {
		if node.kind != .Field_Declaration {continue}
		prefix, _ := syntax.first_child(f2.tree, syntax.Node_ID(i + 1))
		testing.expect_value(t, expression_text(&f2, prefix), "using")
	}
}

@(test)
enum_fields_keep_implicit_and_explicit_values_distinct :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "enum u8 {A, B = 4, C}", &f, type_context = true) {return}
	op, _ := syntax.first_child(f.tree, f.result.expression)
	base, _ := syntax.next_sibling(f.tree, op)
	list, _ := syntax.next_sibling(f.tree, base)
	testing.expect_value(t, expression_text(&f, base), "u8")
	field, _ := syntax.first_child(f.tree, list)
	for expected in ([?]string{"A", "B = 4", "C"}) {
		node, _ := syntax.node(f.tree, field)
		testing.expect_value(t, node.kind, syntax.Kind.Enum_Field)
		testing.expect_value(t, expression_text(&f, field), expected)
		field, _ = syntax.next_sibling(f.tree, field)
	}
	testing.expect_value(t, field, syntax.Node_ID(0))
}

@(test)
aggregate_lists_own_newline_policy_and_restore_enclosing_context :: proc(t: ^testing.T) {
	for text in ([?]string{"[]int{1,\n2,\n}", "([]int{(1\n), 2\n})", "struct {x: int,\ny: []int\n}", "enum u8\n{A, B\n}", "union {int,\nstring\n}", "[]int{0..<2 = 1}[0]..<limit"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, true) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
		}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{"([]int{1\n2})", "struct {x: int\ny: int}", "(union {int\nstring})", "enum {A\nB}", "[]int{1;}", "([]int{1\n;})"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {
			testing.expect(t, f.result.has_errors)
			testing.expect_value(t, f.messages[0].code, "PAR030")
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
aggregate_syntax_does_not_resolve_keys_fields_names_layout_or_liveness :: proc(t: ^testing.T) {
	for text in ([?]string{"Unknown{x = 1, x = 2}", "[^]int{1}", "[]int{1, 0 = 2}", "enum {A, A, 1 = 7}", "union {Unknown, Unknown}", "struct {x: Unknown, x: Other}", "map[int]int{missing() = effect()}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
		}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{"(^int){}", "(1 + 2){}", "(.Name){}", "context{}", "typeid{}", "T{}{}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {testing.expect(t, f.result.has_errors)}
		destroy_expression_fixture(&f)
	}
}

@(test)
aggregate_recovery_publishes_valid_storage_and_focused_findings :: proc(t: ^testing.T) {
	Example :: struct {text, code: string}
	examples := [?]Example{
		{"T{1 2}", "PAR030"}, {"T{1", "PAR031"},
		{"struct", "PAR032"}, {"union", "PAR032"},
		{"struct {x,: int}", "PAR033"}, {"struct {x: int = 1}", "PAR034"},
		{"struct {x := 1}", "PAR034"}, {"struct {x:}", "PAR025"},
		{"struct {using x, y: Point}", "PAR035"},
		{"T{x = }", "PAR013"}, {"enum {A = }", "PAR013"},
		{"union {[]}", "PAR025"}, {"T{1,,2}", "PAR013"},
	}
	for example in examples {
		f: Expression_Fixture
		if make_expression(t, example.text, &f) {
			testing.expect(t, f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
			testing.expect_value(t, f.messages[0].code, example.code)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
aggregate_grammar_obligations_preserve_the_whole_selection_and_prior_errors :: proc(t: ^testing.T) {
	for text in ([?]string{"struct #packed {x: #soa #opaque_operand []T}", "struct($T: typeid) #packed {x: #soa #opaque_operand []T}", "union #no_nil {#simd #opaque_operand [4]f32, string}", "struct {[]int, x: int}", "struct {x: proc(#no_alias x: #soa #opaque_operand []T)}", "T{1 +, proc(x:int=#opaque_operand) #bounds_check {}}"}) {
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
aggregate_output_is_atomic_and_independent_of_workspace_reuse :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "struct {x: []int, y: union {int, string}}", &f, type_context = true) {return}
	nodes := make([]syntax.Node, f.result.node_count)
	defer delete(nodes)
	nodes[0].kind = .Invalid
	messages: [1]diagnostic.Message
	messages[0].code = "sentinel"
	_, short := parse_type(f.snapshot, f.tokens, f.range, f.workspace, false, nodes[:len(nodes)-1], messages[:])
	testing.expect_value(t, short, Expression_Error.Insufficient_Buffers)
	testing.expect_value(t, nodes[0].kind, syntax.Kind.Invalid)
	testing.expect_value(t, messages[0].code, "sentinel")
	_, error := parse_expression(f.snapshot, f.tokens, f.range, f.workspace, true, false, nodes, messages[:])
	testing.expect_value(t, error, Expression_Error.None)
	destroy_expression_workspace(&f.workspace)
	root, _ := syntax.node(f.tree, f.result.expression)
	testing.expect_value(t, root.kind, syntax.Kind.Struct_Type)
	testing.expect_value(t, f.nodes[1].kind, syntax.Kind.Type_Region)
}

@(test)
deep_aggregate_and_composite_nesting_uses_explicit_scratch :: proc(t: ^testing.T) {
	bytes := make([]u8, 16001)
	defer delete(bytes)
	length := 0
	for _ in 0..<2000 {bytes[length] = '{'; length += 1}
	bytes[length] = '1'; length += 1
	for _ in 0..<2000 {bytes[length] = '}'; length += 1}
	f: Expression_Fixture
	if make_expression(t, string(bytes[:length]), &f) {
		testing.expect(t, !f.result.has_errors)
		testing.expect_value(t, f.result.region_count, 0)
	}
	destroy_expression_fixture(&f)
	length = 0
	for _ in 0..<1000 {length += copy(bytes[length:], "struct {x: ")}
	length += copy(bytes[length:], "int")
	for _ in 0..<1000 {bytes[length] = '}'; length += 1}
	f2: Expression_Fixture
	if make_expression(t, string(bytes[:length]), &f2, type_context = true) {
		testing.expect(t, !f2.result.has_errors)
		testing.expect_value(t, f2.result.region_count, 0)
	}
	destroy_expression_fixture(&f2)
}

@(test)
mixed_aggregate_tokens_have_bounded_repeatable_recovery :: proc(t: ^testing.T) {
	words := [?]string{"struct", "union", "enum", "using", "int", "x", "0", "[]", "{}", "{", "}", "(", ")", "[", "]", "=", ":", ",", ";", "+", "..<", "\n", "`tag`"}
	seed: u32 = 0x291c07ea
	for _ in 0..<1024 {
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
aggregate_findings_require_complete_output_capacity :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "struct {using x, y: int = 1}", &f, type_context = true) {return}
	testing.expect_value(t, f.result.diagnostic_count, 2)
	nodes := make([]syntax.Node, f.result.node_count)
	defer delete(nodes)
	nodes[0].kind = .Invalid
	messages: [2]diagnostic.Message
	messages[0].code = "sentinel"
	result, error := parse_type(f.snapshot, f.tokens, f.range, f.workspace, false, nodes, messages[:1])
	testing.expect_value(t, error, Expression_Error.Insufficient_Buffers)
	testing.expect_value(t, result.diagnostic_count, 2)
	testing.expect_value(t, nodes[0].kind, syntax.Kind.Invalid)
	testing.expect_value(t, messages[0].code, "sentinel")
}

@(test)
declaration_composites_retain_full_stream_ranges_and_raw_origins :: proc(t: ^testing.T) {
	f: Outline_Fixture
	defer source.destroy_snapshot(&f.snapshot)
	if !make_outline(t, "package main\nvalue :: Record{x = 1 /* gap */, y = {2, 3}}\nmain :: proc() {}", &f) {return}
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
	testing.expect_value(t, result.region_count, 0)
	tree, tree_error := syntax.create_tree(f.snapshot, f.tokens[:f.input.token_count], nodes[:result.node_count], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	count := 0
	for node in nodes[:result.node_count] {
		if node.kind != .Literal_Expression {continue}
		token, _ := syntax.token(tree, node.tokens.start)
		testing.expect_value(t, token, f.tokens[int(node.tokens.start)])
		testing.expect(t, token.origin > 0)
		count += 1
	}
	testing.expect_value(t, count, 3)
}
