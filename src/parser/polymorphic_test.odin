package parser

import "../syntax"
import "../diagnostic"
import "core:testing"

@(test)
polymorphic_patterns_preserve_markers_names_and_specialization_structure :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "$Slice/[]$Element", &f, type_context = true) {return}
	testing.expect(t, !f.result.has_errors)
	testing.expect_value(t, f.result.region_count, 0)
	node, _ := syntax.node(f.tree, f.result.expression)
	testing.expect_value(t, node.kind, syntax.Kind.Polymorphic_Type)
	child, _ := syntax.first_child(f.tree, f.result.expression)
	for text in ([?]string{"$", "Slice", "/", "[]$Element"}) {
		testing.expect_value(t, expression_text(&f, child), text)
		child, _ = syntax.next_sibling(f.tree, child)
	}
	testing.expect_value(t, child, syntax.Node_ID(0))
	for text in ([?]string{"$T", "^$T", "[$N]$T", "map[$K]$V", "$T/^$E", "$T/$U/int", "proc(value:$T)->T", "proc(values:..$T)"}) {
		f2: Expression_Fixture
		if make_expression(t, text, &f2, type_context = true) {testing.expect(t, !f2.result.has_errors); testing.expect_value(t, f2.result.region_count, 0)}
		destroy_expression_fixture(&f2)
	}
}

@(test)
compile_time_parameter_names_and_typeid_specializations_have_distinct_roles :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "proc($T:typeid/int, $N,$M:int, value:[$N]T) -> T", &f) {return}
	testing.expect(t, !f.result.has_errors)
	marked, patterns, specialized := 0, 0, 0
	for node, i in f.nodes[:f.result.node_count] {
		if node.kind == .Polymorphic_Name {
			marked += 1
			marker, _ := syntax.first_child(f.tree, syntax.Node_ID(i + 1))
			name, _ := syntax.next_sibling(f.tree, marker)
			testing.expect_value(t, expression_text(&f, marker), "$")
			value, _ := syntax.node(f.tree, name)
			testing.expect_value(t, value.kind, syntax.Kind.Name)
		}
		if node.kind == .Polymorphic_Type {patterns += 1}
		if node.kind == .Typeid_Specialization {specialized += 1}
	}
	testing.expect_value(t, marked, 3)
	testing.expect_value(t, patterns, 1)
	testing.expect_value(t, specialized, 1)
}

@(test)
where_clauses_preserve_all_constraints_and_a_separate_body_obligation :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "proc($N:int, value:$T)->T where N>0, T==int {return value}", &f) {return}
	testing.expect(t, !f.result.has_errors)
	testing.expect_value(t, f.result.region_count, 1)
	signature, _ := syntax.first_child(f.tree, f.result.expression)
	body, _ := syntax.next_sibling(f.tree, signature)
	testing.expect_value(t, expression_text(&f, body), "{return value}")
	clause: syntax.Node_ID
	for node, i in f.nodes[:f.result.node_count] {if node.kind == .Where_Clause {clause = syntax.Node_ID(i + 1)}}
	testing.expect(t, clause != 0)
	keyword, _ := syntax.first_child(f.tree, clause)
	list, _ := syntax.next_sibling(f.tree, keyword)
	testing.expect_value(t, expression_text(&f, keyword), "where")
	testing.expect_value(t, expression_text(&f, list), "N>0, T==int")
	first, _ := syntax.first_child(f.tree, list)
	second, _ := syntax.next_sibling(f.tree, first)
	testing.expect_value(t, expression_text(&f, first), "N>0")
	testing.expect_value(t, expression_text(&f, second), "T==int")
}

@(test)
generic_signature_and_constraint_contexts_remain_local_to_nested_frames :: proc(t: ^testing.T) {
	for text in ([?]string{
		"proc(value:$T)->T where accept(Point{1}) {}",
		"proc(value:$T)->T where (value in set) {}",
		"proc(value:$T)->T where values[Point{1}.x]>0 {}",
		"proc(value:$T)->T where cast(bool) ready {}",
		"proc(value:$T)->T where ready ? left : right {}",
		"proc(value:$T, fallback:proc($N:int)->int) -> proc(value:$U)->U",
		"proc($N:int, callback:=proc(value:$T)->T where ready {}) {}",
		"proc(using value:$T, values:..$U)",
	}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {testing.expect(t, !f.result.has_errors); testing.expect(t, f.result.expression != 0)}
		destroy_expression_fixture(&f)
	}
}

