package semantic

import "../syntax"
import "core:testing"

// Reference: m3generics_group_pointer_result and its wrapped form.
@(test)
retained_generic_group_deduces_pointer_result :: proc(t: ^testing.T) {
	for variant in 0..<3 {retained_generic_group_prefix_result_test(t, variant)}
}

@(private="package")
retained_generic_group_prefix_result_test :: proc(t: ^testing.T, variant: int) {
	text := "f::proc(x:$T)->(^T){}\nf(1)"
	if variant == 1 {text = "f::proc(x:$T)->([]T){}\nf(1)"}
	if variant == 2 {text = "f::proc(x:$T)->([^]T){}\nf(1)"}
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
		{kind = .Colon, span = {1, 2, 3}}, {kind = .Kw_Proc, span = {1, 3, 7}},
		{kind = .Open_Paren, span = {1, 7, 8}}, {kind = .Identifier, span = {1, 8, 9}},
		{kind = .Colon, span = {1, 9, 10}}, {kind = .Dollar, span = {1, 10, 11}},
		{kind = .Identifier, span = {1, 11, 12}}, {kind = .Close_Paren, span = {1, 12, 13}},
		{kind = .Arrow, span = {1, 13, 15}}, {kind = .Open_Paren, span = {1, 15, 16}},
		{kind = .Pointer, span = {1, 16, 17}}, {kind = .Identifier, span = {1, 17, 18}},
		{kind = .Close_Paren, span = {1, 18, 19}}, {kind = .Open_Brace, span = {1, 19, 20}},
		{kind = .Close_Brace, span = {1, 20, 21}}, {kind = .Identifier, span = {1, 22, 23}},
		{kind = .Open_Paren, span = {1, 23, 24}}, {kind = .Integer, span = {1, 24, 25}},
		{kind = .Close_Paren, span = {1, 25, 26}}, {kind = .EOF, span = {1, 26, 26}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 26}, {0, 22}}, {.Value_Declaration, 1, {1, 0, 21}, {0, 17}},
		{.Name, 2, {1, 0, 1}, {0, 1}}, {.Value_Region, 2, {1, 3, 21}, {3, 17}},
		{.Expression_List, 4, {1, 3, 21}, {3, 17}}, {.Procedure_Expression, 5, {1, 3, 21}, {3, 17}},
		{.Procedure_Type, 6, {1, 3, 19}, {3, 15}}, {.Operator, 7, {1, 3, 7}, {3, 4}},
		{.Parameter_List, 7, {1, 7, 13}, {4, 10}}, {.Parameter_Declaration, 9, {1, 8, 12}, {5, 9}},
		{.Name_List, 10, {1, 8, 9}, {5, 6}}, {.Name, 11, {1, 8, 9}, {5, 6}},
		{.Operator, 10, {1, 9, 10}, {6, 7}}, {.Polymorphic_Type, 10, {1, 10, 12}, {7, 9}},
		{.Operator, 14, {1, 10, 11}, {7, 8}}, {.Name, 14, {1, 11, 12}, {8, 9}},
		{.Operator, 7, {1, 13, 15}, {10, 11}}, {.Result_List, 7, {1, 15, 19}, {11, 15}},
		{.Parenthesized_Expression, 18, {1, 15, 19}, {11, 15}}, {.Pointer_Type, 19, {1, 16, 18}, {12, 14}},
		{.Operator, 20, {1, 16, 17}, {12, 13}}, {.Identifier_Expression, 20, {1, 17, 18}, {13, 14}},
		{.Region, 6, {1, 19, 21}, {15, 17}}, {.Block_Statement, 23, {1, 19, 21}, {15, 17}},
		{.Call_Expression, 1, {1, 22, 26}, {17, 21}}, {.Identifier_Expression, 25, {1, 22, 23}, {17, 18}},
		{.Argument_List, 25, {1, 23, 26}, {18, 21}}, {.Literal_Expression, 27, {1, 24, 25}, {19, 20}},
	}
	prefix_tokens: [24]syntax.Token
	prefix_nodes: [29]syntax.Node
	selected_tokens, selected_nodes := tokens[:], nodes[:]
	node_shift := 0
	if variant != 0 {
		delta := variant
		node_shift = 1 if variant == 2 else 0
		for token, i in tokens {
			if i < 12 {prefix_tokens[i] = token; continue}
			if i == 12 {
				prefix_tokens[i] = {kind = .Open_Bracket, span = {1, 16, 17}}
				if variant == 2 {prefix_tokens[i + 1] = {kind = .Pointer, span = {1, 17, 18}}}
				prefix_tokens[i + delta] = {kind = .Close_Bracket, span = {1, 16 + u64(delta), 17 + u64(delta)}}
				continue
			}
			shifted := token
			shifted.span.start += u64(delta)
			shifted.span.end += u64(delta)
			prefix_tokens[i + delta] = shifted
		}
		for node, i in nodes {
			shifted := node
			if shifted.span.start >= 17 {shifted.span.start += u64(delta)}
			if shifted.span.end > 16 {shifted.span.end += u64(delta)}
			if shifted.tokens.start >= 13 {shifted.tokens.start += syntax.Token_Index(delta)}
			if shifted.tokens.end > 12 {shifted.tokens.end += syntax.Token_Index(delta)}
			if shifted.parent > 20 {shifted.parent += syntax.Node_ID(node_shift)}
			at := i if i <= 20 else i + node_shift
			prefix_nodes[at] = shifted
		}
		prefix_nodes[19].kind = .Slice_Type if variant == 1 else .Multi_Pointer_Type
		prefix_nodes[20].kind = .Type_Parameters
		if variant == 2 {prefix_nodes[21] = {.Operator, 21, {1, 17, 18}, {13, 14}}}
		selected_tokens, selected_nodes = prefix_tokens[:len(tokens) + delta], prefix_nodes[:len(nodes) + node_shift]
	}
	fixture, ok := retained_generic_syntax_test_open(t, text, selected_tokens, selected_nodes)
	if !ok {return}
	defer retained_generic_syntax_test_close(&fixture)
	file, _ := artifact_scope(fixture.artifact, fixture.scope, .File)
	owner, _ := artifact_symbol(fixture.artifact, "f", fixture.scope, .Procedure, 0, false, {1, 0, 1})
	testing.expect_value(t, retained_register_declaration(fixture.checker, file, {owner, 1, 2, 0}), Error.None)
	files := [?]Retained_Declaration_File{{file = 1, scope = file, snapshot = fixture.snapshot, tree = fixture.tree}}
	input := retained_generic_syntax_test_input(fixture)
	input.scope, input.node, input.declaration_files = file, 2, files[:]
	input.number_reader = {user_data = &text, decode = retained_conditional_test_number}
	template, known, error := retained_generic_group_template(input, owner)
	testing.expect_value(t, error, Error.None)
	if !testing.expect(t, known) {return}
	printed, print_error := retained_generic_group_template_text(input, template, context.allocator)
	testing.expect_value(t, print_error, Error.None)
	expected := "proc(x: $T) -> (: ^T)"
	if variant == 1 {expected = "proc(x: $T) -> (: []T)"}
	if variant == 2 {expected = "proc(x: $T) -> (: [^]T)"}
	testing.expect_value(t, printed, expected)
	delete(printed, context.allocator)
	if variant == 1 {
		template.result_parentheses = 0
		template.result_prefix_count = 2
		template.result_prefixes[1], template.result_prefix_parentheses[1] = .Pointer_Type, 1
		printed, print_error = retained_generic_group_template_text(input, template, context.allocator)
		testing.expect_value(t, print_error, Error.None)
		testing.expect_value(t, printed, "proc(x: $T) -> [](^T)")
		delete(printed, context.allocator)
	}
	input.node = syntax.Node_ID(25 + node_shift)
	instance := ""
	matched, _, trial_error := retained_generic_group_trial_template(input, owner, syntax.Node_ID(26 + node_shift), syntax.Node_ID(27 + node_shift), &instance, context.allocator)
	testing.expect_value(t, trial_error, Error.None)
	testing.expect(t, matched)
	expected = "proc(int) -> ^int"
	if variant == 1 {expected = "proc(int) -> []int"}
	if variant == 2 {expected = "proc(int) -> [^]int"}
	if matched {testing.expect_value(t, instance, expected); delete(instance, context.allocator)}
	boolean, _ := retained_typed_basic(fixture.artifact, .Bool)
	parameters, _ := artifact_scope(fixture.artifact, file, .Block)
	results, _ := artifact_scope(fixture.artifact, file, .Block)
	testing.expect_value(t, retained_proc_add(fixture.artifact, parameters, results, false, "x", boolean, {}), Error.None)
	testing.expect_value(t, retained_proc_add(fixture.artifact, parameters, results, true, "", boolean, {}), Error.None)
	concrete_type, _ := retained_proc_type(fixture.artifact, parameters, results, "contextless")
	concrete, _ := artifact_symbol(fixture.artifact, "concrete", fixture.scope, .Procedure, concrete_type, false, {})
	testing.expect_value(t, retained_register_resolved_entity(fixture.checker, concrete, .Value), Error.None)
	group_symbol, _ := artifact_symbol(fixture.artifact, "group", fixture.scope, .Constant, 0, false, {})
	input.retention_owner = group_symbol
	members := [?]Symbol_ID{owner, concrete}
	group, group_error := retained_generic_group_declare(input, members[:])
	if !testing.expect_value(t, group_error, Error.None) {return}
	input.retention_owner = 0
	report: Uncovered_Report
	selected, selection_error := retained_generic_group_select(input, group, syntax.Node_ID(26 + node_shift), syntax.Node_ID(27 + node_shift), &report)
	testing.expect_value(t, selection_error, Error.None)
	testing.expect_value(t, selected.symbol, owner)
}
