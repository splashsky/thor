package parser

import "../source"
import "../lexer"
import "../syntax"
import "../diagnostic"
import "core:mem"
import "core:testing"

@(private="package")
Expression_Fixture :: struct {
	snapshot: source.Snapshot,
	workspace: Expression_Workspace,
	tokens: []Input_Token,
	nodes: []syntax.Node,
	messages: []diagnostic.Message,
	tree: syntax.Tree,
	range: syntax.Token_Range,
	result: Expression_Result,
}

@(test)
missing_operand_retains_tail_without_second_finding :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, ") trailing", &f) {return}
	testing.expect_value(t, f.result.diagnostic_count, 1)
	testing.expect_value(t, f.messages[0].message, "Syntax Error: Expected an operand")
}

@(private="package")
destroy_expression_fixture :: proc(f: ^Expression_Fixture) {
	syntax.destroy_tree(&f.tree)
	destroy_expression_workspace(&f.workspace)
	source.destroy_snapshot(&f.snapshot)
	delete(f.tokens)
	delete(f.nodes)
	delete(f.messages)
}

@(test)
value_list_parses_each_initializer_and_reports_capacity :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "&int{}, &int{}, &int{}", &f) {return}
	nodes: [64]syntax.Node
	messages: [8]diagnostic.Message
	result, error := parse_value_list(f.snapshot, f.tokens, f.range, f.workspace, false, nodes[:], messages[:])
	testing.expect_value(t, error, Expression_Error.None)
	testing.expect(t, !result.has_errors)
	testing.expect_value(t, nodes[2].kind, syntax.Kind.Expression_List)
	count := 0
	for node in nodes[:result.node_count] {
		if node.parent == 3 {count += 1}
	}
	testing.expect_value(t, count, 3)
	nodes[0].kind = .Invalid
	_, short_error := parse_value_list(f.snapshot, f.tokens, f.range, f.workspace, false, nodes[:1], messages[:])
	testing.expect_value(t, short_error, Expression_Error.Insufficient_Buffers)
	testing.expect_value(t, nodes[0].kind, syntax.Kind.Invalid)
}

