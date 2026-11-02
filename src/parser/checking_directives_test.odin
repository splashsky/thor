package parser

import "../syntax"
import "../diagnostic"
import "core:mem"
import "core:testing"

@(test)
checking_statements_retain_ordered_hash_name_and_attachment_roles :: proc(t: ^testing.T) {
	for text in ([?]string{"{#bounds_check x:=1}", "{#no_bounds_check x:int}", "{#type_assert return 1}", "{#no_type_assert defer x=1}", "{#bounds_check {}}", "{#bounds_check if ready {}}", "{#bounds_check when ready {}}", "{#bounds_check for {break}}", "{#bounds_check for x in xs {_=x}}", "{#bounds_check switch x {case:}}", "{#bounds_check switch x in y {case int:}}", "{#bounds_check x=1}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {
			testing.expect(t, !f.result.has_errors, text)
			testing.expect_value(t, f.result.region_count, 0)
			wrapper, _ := syntax.first_child(f.tree, f.result.expression)
			node, _ := syntax.node(f.tree, wrapper)
			testing.expect_value(t, node.kind, syntax.Kind.Checking_Statement)
			hash, _ := syntax.first_child(f.tree, wrapper)
			name, _ := syntax.next_sibling(f.tree, hash)
			target, _ := syntax.next_sibling(f.tree, name)
			testing.expect_value(t, expression_text(&f, hash), "#")
			identifier, _ := syntax.node(f.tree, name)
			testing.expect_value(t, identifier.kind, syntax.Kind.Name)
			testing.expect(t, target != 0)
			end, _ := syntax.next_sibling(f.tree, target)
			testing.expect_value(t, end, syntax.Node_ID(0))
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
checking_expression_operands_retain_full_binding_with_applicability_findings :: proc(t: ^testing.T) {
	for annotation in ([?]bool{false, true}) {
		f: Expression_Fixture
		if make_expression(t, "#bounds_check a + b * c", &f, type_context = annotation) {
			testing.expect(t, f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
			testing.expect_value(t, f.messages[0].code, "PAR122")
			root, _ := syntax.node(f.tree, f.result.expression)
			testing.expect_value(t, root.kind, syntax.Kind.Checking_Expression)
			hash, _ := syntax.first_child(f.tree, f.result.expression)
			name, _ := syntax.next_sibling(f.tree, hash)
			value, _ := syntax.next_sibling(f.tree, name)
			operand, _ := syntax.node(f.tree, value)
			testing.expect_value(t, operand.kind, syntax.Kind.Binary_Expression)
			testing.expect_value(t, expression_text(&f, value), "a + b * c")
		}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{"#no_bounds_check values[index()]", "(#type_assert\nvalue)", "f(#bounds_check x + y)", "#no_type_assert (value.(int))", "#bounds_check proc(){}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {
			testing.expect(t, f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 1 if text == "#bounds_check proc(){}" else 0)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
checking_duplicates_and_opposites_apply_only_to_the_same_attachment :: proc(t: ^testing.T) {
	Example :: struct {text, code: string}
	for example in ([?]Example{
		{"{#bounds_check #bounds_check {}}", "PAR123"},
		{"{#no_bounds_check #no_bounds_check {}}", "PAR123"},
		{"{#type_assert #type_assert return}", "PAR123"},
		{"{#no_type_assert #no_type_assert x=1}", "PAR123"},
		{"{#bounds_check #no_bounds_check {}}", "PAR124"},
		{"{#no_bounds_check #bounds_check {}}", "PAR124"},
		{"{#type_assert #no_type_assert {}}", "PAR124"},
		{"{#no_type_assert #type_assert {}}", "PAR124"},
		{"{#bounds_check @() #bounds_check x:=1}", "PAR123"},
	}) {
		f: Expression_Fixture
		if make_expression(t, example.text, &f, body_context = true) {
			testing.expect(t, f.result.has_errors)
			testing.expect_value(t, f.result.diagnostic_count, 1)
			testing.expect_value(t, f.messages[0].code, example.code)
		}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{"{#bounds_check #type_assert x:=1}", "{#no_bounds_check {#bounds_check {}}}", "{#no_type_assert if ready {#type_assert return}}", "{#bounds_check x:=1;#no_bounds_check y:=2}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {testing.expect(t, !f.result.has_errors, text)}
		destroy_expression_fixture(&f)
	}
}

@(test)
checking_repetition_and_conflict_diagnostics_identify_policy :: proc(t: ^testing.T) {
	cases := [?]struct {text, code, message: string}{
		{"{#bounds_check #bounds_check {}}", "PAR123", "Syntax Error: #bounds_check has been applied multiple times"},
		{"{#no_bounds_check #no_bounds_check {}}", "PAR123", "Syntax Error: #no_bounds_check has been applied multiple times"},
		{"{#type_assert #type_assert {}}", "PAR123", "Syntax Error: #type_assert has been applied multiple times"},
		{"{#no_type_assert #no_type_assert {}}", "PAR123", "Syntax Error: #no_type_assert has been applied multiple times"},
		{"{#bounds_check #no_bounds_check {}}", "PAR124", "Syntax Error: #bounds_check and #no_bounds_check cannot be applied together"},
		{"{#no_bounds_check #bounds_check {}}", "PAR124", "Syntax Error: #bounds_check and #no_bounds_check cannot be applied together"},
		{"{#type_assert #no_type_assert {}}", "PAR124", "Syntax Error: #type_assert and #no_type_assert cannot be applied together"},
		{"{#no_type_assert #type_assert {}}", "PAR124", "Syntax Error: #type_assert and #no_type_assert cannot be applied together"},
	}
	for item in cases {
		f: Expression_Fixture
		if make_expression(t, item.text, &f, body_context = true) {
			testing.expect_value(t, f.result.diagnostic_count, 1)
			if f.result.diagnostic_count == 1 {
				testing.expect_value(t, f.messages[0].code, item.code)
				testing.expect_value(t, f.messages[0].message, item.message)
				testing.expect_value(t, f.messages[0].primary.start, u64(2))
				testing.expect_value(t, f.messages[0].primary.end, u64(2))
			}
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
checking_applicability_keeps_constant_empty_branch_and_value_findings :: proc(t: ^testing.T) {
	for text in ([?]string{"{#bounds_check X::1}", "{#no_bounds_check X:int:1}", "{#type_assert using X::1}", "{#bounds_check call()}", "{#type_assert break}", "{#bounds_check #assert(true)}", "{#bounds_check;}", "{#bounds_check\nx:=1}", "{#bounds_check}", "{when false {#bounds_check X::1}}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {
			testing.expect(t, f.result.has_errors, text)
			testing.expect_value(t, f.result.region_count, 0)
			testing.expect_value(t, f.messages[0].code, "PAR122")
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
checking_wrappers_preserve_attribute_label_foreign_and_defer_constraints :: proc(t: ^testing.T) {
	for text in ([?]string{"{#bounds_check outer: for {break outer}}", "{@() #bounds_check x:=1}", "{#bounds_check @() x:=1}", "{#bounds_check using x:int}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {testing.expect(t, !f.result.has_errors, text)}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{"{defer #bounds_check return}", "{defer #type_assert defer {}}", "{@() #bounds_check return}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, body_context = true) {
			testing.expect(t, f.result.has_errors)
			testing.expect_value(t, f.messages[0].code, "PAR108" if text[1] == '@' else "PAR051")
		}
		destroy_expression_fixture(&f)
	}
	for scope in ([?]Foreign_Body_Scope{.File, .Procedure}) {
		for text in ([?]string{"{#bounds_check @() x:int}", "{@() #type_assert x:int}", "{#bounds_check #assert(true)}", "{when false {#bounds_check if ready {}}}"}) {
			f: Expression_Fixture
			if make_expression(t, text, &f, foreign_body = true, foreign_scope = scope) {
				expected := text == "{#bounds_check #assert(true)}" || (scope == .File && text == "{when false {#bounds_check if ready {}}}")
				testing.expect_value(t, f.result.has_errors, expected)
				testing.expect_value(t, f.result.region_count, 0)
			}
			destroy_expression_fixture(&f)
		}
	}
}

@(test)
checking_handoffs_keep_prior_errors_and_nested_body_obligations :: proc(t: ^testing.T) {
	for inherited in ([?]bool{false, true}) {
		for text in ([?]string{"{#bounds_check #opaque_operand()}", "#bounds_check #opaque_operand", "{#bounds_check #bounds_check x:=#opaque_operand}"}) {
			f: Expression_Fixture
			if make_expression(t, text, &f, body_context = text[0] == '{', upstream_has_errors = inherited) {
				testing.expect_value(t, f.result.expression, syntax.Node_ID(0))
				testing.expect_value(t, f.result.region_count, 1)
				testing.expect_value(t, f.result.diagnostic_count, 0)
				testing.expect_value(t, f.result.has_errors, inherited)
			}
			destroy_expression_fixture(&f)
		}
	}
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if make_expression(t, "{#bounds_check f:=proc() #no_bounds_check {#type_assert return}}", &f, body_context = true) {
		testing.expect(t, !f.result.has_errors)
		testing.expect_value(t, f.result.region_count, 1)
	}
}

@(test)
checking_findings_preserve_atomic_buffers_and_reusable_context :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "{#bounds_check #bounds_check x:=1}", &f, body_context = true, upstream_has_errors = true) {return}
	nodes := make([]syntax.Node, f.result.node_count)
	defer delete(nodes)
	sentinel := syntax.Node{kind = .Invalid, span = {77, 1, 2}}
	for &node in nodes {node = sentinel}
	messages: [1]diagnostic.Message
	messages[0].code = "sentinel"
	previous := context.allocator
	context.allocator = mem.panic_allocator()
	a, short_nodes := parse_body(f.snapshot, f.tokens, f.range, f.workspace, true, nodes[:len(nodes)-1], messages[:])
	b, short_messages := parse_body(f.snapshot, f.tokens, f.range, f.workspace, true, nodes, nil)
	context.allocator = previous
	testing.expect_value(t, short_nodes, Expression_Error.Insufficient_Buffers)
	testing.expect_value(t, short_messages, Expression_Error.Insufficient_Buffers)
	testing.expect_value(t, a, b)
	for node in nodes {testing.expect_value(t, node, sentinel)}
	testing.expect_value(t, messages[0].code, "sentinel")
	for _ in 0..<3 {
		_, other := measure_type(f.snapshot, f.tokens, f.range, f.workspace, false)
		testing.expect_value(t, other, Expression_Error.None)
		parsed, error := parse_body(f.snapshot, f.tokens, f.range, f.workspace, true, nodes, messages[:])
		testing.expect_value(t, error, Expression_Error.None)
		testing.expect_value(t, parsed, a)
		testing.expect_value(t, messages[0].code, "PAR123")
		for node, i in nodes {testing.expect_value(t, node, f.nodes[i])}
	}
}

@(test)
deep_and_generated_checking_wrappers_publish_bounded_iterative_storage :: proc(t: ^testing.T) {
	bytes := make([]u8, 80000)
	defer delete(bytes)
	for scopes in ([?]bool{false, true}) {
		count := copy(bytes, "{")
		for _ in 0..<2000 {count += copy(bytes[count:], "#bounds_check {" if scopes else "#bounds_check ")}
		if scopes {for _ in 0..<2000 {bytes[count] = '}';count += 1}} else {count += copy(bytes[count:], "{}")}
		bytes[count] = '}';count += 1
		f: Expression_Fixture
		if make_expression(t, string(bytes[:count]), &f, body_context = true) {
			testing.expect_value(t, f.result.has_errors, !scopes)
			testing.expect_value(t, f.result.diagnostic_count, 0 if scopes else 1999)
		}
		destroy_expression_fixture(&f)
	}
	words := [?]string{"#bounds_check", "#no_bounds_check", "#type_assert", "#no_type_assert", "#assert", "#opaque_operand", "x", "1", "proc", "if", "return", "defer", "(", ")", "[", "]", "{", "}", ",", ";", ":", "=", "+", "\n"}
	seed: u32 = 0x1873abc9
	for index in 0..<1024 {
		count := copy(bytes, "{#bounds_check " if index%2 == 0 else "#type_assert ")
		for _ in 0..<36 {
			seed = seed ~ (seed << 13);seed = seed ~ (seed >> 17);seed = seed ~ (seed << 5)
			count += copy(bytes[count:], words[int(seed % u32(len(words)))])
			bytes[count] = ' ';count += 1
		}
		f: Expression_Fixture
		_ = make_expression(t, string(bytes[:count]), &f, body_context = index%2 == 0)
		destroy_expression_fixture(&f)
	}
}
