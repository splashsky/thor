package parser

import "../syntax"
import "../diagnostic"
import "core:testing"

@(test)
procedure_suffix_tags_retain_order_names_constraints_and_independent_bodies :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "proc(x:$T)->T where T==int #bounds_check #type_assert {return x}", &f) {return}
	testing.expect(t, !f.result.has_errors)
	testing.expect_value(t, f.result.region_count, 1)
	signature, _ := syntax.first_child(f.tree, f.result.expression)
	body, _ := syntax.next_sibling(f.tree, signature)
	testing.expect_value(t, expression_text(&f, body), "{return x}")
	child, _ := syntax.first_child(f.tree, signature)
	kinds := [?]syntax.Kind{.Operator, .Parameter_List, .Operator, .Result_List, .Where_Clause, .Procedure_Tag_List}
	texts := [?]string{"proc", "(x:$T)", "->", "T", "where T==int", "#bounds_check #type_assert"}
	for i in 0..<len(kinds) {
		node, _ := syntax.node(f.tree, child)
		testing.expect_value(t, node.kind, kinds[i])
		testing.expect_value(t, expression_text(&f, child), texts[i])
		if node.kind == .Procedure_Tag_List {
			tag, _ := syntax.first_child(f.tree, child)
			for name in ([?]string{"bounds_check", "type_assert"}) {
				tag_node, _ := syntax.node(f.tree, tag)
				testing.expect_value(t, tag_node.kind, syntax.Kind.Procedure_Tag)
				hash, _ := syntax.first_child(f.tree, tag)
				identifier, _ := syntax.next_sibling(f.tree, hash)
				end, _ := syntax.next_sibling(f.tree, identifier)
				testing.expect_value(t, expression_text(&f, hash), "#")
				testing.expect_value(t, expression_text(&f, identifier), name)
				testing.expect_value(t, end, syntax.Node_ID(0))
				tag, _ = syntax.next_sibling(f.tree, tag)
			}
			testing.expect_value(t, tag, syntax.Node_ID(0))
		}
		child, _ = syntax.next_sibling(f.tree, child)
	}
	testing.expect_value(t, child, syntax.Node_ID(0))
}