@(private="package", require_results)
make_expression :: proc(t: ^testing.T, text: string, f: ^Expression_Fixture, allow_ranges := false, upstream_has_errors := false, type_context := false, body_context := false, foreign_context := false, foreign_body := false, foreign_scope := Foreign_Body_Scope.File, group_context := false) -> bool {
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return false}
	f.snapshot = snapshot
	lexical, measure_error := lexer.measure(snapshot)
	if !testing.expect_value(t, measure_error, lexer.Error.None) {return false}
	raw := make([]lexer.Token, lexical.token_count)
	lexical_messages := make([]diagnostic.Message, lexical.diagnostic_count)
	defer delete(raw)
	defer delete(lexical_messages)
	_, scan_error := lexer.scan(snapshot, raw, lexical_messages)
	if !testing.expect_value(t, scan_error, lexer.Error.None) {return false}
	input, input_measure_error := measure_input(snapshot, raw)
	if !testing.expect_value(t, input_measure_error, Input_Error.None) {return false}
	f.tokens = make([]Input_Token, input.token_count)
	input_messages := make([]diagnostic.Message, input.diagnostic_count)
	defer delete(input_messages)
	_, input_error := normalize_input(snapshot, raw, f.tokens, input_messages)
	if !testing.expect_value(t, input_error, Input_Error.None) {return false}
	end := len(f.tokens) - 1
	if end > 0 && f.tokens[end - 1].synthetic {end -= 1}
	f.range = {0, syntax.Token_Index(end)}
	workspace, workspace_error := create_expression_workspace(max(1, end), context.allocator)
	if !testing.expect_value(t, workspace_error, Expression_Error.None) {return false}
	f.workspace = workspace
	previous := context.allocator
	context.allocator = mem.panic_allocator()
	required: Expression_Result
	count_error: Expression_Error
	if foreign_body {
		body_result, body_error := measure_foreign_body(snapshot, f.tokens, f.range, workspace, upstream_has_errors || input.has_errors, foreign_scope)
		required = {body_result.node_count, body_result.diagnostic_count, body_result.region_count, body_result.body, body_result.has_errors}
		count_error = body_error
	} else if foreign_context {
		foreign_result, foreign_error := measure_foreign(snapshot, f.tokens, f.range, workspace, upstream_has_errors || input.has_errors)
		required = {foreign_result.node_count, foreign_result.diagnostic_count, foreign_result.region_count, foreign_result.declaration, foreign_result.has_errors}
		count_error = foreign_error
	} else if body_context {
		body_result, body_error := measure_body(snapshot, f.tokens, f.range, workspace, upstream_has_errors || input.has_errors)
		required = {body_result.node_count, body_result.diagnostic_count, body_result.region_count, body_result.body, body_result.has_errors}
		count_error = body_error
	} else if type_context {
		type_result, type_error := measure_type(snapshot, f.tokens, f.range, workspace, upstream_has_errors || input.has_errors)
		required = {type_result.node_count, type_result.diagnostic_count, type_result.region_count, type_result.type_node, type_result.has_errors}
		count_error = type_error
	} else if group_context {
		group_result, group_error := measure_attribute_group(snapshot, f.tokens, f.range, workspace, upstream_has_errors || input.has_errors)
		required = {group_result.node_count, group_result.diagnostic_count, group_result.region_count, group_result.group, group_result.has_errors}
		count_error = group_error
	} else {
		required, count_error = measure_expression(snapshot, f.tokens, f.range, workspace, upstream_has_errors || input.has_errors, allow_ranges)
	}
	context.allocator = previous
	if !testing.expect_value(t, count_error, Expression_Error.None) {return false}
	f.nodes = make([]syntax.Node, required.node_count + 1)
	f.messages = make([]diagnostic.Message, required.diagnostic_count + 1)
	f.nodes[required.node_count].kind = .Invalid
	f.messages[required.diagnostic_count].code = "sentinel"
	context.allocator = mem.panic_allocator()
	result: Expression_Result
	parse_error: Expression_Error
	if foreign_body {
		body_result, body_error := parse_foreign_body(snapshot, f.tokens, f.range, workspace, upstream_has_errors || input.has_errors, foreign_scope, f.nodes, f.messages)
		result = {body_result.node_count, body_result.diagnostic_count, body_result.region_count, body_result.body, body_result.has_errors}
		parse_error = body_error
	} else if foreign_context {
		foreign_result, foreign_error := parse_foreign(snapshot, f.tokens, f.range, workspace, upstream_has_errors || input.has_errors, f.nodes, f.messages)
		result = {foreign_result.node_count, foreign_result.diagnostic_count, foreign_result.region_count, foreign_result.declaration, foreign_result.has_errors}
		parse_error = foreign_error
	} else if body_context {
		body_result, body_error := parse_body(snapshot, f.tokens, f.range, workspace, upstream_has_errors || input.has_errors, f.nodes, f.messages)
		result = {body_result.node_count, body_result.diagnostic_count, body_result.region_count, body_result.body, body_result.has_errors}
		parse_error = body_error
	} else if type_context {
		type_result, type_error := parse_type(snapshot, f.tokens, f.range, workspace, upstream_has_errors || input.has_errors, f.nodes, f.messages)
		result = {type_result.node_count, type_result.diagnostic_count, type_result.region_count, type_result.type_node, type_result.has_errors}
		parse_error = type_error
	} else if group_context {
		group_result, group_error := parse_attribute_group(snapshot, f.tokens, f.range, workspace, upstream_has_errors || input.has_errors, f.nodes, f.messages)
		result = {group_result.node_count, group_result.diagnostic_count, group_result.region_count, group_result.group, group_result.has_errors}
		parse_error = group_error
	} else {
		result, parse_error = parse_expression(snapshot, f.tokens, f.range, workspace, upstream_has_errors || input.has_errors, allow_ranges, f.nodes, f.messages)
	}
	context.allocator = previous
	if !testing.expect_value(t, parse_error, Expression_Error.None) {return false}
	f.result = result
	testing.expect_value(t, required, result)
	testing.expect_value(t, f.nodes[result.node_count].kind, syntax.Kind.Invalid)
	testing.expect_value(t, f.messages[result.diagnostic_count].code, "sentinel")
	for message in f.messages[:result.diagnostic_count] {
		testing.expect(t, diagnostic.validate(message))
		testing.expect_value(t, source.validate_span(snapshot, message.primary), source.Error.None)
	}
	tree, tree_error := syntax.create_tree(snapshot, f.tokens, f.nodes[:result.node_count], context.allocator)
	f.tree = tree
	if tree_error != .None {testing.expect(t, false, text)}
	return testing.expect_value(t, tree_error, syntax.Error.None)
}

