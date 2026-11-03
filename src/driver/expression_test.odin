package driver

import "../source"
import "../lexer"
import "../parser"
import "../syntax"
import "../literal"
import "../diagnostic"
import "core:testing"

@(private="package")
Expression_Pipeline :: struct {
	snapshot: source.Snapshot,
	workspace: parser.Expression_Workspace,
	tree: syntax.Tree,
	raw: [128]lexer.Token,
	tokens: [128]parser.Input_Token,
	nodes: [128]syntax.Node,
	result: parser.Expression_Result,
}

@(private="package")
destroy_expression_pipeline :: proc(p: ^Expression_Pipeline) {
	syntax.destroy_tree(&p.tree)
	parser.destroy_expression_workspace(&p.workspace)
	source.destroy_snapshot(&p.snapshot)
}

@(private="package", require_results)
expression_pipeline :: proc(t: ^testing.T, text: string, p: ^Expression_Pipeline) -> bool {
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return false}
	p.snapshot = snapshot
	messages: [128]diagnostic.Message
	lexical, lexical_error := lexer.scan(snapshot, p.raw[:], messages[:])
	if !testing.expect_value(t, lexical_error, lexer.Error.None) {return false}
	input, input_error := parser.normalize_input(snapshot, p.raw[:lexical.token_count], p.tokens[:], messages[:])
	if !testing.expect_value(t, input_error, parser.Input_Error.None) {return false}
	end := input.token_count - 1
	if end > 0 && p.tokens[end - 1].synthetic {end -= 1}
	workspace, workspace_error := parser.create_expression_workspace(max(1, end), context.allocator)
	if !testing.expect_value(t, workspace_error, parser.Expression_Error.None) {return false}
	p.workspace = workspace
	result, parse_error := parser.parse_expression(snapshot, p.tokens[:input.token_count], {0, syntax.Token_Index(end)}, workspace, lexical.has_errors || input.has_errors, false, p.nodes[:], messages[:])
	if !testing.expect_value(t, parse_error, parser.Expression_Error.None) {return false}
	p.result = result
	tree, tree_error := syntax.create_tree(snapshot, p.tokens[:input.token_count], p.nodes[:result.node_count], context.allocator)
	p.tree = tree
	return testing.expect_value(t, tree_error, syntax.Error.None)
}

@(test)
exact_literal_digits_use_caller_storage_and_keep_raw_provenance :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "combine(0x20 /* gap */ + 1.25e-3)", &p) {return}
	testing.expect(t, !p.result.has_errors)
	testing.expect_value(t, p.result.region_count, 0)
	storage: [2][64]u8
	values: [2]literal.Number
	spans: [2]source.Span
	count := 0
	for node in p.nodes[:p.result.node_count] {
		if node.kind != .Literal_Expression {continue}
		token, token_error := syntax.token(p.tree, node.tokens.start)
		if !testing.expect_value(t, token_error, syntax.Error.None) {return}
		raw := p.raw[int(token.origin)]
		testing.expect_value(t, raw.span, node.span)
		testing.expect_value(t, raw.kind, token.kind)
		if !testing.expect(t, count < len(values)) {return}
		decoded, error := literal.decode_number(p.snapshot, raw, storage[count][:])
		if !testing.expect_value(t, error, literal.Error.None) {return}
		testing.expect(t, !decoded.has_errors)
		values[count] = decoded.number
		spans[count] = raw.span
		count += 1
	}
	destroy_expression_pipeline(&p)
	if !testing.expect_value(t, count, 2) {return}
	testing.expect_value(t, values[0].base, u8(16))
	testing.expect_value(t, values[0].digits[0], u8(2))
	testing.expect_value(t, values[0].digits[1], u8(0))
	testing.expect_value(t, values[1].fraction_digits, u64(2))
	testing.expect(t, values[1].exponent_negative)
	testing.expect_value(t, values[1].exponent_digits[0], u8(3))
	testing.expect_value(t, spans[0], source.Span{1, 8, 12})
	testing.expect(t, spans[1].start > spans[0].end)
}

@(test)
decoded_text_lives_in_caller_memory_after_syntax_and_source_release :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "\"a\\x00b\"", &p) {return}
	testing.expect(t, !p.result.has_errors)
	node, _ := syntax.node(p.tree, p.result.expression)
	token, _ := syntax.token(p.tree, node.tokens.start)
	storage: [8]u8
	decoded, error := literal.decode_text(p.snapshot, p.raw[int(token.origin)], storage[:])
	testing.expect_value(t, error, literal.Error.None)
	testing.expect(t, !decoded.has_errors)
	destroy_expression_pipeline(&p)
	testing.expect_value(t, decoded.byte_count, 3)
	testing.expect_value(t, string(storage[:decoded.byte_count]), "a\x00b")
}

@(test)
literal_value_errors_prevent_success_after_expression_grammar_succeeds :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "0b2", &p) {return}
	testing.expect(t, !p.result.has_errors)
	testing.expect_value(t, p.result.region_count, 0)
	node, _ := syntax.node(p.tree, p.result.expression)
	token, _ := syntax.token(p.tree, node.tokens.start)
	value, error := literal.measure_number(p.snapshot, p.raw[int(token.origin)])
	testing.expect_value(t, error, literal.Error.None)
	testing.expect(t, value.has_errors)
	testing.expect_value(t, value.diagnostic.code, "LIT001")
	testing.expect_value(t, value.diagnostic.primary.start, node.span.start)
	testing.expect_value(t, value.diagnostic.primary.end, node.span.start)
}

