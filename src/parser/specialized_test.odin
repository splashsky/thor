package parser

import "../syntax"
import "../diagnostic"
import "core:testing"

@(test)
matrix_dimensions_keep_row_comma_column_and_element_roles :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "matrix[rows+1, columns*2]pkg.Scalar", &f, type_context = true) {return}
	testing.expect(t, !f.result.has_errors)
	testing.expect_value(t, f.result.region_count, 0)
	op, _ := syntax.first_child(f.tree, f.result.expression)
	parameters, _ := syntax.next_sibling(f.tree, op)
	element, _ := syntax.next_sibling(f.tree, parameters)
	testing.expect_value(t, expression_text(&f, op), "matrix")
	testing.expect_value(t, expression_text(&f, parameters), "[rows+1, columns*2]")
	testing.expect_value(t, expression_text(&f, element), "pkg.Scalar")
	row, _ := syntax.first_child(f.tree, parameters)
	comma, _ := syntax.next_sibling(f.tree, row)
	column, _ := syntax.next_sibling(f.tree, comma)
	testing.expect_value(t, expression_text(&f, row), "rows+1")
	testing.expect_value(t, expression_text(&f, comma), ",")
	testing.expect_value(t, expression_text(&f, column), "columns*2")
	for text in ([?]string{"matrix[,columns]Scalar", "matrix[rows,]Scalar"}) {
		missing: Expression_Fixture
		if make_expression(t, text, &missing, type_context = true) {
			testing.expect(t, !missing.result.has_errors)
			keyword, _ := syntax.first_child(missing.tree, missing.result.expression)
			missing_parameters, _ := syntax.next_sibling(missing.tree, keyword)
			first, _ := syntax.first_child(missing.tree, missing_parameters)
			second, _ := syntax.next_sibling(missing.tree, first)
			last, _ := syntax.next_sibling(missing.tree, second)
			testing.expect_value(t, expression_text(&missing, first), "," if text == "matrix[,columns]Scalar" else "rows")
			testing.expect_value(t, expression_text(&missing, second), "columns" if text == "matrix[,columns]Scalar" else ",")
			testing.expect_value(t, last, syntax.Node_ID(0))
		}
		destroy_expression_fixture(&missing)
	}
}

@(test)
bit_set_domain_and_optional_backing_preserve_ranges_and_source_order :: proc(t: ^testing.T) {
	for text in ([?]string{"bit_set[Kind]", "bit_set[Kind;u16]", "bit_set[0..<8;u8]", "bit_set[-3..=3]", "bit_set[(0..<8);[2]u8]"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, type_context = true) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
			root, _ := syntax.node(f.tree, f.result.expression)
			testing.expect_value(t, root.kind, syntax.Kind.Bit_Set_Type)
		}
		destroy_expression_fixture(&f)
	}
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "bit_set[0..<8;u16]", &f, type_context = true) {return}
	op, _ := syntax.first_child(f.tree, f.result.expression)
	parameters, _ := syntax.next_sibling(f.tree, op)
	domain, _ := syntax.first_child(f.tree, parameters)
	separator, _ := syntax.next_sibling(f.tree, domain)
	backing, _ := syntax.next_sibling(f.tree, separator)
	testing.expect_value(t, expression_text(&f, domain), "0..<8")
	testing.expect_value(t, expression_text(&f, separator), ";")
	testing.expect_value(t, expression_text(&f, backing), "u16")
}

@(test)
bit_field_backing_names_types_widths_and_tags_have_distinct_roles :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "bit_field u16 {x:u8|1+2 `tag`, y:u16|8}", &f, type_context = true) {return}
	testing.expect(t, !f.result.has_errors)
	testing.expect_value(t, f.result.region_count, 0)
	op, _ := syntax.first_child(f.tree, f.result.expression)
	backing, _ := syntax.next_sibling(f.tree, op)
	list, _ := syntax.next_sibling(f.tree, backing)
	testing.expect_value(t, expression_text(&f, backing), "u16")
	field, _ := syntax.first_child(f.tree, list)
	value, _ := syntax.node(f.tree, field)
	testing.expect_value(t, value.kind, syntax.Kind.Bit_Field_Declaration)
	child, _ := syntax.first_child(f.tree, field)
	kinds := [?]syntax.Kind{.Name_List, .Operator, .Identifier_Expression, .Operator, .Bit_Width, .Literal_Expression}
	texts := [?]string{"x", ":", "u8", "|", "1+2", "`tag`"}
	for i in 0..<len(kinds) {
		node, _ := syntax.node(f.tree, child)
		testing.expect_value(t, node.kind, kinds[i])
		testing.expect_value(t, expression_text(&f, child), texts[i])
		child, _ = syntax.next_sibling(f.tree, child)
	}
	testing.expect_value(t, child, syntax.Node_ID(0))
	field, _ = syntax.next_sibling(f.tree, field)
	testing.expect_value(t, expression_text(&f, field), "y:u16|8")
}