@(private="package", require_results)
expression_text :: proc(f: ^Expression_Fixture, id: syntax.Node_ID) -> string {
	node, _ := syntax.node(f.tree, id)
	view, _ := source.view(f.snapshot)
	return view.text[int(node.span.start):int(node.span.end)]
}

@(test)
binary_precedence_and_associativity_preserve_operand_order :: proc(t: ^testing.T) {
	Example :: struct {
		text, left, operator, right: string,
		kind: syntax.Kind,
		ranges: bool,
	}
	examples := [?]Example{
		{"1 + 2 * 3", "1", "+", "2 * 3", .Binary_Expression, false},
		{"20 - 6 - 2", "20 - 6", "-", "2", .Binary_Expression, false},
		{"128 >> 2 * 2", "128 >> 2", "*", "2", .Binary_Expression, false},
		{"a / b %% c", "a / b", "%%", "c", .Binary_Expression, false},
		{"a & b &~ c", "a & b", "&~", "c", .Binary_Expression, false},
		{"a + b ~ c", "a + b", "~", "c", .Binary_Expression, false},
		{"1 | 2 << 3", "1", "|", "2 << 3", .Binary_Expression, false},
		{"1 in items == true", "1 in items", "==", "true", .Binary_Expression, false},
		{"a || b && c", "a", "||", "b && c", .Binary_Expression, false},
		{"a == b == c", "a == b", "==", "c", .Binary_Expression, false},
		{"a + b or_else c", "a + b", "or_else", "c", .Or_Else_Expression, false},
		{"low..<high + 1", "low", "..<", "high + 1", .Range_Expression, true},
		{"low..=high && condition", "low", "..=", "high && condition", .Range_Expression, true},
	}
	for example in examples {
		f: Expression_Fixture
		if make_expression(t, example.text, &f, example.ranges) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
			root, _ := syntax.node(f.tree, f.result.expression)
			testing.expect_value(t, root.kind, example.kind)
			left, _ := syntax.first_child(f.tree, f.result.expression)
			op, _ := syntax.next_sibling(f.tree, left)
			right, _ := syntax.next_sibling(f.tree, op)
			last, _ := syntax.next_sibling(f.tree, right)
			testing.expect_value(t, expression_text(&f, left), example.left)
			testing.expect_value(t, expression_text(&f, op), example.operator)
			testing.expect_value(t, expression_text(&f, right), example.right)
			testing.expect_value(t, last, syntax.Node_ID(0))
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
unary_group_and_implicit_selector_nodes_keep_source_spans :: proc(t: ^testing.T) {
	for text in ([?]string{"-~+value", "&value", "**value", "auto_cast value", "(1\n+ 2\n)", "!\nfalse", ".Blue"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
			testing.expect_value(t, expression_text(&f, f.result.expression), text)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
missing_group_operand_recovers_to_statement_boundaries :: proc(t: ^testing.T) {
	Example :: struct {text, closing: string}
	for example in ([?]Example{
		{"(1 + );", "Syntax Error: Expected ')', got ';'"},
		{"(1 + ) return", "Syntax Error: Expected ')', got 'return'"},
	}) {
		f: Expression_Fixture
		if make_expression(t, example.text, &f) {
			testing.expect(t, f.result.has_errors)
			if testing.expect(t, f.result.diagnostic_count >= 2) {
				testing.expect_value(t, f.messages[0].message, "Syntax Error: Expected an operand")
				testing.expect_value(t, f.messages[1].message, example.closing)
			}
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
conditional_alternatives_associate_right_and_retain_written_order :: proc(t: ^testing.T) {
	for text in ([?]string{"10 if ready else 20 if other else 30", "ready ? 10 : other ? 20 : 30", "10 when ready else 20 when other else 30"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {
			testing.expect(t, !f.result.has_errors)
			root, _ := syntax.node(f.tree, f.result.expression)
			testing.expect_value(t, root.kind, syntax.Kind.Conditional_Expression)
			child, _ := syntax.first_child(f.tree, f.result.expression)
			count := 0
			for child != 0 {
				value, _ := syntax.node(f.tree, child)
				if count == 4 {testing.expect_value(t, value.kind, syntax.Kind.Conditional_Expression)}
				child, _ = syntax.next_sibling(f.tree, child)
				count += 1
			}
			testing.expect_value(t, count, 5)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
grammar_regions_require_validation_and_do_not_claim_expression_success :: proc(t: ^testing.T) {
	for text in ([?]string{"value.(struct #packed {x: #soa #opaque_operand []T})", "proc($T: typeid, #no_alias p:#soa #opaque_operand []T) #bounds_check { return }", "cast(proc(#no_alias x: #soa #opaque_operand []T)) value", "Point{#opaque_operand}", "[2]int{proc($T: typeid, x:int=#opaque_operand) #bounds_check {}, nil}"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {
			testing.expect_value(t, f.result.region_count, 1)
			testing.expect_value(t, f.result.expression, syntax.Node_ID(0))
			testing.expect_value(t, f.result.diagnostic_count, 0)
			testing.expect_value(t, f.nodes[2].kind, syntax.Kind.Region)
			testing.expect_value(t, expression_text(&f, 3), text)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
expression_recovery_is_distinct_from_api_failure :: proc(t: ^testing.T) {
	Example :: struct {text, code: string}
	examples := [?]Example{
		{"", "PAR013"}, {"1 +", "PAR013"}, {"()", "PAR013"},
		{"1 2", "PAR014"}, {"(1 + 2", "PAR015"},
		{"1 if ready", "PAR016"}, {"ready ? 1", "PAR016"}, {"++value", "PAR017"},
		{"true ?\n1 : 2", "PAR013"}, {"1 if true\nelse 2", "PAR016"},
		{"return 1", "PAR013"}, {"defer f()", "PAR013"},
		{"break", "PAR013"}, {"continue", "PAR013"},
		{"if ready", "PAR013"}, {"when ready", "PAR013"},
		{"for", "PAR013"}, {"switch 1", "PAR013"},
	}
	for example in examples {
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
missing_operand_diagnostics_point_at_the_unexpected_token :: proc(t: ^testing.T) {
	cases := [?]struct {text: string, offset: u64}{
		{"1 + )", 4},
		{"= 1", 0},
		{"return 1", 0},
	}
	for item in cases {
		f: Expression_Fixture
		if make_expression(t, item.text, &f) {
			testing.expect(t, f.result.diagnostic_count > 0)
			if f.result.diagnostic_count > 0 {
				testing.expect_value(t, f.messages[0].code, "PAR013")
				testing.expect_value(t, f.messages[0].message, "Syntax Error: Expected an operand")
				testing.expect_value(t, f.messages[0].primary.start, item.offset)
				testing.expect_value(t, f.messages[0].primary.end, item.offset)
			}
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
expression_api_failures_leave_all_output_unchanged :: proc(t: ^testing.T) {
	f: Expression_Fixture
	defer destroy_expression_fixture(&f)
	if !make_expression(t, "1 +", &f) {return}
	nodes := [?]syntax.Node{{kind = .Invalid}}
	messages := [?]diagnostic.Message{{code = "sentinel"}}
	_, short_nodes := parse_expression(f.snapshot, f.tokens, f.range, f.workspace, false, false, nodes[:], messages[:])
	_, short_messages := parse_expression(f.snapshot, f.tokens, f.range, f.workspace, false, false, f.nodes, nil)
	_, no_workspace := parse_expression(f.snapshot, f.tokens, f.range, nil, false, false, nodes[:], messages[:])
	_, invalid_range := parse_expression(f.snapshot, f.tokens, {1, 0}, f.workspace, false, false, nodes[:], messages[:])
	_, includes_eof := parse_expression(f.snapshot, f.tokens, {0, syntax.Token_Index(len(f.tokens))}, f.workspace, false, false, nodes[:], messages[:])
	_, invalid_source := parse_expression(nil, f.tokens, f.range, f.workspace, false, false, nodes[:], messages[:])
	_, invalid_stream := parse_expression(f.snapshot, f.tokens[:len(f.tokens) - 1], f.range, f.workspace, false, false, nodes[:], messages[:])
	small, small_error := create_expression_workspace(1, context.allocator)
	testing.expect_value(t, small_error, Expression_Error.None)
	defer destroy_expression_workspace(&small)
	_, short_workspace := parse_expression(f.snapshot, f.tokens, f.range, small, false, false, nodes[:], messages[:])
	testing.expect_value(t, short_nodes, Expression_Error.Insufficient_Buffers)
	testing.expect_value(t, short_messages, Expression_Error.Insufficient_Buffers)
	testing.expect_value(t, no_workspace, Expression_Error.Invalid_Workspace)
	testing.expect_value(t, invalid_range, Expression_Error.Invalid_Range)
	testing.expect_value(t, includes_eof, Expression_Error.Invalid_Range)
	testing.expect_value(t, invalid_source, Expression_Error.Invalid_Source)
	testing.expect_value(t, invalid_stream, Expression_Error.Invalid_Stream)
	testing.expect_value(t, short_workspace, Expression_Error.Insufficient_Workspace)
	testing.expect_value(t, nodes[0].kind, syntax.Kind.Invalid)
	testing.expect_value(t, messages[0].code, "sentinel")
}

@(test)
expression_workspace_reports_its_token_capacity :: proc(t: ^testing.T) {
	capacity, ok := expression_workspace_capacity(nil)
	testing.expect(t, !ok)
	testing.expect_value(t, capacity, 0)
	workspace, err := create_expression_workspace(17, context.allocator)
	if !testing.expect_value(t, err, Expression_Error.None) {return}
	defer destroy_expression_workspace(&workspace)
	capacity, ok = expression_workspace_capacity(workspace)
	testing.expect(t, ok)
	testing.expect_value(t, capacity, 17)
}

@(test)
upstream_findings_remain_errors_for_parsed_and_retained_expressions :: proc(t: ^testing.T) {
	for text in ([?]string{"1 + 2", "f(1)", "0b2", "§"}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, false, true) {testing.expect(t, f.result.has_errors)}
		destroy_expression_fixture(&f)
	}
}

@(test)
deep_operator_groups_use_workspace_instead_of_recursive_calls :: proc(t: ^testing.T) {
	for prefix in ([?]u8{'(', '-'}) {
		bytes := make([]u8, 4001)
		for i in 0..<2000 {bytes[i] = prefix}
		bytes[2000] = '1'
		length := 2001
		if prefix == '(' {
			for i in 2001..<4001 {bytes[i] = ')'}
			length = 4001
		} else {
			for i in 0..<2000 {bytes[i] = '~'}
		}
		f: Expression_Fixture
		if make_expression(t, string(bytes[:length]), &f) {
			testing.expect(t, !f.result.has_errors)
			testing.expect_value(t, f.result.region_count, 0)
		}
		destroy_expression_fixture(&f)
		delete(bytes)
	}
}

@(private="package")
Expression_Allocation_Probe :: struct {
	backing: mem.Allocator,
	calls, fail_at, outstanding: int,
	silent: bool,
}

@(private="package")
expression_probe_allocate :: proc(data: rawptr, mode: mem.Allocator_Mode, size, alignment: int, old_memory: rawptr, old_size: int, location := #caller_location) -> ([]u8, mem.Allocator_Error) {
	probe := (^Expression_Allocation_Probe)(data)
	allocating := mode == .Alloc || mode == .Alloc_Non_Zeroed
	if allocating {
		probe.calls += 1
		if probe.calls == probe.fail_at {return nil, nil if probe.silent else mem.Allocator_Error.Out_Of_Memory}
	}
	result, error := probe.backing.procedure(probe.backing.data, mode, size, alignment, old_memory, old_size, location)
	if allocating && raw_data(result) != nil {
		probe.outstanding += 1
	} else if mode == .Free && old_memory != nil && error == nil {
		probe.outstanding -= 1
	}
	return result, error
}

@(test)
workspace_ownership_unwinds_every_allocation_failure :: proc(t: ^testing.T) {
	for silent in ([?]bool{false, true}) {
		for fail_at in 1..=4 {
			probe := Expression_Allocation_Probe{backing = context.allocator, fail_at = fail_at, silent = silent}
			workspace, error := create_expression_workspace(4, {procedure = expression_probe_allocate, data = &probe})
			testing.expect(t, workspace == nil)
			testing.expect_value(t, error, Expression_Error.Allocation_Failed)
			testing.expect_value(t, probe.outstanding, 0)
		}
	}
	probe := Expression_Allocation_Probe{backing = context.allocator}
	workspace, error := create_expression_workspace(4, {procedure = expression_probe_allocate, data = &probe})
	testing.expect_value(t, error, Expression_Error.None)
	testing.expect_value(t, probe.outstanding, 4)
	previous := context.allocator
	context.allocator = mem.panic_allocator()
	destroy_expression_workspace(&workspace)
	context.allocator = previous
	testing.expect_value(t, probe.outstanding, 0)
	testing.expect(t, workspace == nil)
	destroy_expression_workspace(&workspace)
	destroy_expression_workspace(nil)
	_, no_capacity := create_expression_workspace(0, mem.panic_allocator())
	_, too_large := create_expression_workspace(max(int), mem.panic_allocator())
	_, no_allocator := create_expression_workspace(1, {})
	testing.expect_value(t, no_capacity, Expression_Error.Invalid_Capacity)
	testing.expect_value(t, too_large, Expression_Error.Too_Large)
	testing.expect_value(t, no_allocator, Expression_Error.Invalid_Allocator)
}

@(test)
declaration_value_ranges_keep_full_stream_indices_and_raw_origins :: proc(t: ^testing.T) {
	f: Outline_Fixture
	defer source.destroy_snapshot(&f.snapshot)
	if !make_outline(t, "package main\nanswer :: 1 /* comment */ + 2 * 3\nmain :: proc() {}", &f) {return}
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
	leaf, _ := syntax.first_child(tree, result.expression)
	value, _ := syntax.node(tree, leaf)
	token, _ := syntax.token(tree, value.tokens.start)
	testing.expect_value(t, token, f.tokens[int(region.start)])
	testing.expect(t, token.origin > 0)
	testing.expect_value(t, value.kind, syntax.Kind.Literal_Expression)
}

@(test)
mixed_expression_tokens_have_bounded_repeatable_recovery :: proc(t: ^testing.T) {
	alphabet := "abc0123+-*/%&|~!<>=?:;(),. \n"
	seed: u32 = 0x4276fa23
	for _ in 0..<512 {
		bytes: [96]u8
		for &b in bytes {
			seed = seed ~ (seed << 13)
			seed = seed ~ (seed >> 17)
			seed = seed ~ (seed << 5)
			b = alphabet[int(seed % u32(len(alphabet)))]
		}
		f: Expression_Fixture
		_ = make_expression(t, string(bytes[:]), &f, true)
		destroy_expression_fixture(&f)
	}
}