@(test)
procedure_conventions_and_defaults_decode_through_authentic_raw_origins :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "proc \"c\\x64ecl\" (x: int = 0x20) -> int {return x}", &p) {return}
	testing.expect(t, !p.result.has_errors)
	testing.expect_value(t, p.result.region_count, 1)
	text: [16]u8
	digits: [16]u8
	number: literal.Number
	text_count, number_count := 0, 0
	for node in p.nodes[:p.result.node_count] {
		if node.kind != .Calling_Convention && node.kind != .Literal_Expression {continue}
		token, _ := syntax.token(p.tree, node.tokens.start)
		raw := p.raw[int(token.origin)]
		testing.expect_value(t, raw.span, node.span)
		if node.kind == .Calling_Convention {
			decoded, error := literal.decode_text(p.snapshot, raw, text[:])
			testing.expect_value(t, error, literal.Error.None)
			testing.expect(t, !decoded.has_errors)
			text_count = decoded.byte_count
		} else {
			decoded, error := literal.decode_number(p.snapshot, raw, digits[:])
			testing.expect_value(t, error, literal.Error.None)
			testing.expect(t, !decoded.has_errors)
			number = decoded.number
			number_count += 1
		}
	}
	destroy_expression_pipeline(&p)
	testing.expect_value(t, string(text[:text_count]), "cdecl")
	testing.expect_value(t, number_count, 1)
	testing.expect_value(t, number.base, u8(16))
	testing.expect_value(t, len(number.digits), 2)
	testing.expect_value(t, number.digits[0], u8(2))
	testing.expect_value(t, number.digits[1], u8(0))
}

@(test)
procedure_body_regions_prevent_signature_success_from_authorizing_compilation :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "proc() -> int {return 0b2 + }", &p) {return}
	testing.expect(t, !p.result.has_errors)
	testing.expect_value(t, p.result.region_count, 1)
	testing.expect(t, p.result.expression != 0)
	root, _ := syntax.node(p.tree, p.result.expression)
	testing.expect_value(t, root.kind, syntax.Kind.Procedure_Expression)
	signature, _ := syntax.first_child(p.tree, p.result.expression)
	body, _ := syntax.next_sibling(p.tree, signature)
	node, _ := syntax.node(p.tree, body)
	testing.expect_value(t, node.kind, syntax.Kind.Region)
	child, _ := syntax.first_child(p.tree, body)
	testing.expect_value(t, child, syntax.Node_ID(0))
}

@(test)
procedure_expression_parts_keep_body_and_marker_distinct :: proc(t: ^testing.T) {
	cases := [?]struct {text: string, valid, bodyless: bool}{
		{"proc() {}", true, false},
		{"proc(x: int) -> int {return x}", true, false},
		{"proc() ---", true, true},
		{"proc(x: int) #bounds_check ---", true, true},
		{"proc()", false, false},
		{"(proc() {})", false, false},
	}
	for item in cases {
		p: Expression_Pipeline
		if !expression_pipeline(t, item.text, &p) {destroy_expression_pipeline(&p); continue}
		state := Check_State{text = item.text}
		proc_type, body, bodyless, ok := body_proc_parts(&state, p.nodes[:p.result.node_count], p.result.expression)
		testing.expect_value(t, ok, item.valid)
		if ok {
			testing.expect(t, proc_type != 0)
			testing.expect_value(t, bodyless, item.bodyless)
			testing.expect_value(t, body == 0, item.bodyless)
		}
		destroy_expression_pipeline(&p)
	}
}

@(test)
body_grammar_consumes_a_procedure_region_into_a_distinct_owned_tree :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "proc() -> int {value := 0x20; defer observe(value); return value}", &p) {return}
	signature, _ := syntax.first_child(p.tree, p.result.expression)
	region, _ := syntax.next_sibling(p.tree, signature)
	region_node, _ := syntax.node(p.tree, region)
	tokens_count := 0
	for i in 0..<len(p.tokens) {
		if p.tokens[i].kind == .EOF {tokens_count = i + 1; break}
	}
	nodes: [128]syntax.Node
	messages: [16]diagnostic.Message
	result, error := parser.parse_body(p.snapshot, p.tokens[:tokens_count], region_node.tokens, p.workspace, p.result.has_errors, nodes[:], messages[:])
	if !testing.expect_value(t, error, parser.Expression_Error.None) {return}
	testing.expect(t, !result.has_errors)
	testing.expect_value(t, result.region_count, 0)
	tree, tree_error := syntax.create_tree(p.snapshot, p.tokens[:tokens_count], nodes[:result.node_count], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	root, _ := syntax.node(tree, result.body)
	testing.expect_value(t, root.kind, syntax.Kind.Block_Statement)
	testing.expect_value(t, root.span, region_node.span)
	storage: [8]u8
	value: literal.Number
	for node in nodes[:result.node_count] {
		if node.kind != .Literal_Expression {continue}
		token, _ := syntax.token(tree, node.tokens.start)
		raw := p.raw[int(token.origin)]
		testing.expect_value(t, raw.span, node.span)
		decoded, value_error := literal.decode_number(p.snapshot, raw, storage[:])
		testing.expect_value(t, value_error, literal.Error.None)
		testing.expect(t, !decoded.has_errors)
		value = decoded.number
	}
	syntax.destroy_tree(&tree)
	destroy_expression_pipeline(&p)
	testing.expect_value(t, value.base, u8(16))
	testing.expect_value(t, value.digits[0], u8(2))
	testing.expect_value(t, value.digits[1], u8(0))
	testing.expect_value(t, p.result.region_count, 1)
}