@(test)
suffix_tag_families_keep_optional_result_and_checking_policy_semantic :: proc(t: ^testing.T) {
	for text in ([?]string{
		"proc()->(int,bool) #optional_ok {return 1,true}",
		"proc()->(int,Error) #optional_allocator_error {}",
		"proc()->int #optional_ok {}", "proc()->(int,int) #optional_ok {}",
		"proc()->(int,bool) #optional_ok #optional_allocator_error {}",
		"proc(x:$T)->T #optional_ok {return missing}",
		"proc() #bounds_check #type_assert {}", "proc() #no_bounds_check #no_type_assert {}",
		"proc() #bounds_check ---", "proc() #bounds_check\n{}",
		"(proc()\n#bounds_check {})", "(proc() #bounds_check\n#type_assert {})",
		"proc(x:$T)->T where (T==int\n) #bounds_check {return x}",
	}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {
			testing.expect(t, !f.result.has_errors, text)
			testing.expect_value(t, f.result.region_count, 0 if text == "proc() #bounds_check ---" else 1)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
single_result_type_constructors_stop_before_procedure_suffix_tags :: proc(t: ^testing.T) {
	for text in ([?]string{
		"proc()->^int #bounds_check {}", "proc()->[]int #bounds_check {}",
		"proc()->[2]^int #bounds_check {}", "proc()->map[string][]int #bounds_check {}",
		"proc()->matrix[2,3]f32 #bounds_check {}", "proc()->$T/[]int #bounds_check {}",
		"proc()->distinct int #bounds_check {}", "proc()->pkg.Result(int) #bounds_check {}",
		"proc()->struct #packed{x:u8} #bounds_check {}",
	}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {
			testing.expect(t, !f.result.has_errors, text)
			testing.expect_value(t, f.result.region_count, 1)
			tags := 0
			for node in f.nodes[:f.result.node_count] {if node.kind == .Procedure_Tag {tags += 1}}
			testing.expect_value(t, tags, 1)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
procedure_tag_findings_identify_names_repetitions_conflicts_and_type_context :: proc(t: ^testing.T) {
	Example :: struct {text, code: string}
	for example in ([?]Example{
		{"proc() # {}", "PAR093"}, {"proc() #42 {}", "PAR093"},
		{"proc() #unknown {}", "PAR094"}, {"proc() #require_results {}", "PAR097"},
		{"proc() #bounds_check #bounds_check {}", "PAR095"},
		{"proc() #optional_ok #optional_ok {}", "PAR095"},
		{"proc() #bounds_check #no_bounds_check {}", "PAR096"},
		{"proc() #type_assert #no_type_assert {}", "PAR096"},
		{"proc() #bounds_check", "PAR098"}, {"proc() #bounds_check(1) {}", "PAR098"},
	}) {
		f: Expression_Fixture
		if make_expression(t, example.text, &f) {
			testing.expect(t, f.result.has_errors, example.text)
			testing.expect_value(t, f.messages[0].code, example.code)
			testing.expect_value(t, f.messages[0].severity, diagnostic.Severity.Error)
		}
		destroy_expression_fixture(&f)
	}
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if make_expression(t, "proc() #bounds_check", &f, type_context = true) {
		testing.expect(t, f.result.has_errors)
		testing.expect_value(t, f.messages[0].code, "PAR098")
		testing.expect_value(t, f.result.region_count, 0)
	}
}

@(test)
procedure_tag_boundaries_keep_newline_and_constraint_context_local :: proc(t: ^testing.T) {
	for text in ([?]string{
		"proc()\n#bounds_check {}", "proc() #bounds_check\n#type_assert {}",
		"proc(x:$T)->T where T==int\n#bounds_check {return x}",
		"(proc(x:$T)->T where T==int\n#bounds_check {return x})",
		"proc(x:$T)->T #bounds_check where T==int {return x}",
	}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {testing.expect(t, f.result.has_errors || f.result.expression == 0, text)}
		destroy_expression_fixture(&f)
	}
}

@(test)
tagged_opaque_productions_preserve_whole_selection_and_prior_errors :: proc(t: ^testing.T) {
	for text in ([?]string{
		"proc(x:int=#opaque_operand) #bounds_check {}", "proc(#no_alias p:#soa #opaque_operand []T) #bounds_check {}",
		"proc(x:$T)->T where #opaque_operand(T) #bounds_check {return x}",
		"proc()->#soa #opaque_operand []T #bounds_check {}", "f(proc() #bounds_check {}, #opaque_operand)",
		"proc() #bounds_check #bounds_check {} + #opaque_operand",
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
procedure_tag_publication_is_atomic_and_independent_of_workspace_reuse :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "proc() #bounds_check #bounds_check {}", &f) {return}
	nodes := make([]syntax.Node, f.result.node_count)
	defer delete(nodes)
	nodes[0].kind = .Invalid
	messages: [1]diagnostic.Message
	messages[0].code = "sentinel"
	for short_nodes in ([?]bool{true,false}) {
		result, error := parse_expression(f.snapshot, f.tokens, f.range, f.workspace, false, false, nodes[:len(nodes)-1] if short_nodes else nodes, messages[:] if short_nodes else messages[:0])
		testing.expect_value(t, error, Expression_Error.Insufficient_Buffers)
		testing.expect_value(t, result.diagnostic_count, 1)
		testing.expect_value(t, result.node_count, f.result.node_count)
		testing.expect(t, result.has_errors)
		testing.expect_value(t, nodes[0].kind, syntax.Kind.Invalid)
		testing.expect_value(t, messages[0].code, "sentinel")
	}
	_, reuse := measure_type(f.snapshot, f.tokens, {1,2}, f.workspace, false)
	testing.expect_value(t, reuse, Expression_Error.None)
	destroy_expression_workspace(&f.workspace)
	root, _ := syntax.node(f.tree, f.result.expression)
	testing.expect_value(t, root.kind, syntax.Kind.Procedure_Expression)
	testing.expect_value(t, f.messages[0].code, "PAR095")
}

@(test)
deep_procedure_defaults_and_repeated_tags_use_bounded_explicit_scratch :: proc(t: ^testing.T) {
	bytes := make([]u8, 100000)
	defer delete(bytes)
	for form in 0..<2 {
		length := copy(bytes, "proc() " if form == 0 else "")
		for _ in 0..<2000 {length += copy(bytes[length:], "#bounds_check " if form == 0 else "proc(p:=")}
		length += copy(bytes[length:], "{}" if form == 0 else "0")
		if form == 1 {for _ in 0..<2000 {length += copy(bytes[length:], ") #type_assert {}")}}
		f: Expression_Fixture
		if make_expression(t, string(bytes[:length]), &f) {
			testing.expect_value(t, f.result.has_errors, form == 0)
			testing.expect_value(t, f.result.diagnostic_count, 1999 if form == 0 else 0)
			testing.expect_value(t, f.result.region_count, 1 if form == 0 else 2000)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
mixed_procedure_tag_tokens_recover_deterministically_in_both_entry_contexts :: proc(t: ^testing.T) {
	words := [?]string{"#", "bounds_check", "no_bounds_check", "type_assert", "no_type_assert", "optional_ok", "optional_allocator_error", "require_results", "unknown", "proc", "where", "$", "T", "x", "int", "2", "(", ")", "{", "}", "[", "]", ":", ",", ";", "->", "---", "+", "\n", "case"}
	seed: u32 = 0x2a19be71
	for _ in 0..<2048 {
		bytes: [2048]u8
		length := copy(bytes[:], "proc() #")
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