@(test)
specialized_type_literals_bind_to_complete_types_with_explicit_eligibility :: proc(t: ^testing.T) {
	for text in ([?]string{"matrix[2,2]f64{1,2,3,4}[0,1]", "bit_set[0..<8;u16]{0,2}", "[]matrix[2,2]f32", "struct{value:bit_field u8{x:u8|3}}", "proc(value:matrix[2,2]$T)->bit_set[Kind]", "cast(matrix[2,2]f32) value", "variant.(bit_set[Kind])"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
		}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{"bit_field u8{x:u8|3}{x=2}", "(bit_field u8{x:u8|3}){x=2}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {testing.expect(t, f.result.has_errors, text)}
		destroy_expression_fixture(&f)
	}
}

@(test)
specialized_types_preserve_local_newline_range_and_header_context :: proc(t: ^testing.T) {
	for text in ([?]string{"matrix[2,\n3]f64", "matrix[(2\n),3]f64", "(matrix[2\n,3]f64)", "bit_set[0..<8;\nu16]", "bit_field u8\n{x:u8|\n3\n}", "(bit_field u8{x:u8|(1\n)})", "bit_set[0..<8]{0}..<limit"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, true) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
		}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{"matrix[2\n,3]f64", "matrix[2,3\n]f64", "bit_set[0..<8\n]", "(bit_field u8{x:u8|3\ny:u8|2})", "bit_field u8{x:u8|1..<3}", "bit_set[0..<8][0..<2]"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {testing.expect(t, f.result.has_errors, text)}
		destroy_expression_fixture(&f)
	}
}

@(test)
specialized_type_recovery_has_focused_findings_and_valid_storage :: proc(t: ^testing.T) {
	Example :: struct {text, code: string}
	for example in ([?]Example{
		{"matrix 2,3]f64", "PAR027"}, {"matrix[2 3]f64", "PAR082"},
		{"matrix[,3]f64", "PAR013"}, {"matrix[2,]f64", "PAR013"},
		{"matrix[2,3 f64", "PAR027"}, {"matrix[2,3]", "PAR025"},
		{"bit_set[]", "PAR013"}, {"bit_set[0..<8, u16]", "PAR083"},
		{"bit_set[0..<8;]", "PAR025"}, {"bit_set[Kind", "PAR027"},
		{"bit_field {x:u8|3}", "PAR025"}, {"bit_field u8", "PAR032"},
		{"bit_field u8{x,y:u8|3}", "PAR084"}, {"bit_field u8{42:u8|3}", "PAR084"},
		{"bit_field u8{x u8|3}", "PAR085"}, {"bit_field u8{x:u8 3}", "PAR085"},
		{"bit_field u8{x:|3}", "PAR025"}, {"bit_field u8{x:u8|}", "PAR013"},
		{"bit_field u8{x:u8|3", "PAR031"}, {"bit_field u8{x:u8|3;y:u8|2}", "PAR030"},
	}) {
		f: Expression_Fixture
		type_mode := example.text != "matrix[,3]f64" && example.text != "matrix[2,]f64" && example.text != "bit_field u8{x:u8|}"
		if make_expression(t, example.text, &f, type_context = type_mode) {
			testing.expect(t, f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
			testing.expect_value(t, f.messages[0].code, example.code)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
specialized_syntax_does_not_evaluate_bounds_choose_layout_or_skip_checks :: proc(t: ^testing.T) {
	for text in ([?]string{"matrix[-1,0]Unknown", "matrix[effect(),missing]f32", "matrix[,2]f64", "matrix[2,]f64", "bit_field u8{x:u8|}", "bit_set[0..<1000;u8]", "bit_set[-3..=3;u8]", "bit_set[Unknown;Other]", "bit_field u8{x:u8|9,x:Unknown|-1}", "bit_field u8{x:u8|1|2}", "bit_field Unknown{}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, type_context = true) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
		}
		destroy_expression_fixture(&f)
	}
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "matrix[test(proc(){}),2]f64", &f, upstream_has_errors = true) {return}
	testing.expect(t, f.result.has_errors)
	testing.expect_value(t, f.result.diagnostic_count, 0)
	testing.expect_value(t, f.result.region_count, 1)
	f2: Expression_Fixture
	defer destroy_expression_fixture(&f2)
	if make_expression(t, "bit_field u8{x:u8|test(proc(){})}", &f2, type_context = true) {
		testing.expect(t, !f2.result.has_errors)
		testing.expect_value(t, f2.result.region_count, 1)
	}
}

@(test)
specialized_handoffs_and_atomic_outputs_preserve_owned_artifacts :: proc(t: ^testing.T) {
	for text in ([?]string{"matrix[2,2]#simd #opaque_operand [4]f32", "bit_set[#opaque_operand(Kind)]", "bit_field #align(8) u64{x:u8|3}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, upstream_has_errors = true) {
			testing.expect(t, f.result.has_errors)
			testing.expect_value(t, f.result.diagnostic_count, 0)
			testing.expect_value(t, f.result.region_count, 1)
			testing.expect_value(t, f.result.expression, syntax.Node_ID(0))
		}
		destroy_expression_fixture(&f)
	}
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "bit_set[0..<8,u16]", &f, type_context = true) {return}
	nodes := make([]syntax.Node, f.result.node_count)
	defer delete(nodes)
	nodes[0].kind = .Invalid
	messages: [1]diagnostic.Message
	messages[0].code = "sentinel"
	_, short := parse_type(f.snapshot, f.tokens, f.range, f.workspace, false, nodes[:len(nodes)-1], messages[:])
	testing.expect_value(t, short, Expression_Error.Insufficient_Buffers)
	testing.expect_value(t, nodes[0].kind, syntax.Kind.Invalid)
	_, missing := parse_type(f.snapshot, f.tokens, f.range, f.workspace, false, nodes, messages[:0])
	testing.expect_value(t, missing, Expression_Error.Insufficient_Buffers)
	testing.expect_value(t, messages[0].code, "sentinel")
	_, reuse := measure_type(f.snapshot, f.tokens, {1,2}, f.workspace, false)
	testing.expect_value(t, reuse, Expression_Error.None)
	destroy_expression_workspace(&f.workspace)
	root, _ := syntax.node(f.tree, f.result.expression)
	testing.expect_value(t, root.kind, syntax.Kind.Bit_Set_Type)
}

@(test)
deep_specialized_types_use_iterative_scratch_for_nested_types_and_field_lists :: proc(t: ^testing.T) {
	bytes := make([]u8, 100000)
	defer delete(bytes)
	for form in 0..<4 {
		length := copy(bytes, "bit_field u64{" if form == 3 else "")
		for _ in 0..<2000 {length += copy(bytes[length:], "matrix[2,2]" if form == 0 else "bit_set[Kind;" if form == 1 else "bit_field u8{x:" if form == 2 else "x:u8|1,")}
		if form != 3 {length += copy(bytes[length:], "f32" if form == 0 else "u8")}
		if form == 1 || form == 2 {for _ in 0..<2000 {length += copy(bytes[length:], "]" if form == 1 else "|1}")}}
		if form == 3 {length += copy(bytes[length:], "}")}
		f: Expression_Fixture
		if make_expression(t, string(bytes[:length]), &f, type_context = true) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
mixed_specialized_tokens_have_bounded_repeatable_recovery :: proc(t: ^testing.T) {
	words := [?]string{"matrix", "bit_set", "bit_field", "struct", "u8", "T", "x", "0", "1", "..", "..<", "..=", "|", "(", ")", "[", "]", "{", "}", ":", ",", ";", "=", "+", "^", "$", "where", "proc", "case", "\n", "`tag`"}
	seed: u32 = 0x419ba80d
	for _ in 0..<2048 {
		bytes: [1024]u8
		length := copy(bytes[:], "bit_field u8{" if seed % 3 == 0 else "matrix[" if seed % 3 == 1 else "bit_set[")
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