@(test)
body_grammar_carries_nested_procedure_obligations_forward :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "proc() {nested :: proc() {return 0b2 + }; nested()}", &p) {return}
	signature, _ := syntax.first_child(p.tree, p.result.expression)
	region, _ := syntax.next_sibling(p.tree, signature)
	region_node, _ := syntax.node(p.tree, region)
	tokens_count := 0
	for i in 0..<len(p.tokens) {if p.tokens[i].kind == .EOF {tokens_count = i + 1; break}}
	nodes: [128]syntax.Node
	messages: [16]diagnostic.Message
	result, error := parser.parse_body(p.snapshot, p.tokens[:tokens_count], region_node.tokens, p.workspace, p.result.has_errors, nodes[:], messages[:])
	testing.expect_value(t, error, parser.Expression_Error.None)
	testing.expect(t, !result.has_errors)
	testing.expect_value(t, result.region_count, 1)
	testing.expect(t, result.body != 0)
	count := 0
	for node in nodes[:result.node_count] {if node.kind == .Region {count += 1}}
	testing.expect_value(t, count, result.region_count)
}

@(test)
conditional_literals_keep_raw_origins_and_caller_owned_digits_across_artifacts :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "proc(){if value:=0x20; value>0 {first:=1} else {second:=2}}", &p) {return}
	signature, _ := syntax.first_child(p.tree, p.result.expression)
	region, _ := syntax.next_sibling(p.tree, signature)
	selected, _ := syntax.node(p.tree, region)
	file, _ := syntax.node(p.tree, 1)
	nodes: [128]syntax.Node
	messages: [16]diagnostic.Message
	result, error := parser.parse_body(p.snapshot, p.tokens[:int(file.tokens.end)], selected.tokens, p.workspace, false, nodes[:], messages[:])
	if !testing.expect_value(t, error, parser.Expression_Error.None) {return}
	testing.expect(t, !result.has_errors)
	testing.expect_value(t, result.region_count, 0)
	tree, tree_error := syntax.create_tree(p.snapshot, p.tokens[:int(file.tokens.end)], nodes[:result.node_count], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	storage: [4][8]u8
	values: [4]literal.Number
	count := 0
	for node in nodes[:result.node_count] {
		if node.kind != .Literal_Expression {continue}
		if !testing.expect(t, count < len(values)) {return}
		token, _ := syntax.token(tree, node.tokens.start)
		raw := p.raw[int(token.origin)]
		testing.expect_value(t, raw.span, node.span)
		decoded, value_error := literal.decode_number(p.snapshot, raw, storage[count][:])
		testing.expect_value(t, value_error, literal.Error.None)
		testing.expect(t, !decoded.has_errors)
		values[count] = decoded.number
		count += 1
	}
	syntax.destroy_tree(&tree)
	destroy_expression_pipeline(&p)
	testing.expect_value(t, count, 4)
	testing.expect_value(t, values[0].base, u8(16))
	testing.expect_value(t, values[0].digits[0], u8(2))
	testing.expect_value(t, values[0].digits[1], u8(0))
	for i in 1..<4 {testing.expect_value(t, values[i].digits[0], u8(i - 1))}
}

@(test)
compile_time_conditional_syntax_keeps_obligations_from_every_written_branch :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "proc(){when false {first::proc(){}} else {second::proc(){}}}", &p) {return}
	signature, _ := syntax.first_child(p.tree, p.result.expression)
	region, _ := syntax.next_sibling(p.tree, signature)
	selected, _ := syntax.node(p.tree, region)
	file, _ := syntax.node(p.tree, 1)
	nodes: [128]syntax.Node
	messages: [16]diagnostic.Message
	result, error := parser.parse_body(p.snapshot, p.tokens[:int(file.tokens.end)], selected.tokens, p.workspace, false, nodes[:], messages[:])
	testing.expect_value(t, error, parser.Expression_Error.None)
	testing.expect(t, !result.has_errors)
	testing.expect_value(t, result.region_count, 2)
	count := 0
	for node in nodes[:result.node_count] {if node.kind == .Region {count += 1}}
	testing.expect_value(t, count, 2)
}