@(test)
polymorphic_and_where_newlines_preserve_list_and_body_boundaries :: proc(t: ^testing.T) {
	for text in ([?]string{"proc(\n$T:typeid,\nvalue:T\n)->T\nwhere T==int\n{}", "proc(value:$T)->T where first,\nsecond {}", "proc(value:$T)->T where (ready\n) {}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {testing.expect(t, !f.result.has_errors)}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{"proc(value:$\nT) {}", "proc($N:int\n$M:int) {}", "proc(value:$T)->T where ready\nother {}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {testing.expect(t, f.result.has_errors || f.result.region_count > 0)}
		destroy_expression_fixture(&f)
	}
}

@(test)
generic_recovery_reports_markers_name_lists_specializations_and_constraints :: proc(t: ^testing.T) {
	Example :: struct {text, code: string}
	for example in ([?]Example{
		{"proc(value:$) {}", "PAR074"}, {"proc(value:$_) {}", "PAR074"},
		{"proc($_:int) {}", "PAR074"}, {"proc(value:$42) {}", "PAR074"},
		{"proc($N,M:int) {}", "PAR075"}, {"proc(N,$M:int) {}", "PAR075"},
		{"proc()->($value:int) {}", "PAR075"}, {"proc(T:typeid/int) {}", "PAR075"},
		{"proc(value:$T/) {}", "PAR025"},
		{"proc(value:$T) where ; {}", "PAR076"}, {"proc(value:$T) where ready, ; {}", "PAR076"},
		{"proc(value:$T) where {}", "PAR077"},
		{"proc(value:$T) where ready", "PAR077"}, {"proc(value:$T) where ready ---", "PAR077"},
	}) {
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
generic_syntax_does_not_bind_names_evaluate_constraints_or_select_instances :: proc(t: ^testing.T) {
	for text in ([?]string{"proc($N:int=2) {}", "proc(value:$T) where false {missing()}", "proc(value:$T) where value>0 {}", "proc($T:typeid/int, value:T) {}", "proc(value:$T)->$Unknown {}", "proc($N,$N:int) {}", "proc(value:$T) where missing_predicate {}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 1)
			testing.expect(t, f.result.expression != 0)
			testing.expect_value(t, expression_text(&f, f.result.expression), text)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
generic_regions_prior_errors_and_type_context_constraints_remain_obligations :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "proc(value:$T, callback:=proc(x:$U)->U where ready {}) where ready {}", &f, upstream_has_errors = true) {return}
	testing.expect(t, f.result.has_errors)
	testing.expect_value(t, f.result.diagnostic_count, 0)
	testing.expect_value(t, f.result.region_count, 2)
	f2: Expression_Fixture
	defer destroy_expression_fixture(&f2)
	if make_expression(t, "proc(value:$T) where ready", &f2, type_context = true) {
		testing.expect(t, f2.result.has_errors)
		testing.expect_value(t, f2.result.region_count, 0)
		testing.expect_value(t, f2.messages[0].code, "PAR077")
	}
	for text in ([?]string{"proc($T:typeid, x:int=#opaque_operand) #bounds_check {}", "proc(value:$T) where #opaque_operand(ready) {}", "proc($T:typeid, #no_alias value:#soa #opaque_operand []T) {}", "struct($T:typeid) #packed {value:#soa #opaque_operand []T}"}) {
		f3: Expression_Fixture
		if make_expression(t, text, &f3, upstream_has_errors = true) {
			testing.expect(t, f3.result.has_errors)
			testing.expect_value(t, f3.result.region_count, 1)
			testing.expect_value(t, f3.result.expression, syntax.Node_ID(0))
			testing.expect_value(t, f3.result.diagnostic_count, 0)
		}
		destroy_expression_fixture(&f3)
	}
}

@(test)
generic_publication_is_atomic_and_independent_of_scratch_reuse :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "proc($N,M:int) where ready {}", &f) {return}
	nodes := make([]syntax.Node, f.result.node_count)
	defer delete(nodes)
	nodes[0].kind = .Invalid
	messages: [2]diagnostic.Message
	messages[0].code = "sentinel"
	required, error := parse_expression(f.snapshot, f.tokens, f.range, f.workspace, false, false, nodes, messages[:0])
	testing.expect_value(t, error, Expression_Error.Insufficient_Buffers)
	testing.expect_value(t, required.node_count, f.result.node_count)
	testing.expect_value(t, nodes[0].kind, syntax.Kind.Invalid)
	testing.expect_value(t, messages[0].code, "sentinel")
	_, reuse_error := measure_type(f.snapshot, f.tokens, {1, 2}, f.workspace, false)
	testing.expect_value(t, reuse_error, Expression_Error.None)
	destroy_expression_workspace(&f.workspace)
	root, _ := syntax.node(f.tree, f.result.expression)
	testing.expect_value(t, root.kind, syntax.Kind.Procedure_Expression)
}

@(test)
deep_polymorphic_types_parameter_lists_and_constraints_use_explicit_scratch :: proc(t: ^testing.T) {
	bytes := make([]u8, 60000)
	defer delete(bytes)
	for form in 0..<3 {
		length := copy(bytes, "" if form == 0 else "proc(" if form == 1 else "proc(value:$T) where ")
		for _ in 0..<2000 {length += copy(bytes[length:], "$T/" if form == 0 else "$N:int," if form == 1 else "ready,")}
		length += copy(bytes[length:], "int" if form == 0 else ")" if form == 1 else "ready {}")
		f: Expression_Fixture
		if make_expression(t, string(bytes[:length]), &f) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 1 if form == 2 else 0)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
mixed_polymorphic_tokens_have_bounded_repeatable_recovery :: proc(t: ^testing.T) {
	words := [?]string{"$", "T", "N", "_", "typeid", "where", "/", "proc", "using", "int", "x", "0", "..", "->", "!", "{", "}", "(", ")", "[", "]", "=", ":", ",", ";", "+", "\n", "---", "case"}
	seed: u32 = 0x2ba9618c
	for _ in 0..<2048 {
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