@(test)
loop_header_and_range_literals_keep_owned_digits_and_nested_body_obligations :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "proc(){for i:=0x20; i<0x22; i+=1 {nested::proc(){}; for x in 2..<4 {}}}", &p) {return}
	signature, _ := syntax.first_child(p.tree, p.result.expression)
	region, _ := syntax.next_sibling(p.tree, signature)
	selected, _ := syntax.node(p.tree, region)
	file, _ := syntax.node(p.tree, 1)
	nodes: [128]syntax.Node
	messages: [16]diagnostic.Message
	result, error := parser.parse_body(p.snapshot, p.tokens[:int(file.tokens.end)], selected.tokens, p.workspace, false, nodes[:], messages[:])
	if !testing.expect_value(t, error, parser.Expression_Error.None) {return}
	testing.expect(t, !result.has_errors)
	testing.expect_value(t, result.region_count, 1)
	tree, tree_error := syntax.create_tree(p.snapshot, p.tokens[:int(file.tokens.end)], nodes[:result.node_count], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	storage: [5][8]u8
	values: [5]literal.Number
	count, loops, regions := 0, 0, 0
	for node in nodes[:result.node_count] {
		if node.kind == .For_Statement || node.kind == .Range_For_Statement {loops += 1}
		if node.kind == .Region {regions += 1}
		if node.kind != .Literal_Expression {continue}
		if !testing.expect(t, count < len(values)) {return}
		token, _ := syntax.token(tree, node.tokens.start)
		raw := p.raw[int(token.origin)]
		testing.expect_value(t, raw.span, node.span)
		decoded, value_error := literal.decode_number(p.snapshot, raw, storage[count][:])
		testing.expect_value(t, value_error, literal.Error.None)
		testing.expect(t, !decoded.has_errors)
		values[count] = decoded.number
		count += 1
	}
	syntax.destroy_tree(&tree)
	destroy_expression_pipeline(&p)
	testing.expect_value(t, count, 5)
	testing.expect_value(t, loops, 2)
	testing.expect_value(t, regions, 1)
	testing.expect_value(t, values[0].base, u8(16))
	testing.expect_value(t, values[0].digits[0], u8(2))
	testing.expect_value(t, values[0].digits[1], u8(0))
	testing.expect_value(t, values[1].base, u8(16))
	testing.expect_value(t, values[1].digits[0], u8(2))
	testing.expect_value(t, values[1].digits[1], u8(2))
	for digit, i in ([?]u8{1, 2, 4}) {testing.expect_value(t, values[i + 2].digits[0], digit)}
}

@(test)
switch_values_and_all_cases_keep_owned_literals_and_nested_body_obligations :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "proc(){switch value:=0x20;value+0 {case 0x20: nested::proc(){}; output:=1; case: other:=2}}", &p) {return}
	signature, _ := syntax.first_child(p.tree, p.result.expression)
	region, _ := syntax.next_sibling(p.tree, signature)
	selected, _ := syntax.node(p.tree, region)
	file, _ := syntax.node(p.tree, 1)
	nodes: [128]syntax.Node
	messages: [16]diagnostic.Message
	result, error := parser.parse_body(p.snapshot, p.tokens[:int(file.tokens.end)], selected.tokens, p.workspace, false, nodes[:], messages[:])
	if !testing.expect_value(t, error, parser.Expression_Error.None) {return}
	testing.expect(t, !result.has_errors)
	testing.expect_value(t, result.region_count, 1)
	tree, tree_error := syntax.create_tree(p.snapshot, p.tokens[:int(file.tokens.end)], nodes[:result.node_count], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	storage: [5][8]u8
	values: [5]literal.Number
	count, cases, regions := 0, 0, 0
	for node in nodes[:result.node_count] {
		if node.kind == .Case_Clause {cases += 1}
		if node.kind == .Region {regions += 1}
		if node.kind != .Literal_Expression {continue}
		if !testing.expect(t, count < len(values)) {return}
		token, _ := syntax.token(tree, node.tokens.start)
		raw := p.raw[int(token.origin)]
		testing.expect_value(t, raw.span, node.span)
		decoded, value_error := literal.decode_number(p.snapshot, raw, storage[count][:])
		testing.expect_value(t, value_error, literal.Error.None)
		testing.expect(t, !decoded.has_errors)
		values[count] = decoded.number
		count += 1
	}
	syntax.destroy_tree(&tree)
	destroy_expression_pipeline(&p)
	testing.expect_value(t, count, 5)
	testing.expect_value(t, cases, 2)
	testing.expect_value(t, regions, 1)
	for index in ([?]int{0, 2}) {
		testing.expect_value(t, values[index].base, u8(16))
		testing.expect_value(t, values[index].digits[0], u8(2))
		testing.expect_value(t, values[index].digits[1], u8(0))
	}
	testing.expect_value(t, values[1].digits[0], u8(0))
	testing.expect_value(t, values[3].digits[0], u8(1))
	testing.expect_value(t, values[4].digits[0], u8(2))
}

@(test)
labeled_body_artifacts_keep_names_origins_owned_literals_and_nested_regions :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "proc(){exit:for i:=0x20;i<0x22;i+=1 {nested::proc(){}; if false {break exit}}}", &p) {return}
	signature, _ := syntax.first_child(p.tree, p.result.expression)
	region, _ := syntax.next_sibling(p.tree, signature)
	selected, _ := syntax.node(p.tree, region)
	file, _ := syntax.node(p.tree, 1)
	nodes: [128]syntax.Node
	messages: [16]diagnostic.Message
	result, error := parser.parse_body(p.snapshot, p.tokens[:int(file.tokens.end)], selected.tokens, p.workspace, false, nodes[:], messages[:])
	if !testing.expect_value(t, error, parser.Expression_Error.None) {return}
	testing.expect(t, !result.has_errors)
	testing.expect_value(t, result.region_count, 1)
	tree, tree_error := syntax.create_tree(p.snapshot, p.tokens[:int(file.tokens.end)], nodes[:result.node_count], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	statement, _ := syntax.first_child(tree, result.body)
	declaration, _ := syntax.first_child(tree, statement)
	name, _ := syntax.first_child(tree, declaration)
	definition, _ := syntax.node(tree, name)
	definition_token, _ := syntax.token(tree, definition.tokens.start)
	testing.expect_value(t, definition_token.span, p.raw[int(definition_token.origin)].span)
	storage: [3][8]u8
	values: [3]literal.Number
	count, branches := 0, 0
	for node in nodes[:result.node_count] {
		if node.kind == .Branch_Statement {branches += 1}
		if node.kind != .Literal_Expression {continue}
		if !testing.expect(t, count < len(values)) {return}
		token, _ := syntax.token(tree, node.tokens.start)
		raw := p.raw[int(token.origin)]
		testing.expect_value(t, raw.span, node.span)
		decoded, value_error := literal.decode_number(p.snapshot, raw, storage[count][:])
		testing.expect_value(t, value_error, literal.Error.None)
		testing.expect(t, !decoded.has_errors)
		values[count] = decoded.number
		count += 1
	}
	destroy_expression_pipeline(&p)
	retained, _ := syntax.node(tree, name)
	retained_token, _ := syntax.token(tree, retained.tokens.start)
	testing.expect_value(t, retained, definition)
	testing.expect_value(t, retained_token, definition_token)
	testing.expect_value(t, retained.kind, syntax.Kind.Name)
	syntax.destroy_tree(&tree)
	testing.expect_value(t, count, 3)
	testing.expect_value(t, branches, 1)
	for index in 0..<2 {
		testing.expect_value(t, values[index].base, u8(16))
		testing.expect_value(t, values[index].digits[0], u8(2))
		testing.expect_value(t, values[index].digits[1], u8(index * 2))
	}
	testing.expect_value(t, values[2].digits[0], u8(1))
}

@(test)
generic_constraint_and_body_literals_cross_separate_owned_grammar_artifacts :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "proc($N:int, value:$T)->T where N>0x10, N<0x20 {return 0}", &p) {return}
	testing.expect(t, !p.result.has_errors)
	testing.expect_value(t, p.result.region_count, 1)
	signature, _ := syntax.first_child(p.tree, p.result.expression)
	region, _ := syntax.next_sibling(p.tree, signature)
	selected, _ := syntax.node(p.tree, region)
	file, _ := syntax.node(p.tree, 1)
	nodes: [128]syntax.Node
	messages: [16]diagnostic.Message
	body, error := parser.parse_body(p.snapshot, p.tokens[:int(file.tokens.end)], selected.tokens, p.workspace, p.result.has_errors, nodes[:], messages[:])
	if !testing.expect_value(t, error, parser.Expression_Error.None) {return}
	testing.expect(t, !body.has_errors)
	testing.expect_value(t, body.region_count, 0)
	tree, tree_error := syntax.create_tree(p.snapshot, p.tokens[:int(file.tokens.end)], nodes[:body.node_count], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	parsed, _ := syntax.node(tree, body.body)
	testing.expect_value(t, parsed.span, selected.span)
	testing.expect_value(t, parsed.tokens, selected.tokens)
	storage: [3][8]u8
	values: [3]literal.Number
	count, clauses, names := 0, 0, 0
	for owner in ([?]syntax.Tree{p.tree, tree}) {
		length := p.result.node_count if owner == p.tree else body.node_count
		for index in 0..<length {
			node, _ := syntax.node(owner, syntax.Node_ID(index + 1))
			if node.kind == .Where_Clause {clauses += 1}
			if node.kind == .Polymorphic_Name {names += 1}
			if node.kind != .Literal_Expression {continue}
			if !testing.expect(t, count < len(values)) {return}
			token, _ := syntax.token(owner, node.tokens.start)
			raw := p.raw[int(token.origin)]
			testing.expect_value(t, raw.span, node.span)
			decoded, value_error := literal.decode_number(p.snapshot, raw, storage[count][:])
			testing.expect_value(t, value_error, literal.Error.None)
			testing.expect(t, !decoded.has_errors)
			values[count] = decoded.number
			count += 1
		}
	}
	syntax.destroy_tree(&tree)
	destroy_expression_pipeline(&p)
	testing.expect_value(t, count, 3)
	testing.expect_value(t, clauses, 1)
	testing.expect_value(t, names, 1)
	for index in 0..<2 {
		testing.expect_value(t, values[index].base, u8(16))
		testing.expect_value(t, values[index].digits[0], u8(index + 1))
		testing.expect_value(t, values[index].digits[1], u8(0))
	}
	testing.expect_value(t, values[2].digits[0], u8(0))
}

@(test)
record_defaults_constraints_and_tags_decode_into_independent_caller_storage :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "struct(T:typeid, N:int=0x10) where N<0x20 {items:[N]T, value:int \"meta\\x00tag\"}", &p) {return}
	testing.expect(t, !p.result.has_errors)
	testing.expect_value(t, p.result.region_count, 0)
	storage: [2][8]u8
	values: [2]literal.Number
	text: [16]u8
	text_length, count, fields := 0, 0, 0
	for node in p.nodes[:p.result.node_count] {
		if node.kind == .Field_Declaration {fields += 1}
		if node.kind != .Literal_Expression {continue}
		token, _ := syntax.token(p.tree, node.tokens.start)
		raw := p.raw[int(token.origin)]
		testing.expect_value(t, raw.span, node.span)
		if raw.kind == .String {
			decoded, error := literal.decode_text(p.snapshot, raw, text[:])
			testing.expect_value(t, error, literal.Error.None)
			testing.expect(t, !decoded.has_errors)
			text_length = decoded.byte_count
		} else {
			if !testing.expect(t, count < len(values)) {return}
			decoded, error := literal.decode_number(p.snapshot, raw, storage[count][:])
			testing.expect_value(t, error, literal.Error.None)
			testing.expect(t, !decoded.has_errors)
			values[count] = decoded.number
			count += 1
		}
	}
	destroy_expression_pipeline(&p)
	testing.expect_value(t, count, 2)
	testing.expect_value(t, fields, 2)
	testing.expect_value(t, string(text[:text_length]), "meta\x00tag")
	for index in 0..<2 {
		testing.expect_value(t, values[index].base, u8(16))
		testing.expect_value(t, values[index].digits[0], u8(index + 1))
		testing.expect_value(t, values[index].digits[1], u8(0))
	}
}

@(test)
specialized_bounds_widths_and_tags_retain_raw_origins_and_owned_literal_buffers :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "struct{value:matrix[0x2,0x3]f64, flags:bit_set[0..<0x8;u16], bits:bit_field u16{n:u8|0x3 \"tag\\x00\"}}", &p) {return}
	testing.expect(t, !p.result.has_errors)
	testing.expect_value(t, p.result.region_count, 0)
	storage: [5][8]u8
	values: [5]literal.Number
	text: [16]u8
	text_length, count := 0, 0
	for node in p.nodes[:p.result.node_count] {
		if node.kind != .Literal_Expression {continue}
		token, _ := syntax.token(p.tree, node.tokens.start)
		raw := p.raw[int(token.origin)]
		testing.expect_value(t, raw.span, node.span)
		if raw.kind == .String {
			decoded, error := literal.decode_text(p.snapshot, raw, text[:])
			testing.expect_value(t, error, literal.Error.None)
			testing.expect(t, !decoded.has_errors)
			text_length = decoded.byte_count
		} else {
			if !testing.expect(t, count < len(values)) {return}
			decoded, error := literal.decode_number(p.snapshot, raw, storage[count][:])
			testing.expect_value(t, error, literal.Error.None)
			testing.expect(t, !decoded.has_errors)
			values[count] = decoded.number
			count += 1
		}
	}
	destroy_expression_pipeline(&p)
	testing.expect_value(t, count, 5)
	testing.expect_value(t, string(text[:text_length]), "tag\x00")
	digits := [?]u8{2, 3, 0, 8, 3}
	for index in 0..<5 {
		testing.expect_value(t, values[index].base, u8(10 if index == 2 else 16))
		testing.expect_value(t, values[index].digits[0], digits[index])
	}
}

@(test)
attribute_values_and_declaration_literals_keep_separate_body_artifact_ownership :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "proc(){@(custom=\"tag\\x00\",limit=0x10) x:=0x20}", &p) {return}
	testing.expect(t, !p.result.has_errors)
	testing.expect_value(t, p.result.region_count, 1)
	signature, _ := syntax.first_child(p.tree, p.result.expression)
	region, _ := syntax.next_sibling(p.tree, signature)
	selected, _ := syntax.node(p.tree, region)
	file, _ := syntax.node(p.tree, 1)
	nodes: [128]syntax.Node
	messages: [16]diagnostic.Message
	body, error := parser.parse_body(p.snapshot, p.tokens[:int(file.tokens.end)], selected.tokens, p.workspace, p.result.has_errors, nodes[:], messages[:])
	if !testing.expect_value(t, error, parser.Expression_Error.None) {return}
	testing.expect(t, !body.has_errors)
	testing.expect_value(t, body.region_count, 0)
	tree, tree_error := syntax.create_tree(p.snapshot, p.tokens[:int(file.tokens.end)], nodes[:body.node_count], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	parsed, _ := syntax.node(tree, body.body)
	testing.expect_value(t, parsed.span, selected.span)
	testing.expect_value(t, parsed.tokens, selected.tokens)
	attachment, _ := syntax.first_child(tree, body.body)
	attributes, _ := syntax.first_child(tree, attachment)
	declaration, _ := syntax.next_sibling(tree, attributes)
	decl_node, _ := syntax.node(tree, declaration)
	testing.expect_value(t, decl_node.kind, syntax.Kind.Local_Declaration)
	storage: [2][8]u8
	values: [2]literal.Number
	text: [8]u8
	count, text_length, entries := 0, 0, 0
	for node in nodes[:body.node_count] {
		if node.kind == .Attribute_Entry {entries += 1}
		if node.kind != .Literal_Expression {continue}
		token, _ := syntax.token(tree, node.tokens.start)
		raw := p.raw[int(token.origin)]
		testing.expect_value(t, raw.span, node.span)
		if raw.kind == .String {
			decoded, literal_error := literal.decode_text(p.snapshot, raw, text[:])
			testing.expect_value(t, literal_error, literal.Error.None)
			testing.expect(t, !decoded.has_errors)
			text_length = decoded.byte_count
		} else {
			if !testing.expect(t, count < len(values)) {return}
			decoded, literal_error := literal.decode_number(p.snapshot, raw, storage[count][:])
			testing.expect_value(t, literal_error, literal.Error.None)
			testing.expect(t, !decoded.has_errors)
			values[count] = decoded.number
			count += 1
		}
	}
	destroy_expression_pipeline(&p)
	retained, _ := syntax.node(tree, declaration)
	testing.expect_value(t, retained, decl_node)
	syntax.destroy_tree(&tree)
	testing.expect_value(t, count, 2)
	testing.expect_value(t, entries, 2)
	testing.expect_value(t, string(text[:text_length]), "tag\x00")
	for index in 0..<2 {
		testing.expect_value(t, values[index].base, u8(16))
		testing.expect_value(t, values[index].digits[0], u8(index + 1))
		testing.expect_value(t, values[index].digits[1], u8(0))
	}
}

@(test)
parameter_prefixes_defaults_and_bodies_cross_independent_owned_artifacts :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "proc(#by_ptr n,#const m:int, callback:proc(#no_alias ^int), extra:int=0x10)->int #bounds_check {return 0x20}", &p) {return}
	testing.expect(t, !p.result.has_errors)
	testing.expect_value(t, p.result.region_count, 1)
	signature, _ := syntax.first_child(p.tree, p.result.expression)
	region, _ := syntax.next_sibling(p.tree, signature)
	selected, _ := syntax.node(p.tree, region)
	file, _ := syntax.node(p.tree, 1)
	nodes: [128]syntax.Node
	messages: [16]diagnostic.Message
	body, error := parser.parse_body(p.snapshot, p.tokens[:int(file.tokens.end)], selected.tokens, p.workspace, p.result.has_errors, nodes[:], messages[:])
	if !testing.expect_value(t, error, parser.Expression_Error.None) {return}
	testing.expect(t, !body.has_errors)
	testing.expect_value(t, body.region_count, 0)
	tree, tree_error := syntax.create_tree(p.snapshot, p.tokens[:int(file.tokens.end)], nodes[:body.node_count], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	parsed, _ := syntax.node(tree, body.body)
	testing.expect_value(t, parsed.span, selected.span)
	testing.expect_value(t, parsed.tokens, selected.tokens)
	storage: [2][8]u8
	values: [2]literal.Number
	count, prefixes, lists, wrappers := 0, 0, 0, 0
	for owner in ([?]syntax.Tree{p.tree, tree}) {
		length := p.result.node_count if owner == p.tree else body.node_count
		for index in 0..<length {
			node, _ := syntax.node(owner, syntax.Node_ID(index + 1))
			if node.kind == .Parameter_Prefix_List {lists += 1}
			if node.kind == .Prefixed_Name {
				prefix, _ := syntax.first_child(owner, syntax.Node_ID(index + 1))
				binding, _ := syntax.next_sibling(owner, prefix)
				leaf, _ := syntax.node(owner, binding)
				token, _ := syntax.token(owner, leaf.tokens.start)
				raw := p.raw[int(token.origin)]
				testing.expect_value(t, raw.span, leaf.span)
				view, _ := source.view(p.snapshot)
				testing.expect_value(t, view.text[int(raw.span.start):int(raw.span.end)], "m")
				wrappers += 1
			}
			if node.kind == .Parameter_Prefix {
				testing.expect(t, owner == p.tree)
				hash, _ := syntax.first_child(owner, syntax.Node_ID(index + 1))
				name, _ := syntax.next_sibling(owner, hash)
				leaf, _ := syntax.node(owner, name)
				token, _ := syntax.token(owner, leaf.tokens.start)
				raw := p.raw[int(token.origin)]
				testing.expect_value(t, raw.span, leaf.span)
				view, _ := source.view(p.snapshot)
				names := [?]string{"by_ptr", "const", "no_alias"}
				if !testing.expect(t, prefixes < len(names)) {return}
				testing.expect_value(t, view.text[int(raw.span.start):int(raw.span.end)], names[prefixes])
				prefixes += 1
			}
			if node.kind != .Literal_Expression {continue}
			if !testing.expect(t, count < len(values)) {return}
			token, _ := syntax.token(owner, node.tokens.start)
			raw := p.raw[int(token.origin)]
			testing.expect_value(t, raw.span, node.span)
			decoded, value_error := literal.decode_number(p.snapshot, raw, storage[count][:])
			testing.expect_value(t, value_error, literal.Error.None)
			testing.expect(t, !decoded.has_errors)
			values[count] = decoded.number
			count += 1
		}
	}
	destroy_expression_pipeline(&p)
	retained, _ := syntax.node(tree, body.body)
	testing.expect_value(t, retained, parsed)
	syntax.destroy_tree(&tree)
	testing.expect_value(t, wrappers, 1)
	testing.expect_value(t, lists, 3)
	testing.expect_value(t, prefixes, 3)
	testing.expect_value(t, count, 2)
	for index in 0..<2 {
		testing.expect_value(t, values[index].base, u8(16))
		testing.expect_value(t, values[index].digits[0], u8(index + 1))
		testing.expect_value(t, values[index].digits[1], u8(0))
	}
}

@(test)
procedure_suffix_tags_stay_with_signatures_across_body_artifact_publication :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "proc(x:$T)->T where T==int #bounds_check #type_assert {return 0x20}", &p) {return}
	testing.expect(t, !p.result.has_errors)
	testing.expect_value(t, p.result.region_count, 1)
	signature, _ := syntax.first_child(p.tree, p.result.expression)
	region, _ := syntax.next_sibling(p.tree, signature)
	selected, _ := syntax.node(p.tree, region)
	file, _ := syntax.node(p.tree, 1)
	nodes: [128]syntax.Node
	messages: [16]diagnostic.Message
	body, error := parser.parse_body(p.snapshot, p.tokens[:int(file.tokens.end)], selected.tokens, p.workspace, p.result.has_errors, nodes[:], messages[:])
	if !testing.expect_value(t, error, parser.Expression_Error.None) {return}
	testing.expect(t, !body.has_errors)
	testing.expect_value(t, body.region_count, 0)
	tree, tree_error := syntax.create_tree(p.snapshot, p.tokens[:int(file.tokens.end)], nodes[:body.node_count], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	parsed, _ := syntax.node(tree, body.body)
	testing.expect_value(t, parsed.span, selected.span)
	testing.expect_value(t, parsed.tokens, selected.tokens)
	tags := 0
	for node in p.nodes[:p.result.node_count] {
		if node.kind != .Procedure_Tag {continue}
		token, _ := syntax.token(p.tree, node.tokens.start)
		testing.expect_value(t, token.span, p.raw[int(token.origin)].span)
		tags += 1
	}
	storage: [8]u8
	value: literal.Number
	count := 0
	for node in nodes[:body.node_count] {
		testing.expect(t, node.kind != .Procedure_Tag && node.kind != .Procedure_Tag_List)
		if node.kind != .Literal_Expression {continue}
		token, _ := syntax.token(tree, node.tokens.start)
		raw := p.raw[int(token.origin)]
		testing.expect_value(t, raw.span, node.span)
		decoded, literal_error := literal.decode_number(p.snapshot, raw, storage[:])
		testing.expect_value(t, literal_error, literal.Error.None)
		testing.expect(t, !decoded.has_errors)
		value = decoded.number
		count += 1
	}
	destroy_expression_pipeline(&p)
	retained, _ := syntax.node(tree, body.body)
	testing.expect_value(t, retained, parsed)
	syntax.destroy_tree(&tree)
	testing.expect_value(t, tags, 2)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, value.base, u8(16))
	testing.expect_value(t, value.digits[0], u8(2))
	testing.expect_value(t, value.digits[1], u8(0))
}

@(test)
aggregate_tag_warnings_render_separately_from_owned_alignment_literals :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "struct #field_align(0x2) #max_field_align(0x4) {x:u8}", &p) {return}
	testing.expect(t, !p.result.has_errors)
	testing.expect_value(t, p.result.region_count, 0)
	testing.expect_value(t, p.result.diagnostic_count, 1)
	file, _ := syntax.node(p.tree, 1)
	region, _ := syntax.node(p.tree, 2)
	nodes: [128]syntax.Node
	messages: [8]diagnostic.Message
	parsed, error := parser.parse_expression(p.snapshot, p.tokens[:int(file.tokens.end)], region.tokens, p.workspace, false, false, nodes[:], messages[:])
	if !testing.expect_value(t, error, parser.Expression_Error.None) {return}
	testing.expect_value(t, parsed, p.result)
	testing.expect_value(t, messages[0].severity, diagnostic.Severity.Warning)
	warning_token, _ := syntax.token(p.tree, 2)
	warning_span := warning_token.span
	warning_span.end = warning_span.start
	testing.expect_value(t, messages[0].primary, warning_span)
	text: [512]u8
	snapshots := [?]source.Snapshot{p.snapshot}
	written, render_error := diagnostic.render_text(messages[0], snapshots[:], text[:])
	testing.expect_value(t, render_error, diagnostic.Render_Error.None)
	storage: [2][8]u8
	values: [2]literal.Number
	count := 0
	for node in p.nodes[:p.result.node_count] {
		if node.kind != .Literal_Expression {continue}
		if !testing.expect(t, count < len(values)) {return}
		token, _ := syntax.token(p.tree, node.tokens.start)
		raw := p.raw[int(token.origin)]
		testing.expect_value(t, raw.span, node.span)
		decoded, literal_error := literal.decode_number(p.snapshot, raw, storage[count][:])
		testing.expect_value(t, literal_error, literal.Error.None)
		testing.expect(t, !decoded.has_errors)
		values[count] = decoded.number
		count += 1
	}
	destroy_expression_pipeline(&p)
	testing.expect_value(t, count, 2)
	testing.expect_value(t, values[0].digits[0], u8(2))
	testing.expect_value(t, values[1].digits[0], u8(4))
	testing.expect_value(t, values[0].base, u8(16))
	testing.expect_value(t, string(text[:written]), "input(1:9): warning [PAR091]: Syntax Warning: #field_align has been deprecated in favour of #min_field_align\n  help: Use '#min_field_align' with a parenthesized expression.\n")
}
