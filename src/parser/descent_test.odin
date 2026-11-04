package parser

import "../diagnostic"
import "../lexer"
import "../source"
import "../syntax"
import "core:mem"
import "core:testing"

@(private="package")
descent_test_decode :: proc(snapshot: source.Snapshot, token: lexer.Token, output: []u8) -> (int, bool) {
	_ = snapshot
	_ = token
	_ = output
	return 0, false
}

@(test)
recursive_file_publishes_tree_and_source_errors :: proc(t: ^testing.T) {
	snapshot, error := source.create_snapshot(1, "input", "package p\nx :: proc( {\n", context.allocator)
	if !testing.expect_value(t, error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	raw: [128]lexer.Token
	input: [128]Input_Token
	nodes: [256]syntax.Node
	messages: [32]diagnostic.Message
	notes: [32]string
	text: [4096]u8
	lexed, lex_error := lexer.scan(snapshot, raw[:], messages[:])
	if !testing.expect_value(t, lex_error, lexer.Error.None) {return}
	normalized, input_error := normalize_input(snapshot, raw[:lexed.token_count], input[:], messages[:])
	if !testing.expect_value(t, input_error, Input_Error.None) {return}
	result, parse_error := parse_file(snapshot, raw[:lexed.token_count], input[:normalized.token_count], nodes[:], messages[:], notes[:], text[:], descent_test_decode, context.allocator)
	if !testing.expect_value(t, parse_error, Expression_Error.None) {return}
	testing.expect(t, result.has_errors && result.complete)
	testing.expect_value(t, messages[0].message, "Syntax Error: Expected a type, got '{'")
	testing.expect_value(t, nodes[0].kind, syntax.Kind.File)
	_, short_error := parse_file(snapshot, raw[:lexed.token_count], input[:normalized.token_count], nodes[:0], messages[:], notes[:], text[:], descent_test_decode, context.allocator)
	testing.expect_value(t, short_error, Expression_Error.Insufficient_Buffers)
	_, decoder_error := parse_file(snapshot, raw[:lexed.token_count], input[:normalized.token_count], nodes[:], messages[:], notes[:], text[:], nil, context.allocator)
	testing.expect_value(t, decoder_error, Expression_Error.Invalid_Stream)
}

@(test)
vet_tag_notes_retry_without_consuming_budget :: proc(t: ^testing.T) {
	snapshot, error := source.create_snapshot(1, "input", "#+vet wrong\npackage p\n", context.allocator)
	if !testing.expect_value(t, error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	raw: [128]lexer.Token
	input: [128]Input_Token
	nodes: [256]syntax.Node
	messages: [32]diagnostic.Message
	notes: [32]string
	text: [4096]u8
	lexed, lex_error := lexer.scan(snapshot, raw[:], messages[:])
	if !testing.expect_value(t, lex_error, lexer.Error.None) {return}
	normalized, input_error := normalize_input(snapshot, raw[:lexed.token_count], input[:], messages[:])
	if !testing.expect_value(t, input_error, Input_Error.None) {return}
	budget := diagnostic.Budget{limit = 2}
	result, parse_error := parse_file(snapshot, raw[:lexed.token_count], input[:normalized.token_count], nodes[:], messages[:], notes[:1], text[:], descent_test_decode, context.allocator, budget = &budget)
	testing.expect_value(t, parse_error, Expression_Error.Insufficient_Buffers)
	testing.expect_value(t, result.exhausted, File_Buffer.Notes)
	testing.expect_value(t, budget.errors, 0)
	result, parse_error = parse_file(snapshot, raw[:lexed.token_count], input[:normalized.token_count], nodes[:], messages[:], notes[:], text[:], descent_test_decode, context.allocator, budget = &budget)
	testing.expect_value(t, parse_error, Expression_Error.None)
	testing.expect_value(t, result.diagnostic_count, 1)
	testing.expect_value(t, messages[0].message, "Syntax Error: Invalid vet flag name: wrong")
	if testing.expect_value(t, len(messages[0].notes), 16) {
		testing.expect_value(t, messages[0].notes[0], "\tExpected one of the following")
		testing.expect_value(t, messages[0].notes[15], "\twhen-shadowing")
	}
	testing.expect_value(t, budget.errors, 1)
}

@(test)
recursive_file_identifies_each_exhausted_output :: proc(t: ^testing.T) {
	for expected in ([?]File_Buffer{.Nodes, .Messages, .Notes, .Text}) {
		snapshot, error := source.create_snapshot(1, "input", "package p\nx :: .defer\n", context.allocator)
		if !testing.expect_value(t, error, source.Error.None) {return}
		raw: [128]lexer.Token
		input: [128]Input_Token
		nodes: [256]syntax.Node
		messages: [32]diagnostic.Message
		notes: [32]string
		text: [4096]u8
		lexed, lex_error := lexer.scan(snapshot, raw[:], messages[:])
		if !testing.expect_value(t, lex_error, lexer.Error.None) {source.destroy_snapshot(&snapshot); return}
		normalized, input_error := normalize_input(snapshot, raw[:lexed.token_count], input[:], messages[:])
		if !testing.expect_value(t, input_error, Input_Error.None) {source.destroy_snapshot(&snapshot); return}
		node_output, message_output, note_output, text_output := nodes[:], messages[:], notes[:], text[:]
		switch expected {
		case .Nodes: node_output = nodes[:0]
		case .Messages: message_output = messages[:0]
		case .Notes: note_output = notes[:0]
		case .Text: text_output = text[:0]
		case .None:
		}
		result, parse_error := parse_file(snapshot, raw[:lexed.token_count], input[:normalized.token_count], node_output, message_output, note_output, text_output, descent_test_decode, context.allocator)
		testing.expect_value(t, parse_error, Expression_Error.Insufficient_Buffers)
		testing.expect_value(t, result.exhausted, expected)
		source.destroy_snapshot(&snapshot)
	}
}

@(test)
import_path_normalization_and_validation :: proc(t: ^testing.T) {
	Example :: struct {input, normalized, invalid: string, error: Import_Path_Error}
	for example in ([?]Example{
		{"  core:fmt  ", "core:fmt", "", .None},
		{"foo bar", "foo bar", "", .None},
		{"  ", "", "", .Invalid},
		{"\v", "\v", "\v", .Invalid},
		{"\f", "\f", "\f", .Invalid},
		{"core:", "core:", "", .Invalid},
		{":foo", ":foo", "", .Missing_Collection},
		{"/foo", "/foo", "/foo", .Invalid},
		{"C:/foo", "C:/foo", "C:/foo", .Invalid},
		{"core:a:b", "core:a:b", "a:b", .Invalid},
		{"  core:a?b  ", "core:a?b", "a?b", .Invalid},
		{"a\\b", "a\\b", "a\\b", .Invalid},
		{"\uFEFFfoo", "\uFEFFfoo", "", .None},
		{"foo\uFEFFbar", "foo\uFEFFbar", "foo\uFEFFbar", .Invalid},
		{"\xFF", "\xFF", "\xFF", .Invalid},
	}) {
		normalized, invalid, error := normalize_import_path(example.input)
		testing.expect_value(t, normalized, example.normalized)
		testing.expect_value(t, invalid, example.invalid)
		testing.expect_value(t, error, example.error)
	}
}

@(test)
recursive_nodes_grow_and_release_on_allocation_failure :: proc(t: ^testing.T) {
	for fail in ([?]bool{false, true}) {
		probe := Expression_Allocation_Probe{backing = context.allocator, fail_at = 2 if fail else 0}
		allocator := mem.Allocator{procedure = expression_probe_allocate, data = &probe}
		nodes := make([]Descent_Node, 1, allocator)
		state := Descent{nodes = nodes, allocator = allocator}
		first := descent_node(&state, .Name, 0, 1)
		second := descent_node(&state, .Name, 1, 2)
		testing.expect_value(t, first, 1)
		if fail {
			testing.expect_value(t, second, 0)
			testing.expect(t, state.allocation_failed && state.capacity_exceeded)
		} else {
			testing.expect_value(t, second, 2)
			testing.expect_value(t, state.nodes[0].kind, syntax.Kind.Name)
			testing.expect(t, len(state.nodes) >= 2)
		}
		delete(state.nodes, allocator)
		testing.expect_value(t, probe.outstanding, 0)
	}
}

@(test)
recursive_file_preserves_warnings_without_marking_errors :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, "package p\nT :: struct #field_align 8 {x: u8}\nU :: union #align 1<<4 {int}\n", &fixture) {return}
	testing.expect(t, fixture.result.complete && !fixture.result.has_errors)
	if !testing.expect_value(t, fixture.result.diagnostic_count, 2) {return}
	testing.expect_value(t, fixture.messages[0].severity, diagnostic.Severity.Warning)
	testing.expect_value(t, fixture.messages[0].message, "Syntax Warning: #field_align has been deprecated in favour of #min_field_align")
	testing.expect_value(t, fixture.messages[0].help, "\tSuggestion: #min_field_align(8)")
	testing.expect_value(t, fixture.messages[1].severity, diagnostic.Severity.Warning)
	testing.expect_value(t, fixture.messages[1].message, "Syntax Warning: #align requires parentheses around the expression")
	testing.expect_value(t, fixture.messages[1].help, "\tSuggestion: #align(1 << 4)")
}

@(test)
recursive_file_retains_body_warning_before_checking :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, "package main\nmain :: proc() {\n S :: struct #align 16 {x: u8}\n _ = missing\n}\n", &fixture) {return}
	testing.expect(t, fixture.result.complete && !fixture.result.has_errors)
	if !testing.expect_value(t, fixture.result.diagnostic_count, 1) {return}
	warning := fixture.messages[0]
	testing.expect_value(t, warning.severity, diagnostic.Severity.Warning)
	testing.expect_value(t, warning.primary.start, 44)
	testing.expect_value(t, warning.primary.end, 44)
	testing.expect_value(t, warning.message, "Syntax Warning: #align requires parentheses around the expression")
	testing.expect_value(t, warning.help, "\tSuggestion: #align(16)")
}

@(test)
recursive_file_retains_keyword_notes :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, "package p\nx :: .defer\ny :: .context\nz :: .package\n", &fixture) {return}
	if !testing.expect_value(t, fixture.result.diagnostic_count, 3) {return}
	expected := [?]string{
		"\tNote: 'defer' is a keyword",
		"\tSuggestion: 'context' is a keyword, would 'ctx' suffice?",
		"\tSuggestion: 'package' is a keyword, would 'pkg' suffice?",
	}
	for message, i in fixture.messages[:fixture.result.diagnostic_count] {
		if testing.expect_value(t, len(message.notes), 1) {
			testing.expect_value(t, message.notes[0], expected[i])
		}
	}
}

@(test)
keyword_note_requires_caller_storage :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, "package p\nx :: .defer\n", &fixture) {return}
	position := 0
	for token, i in fixture.tokens[:fixture.input.token_count] {
		if token.kind == .Kw_Defer {position = i; break}
	}
	messages: [1]diagnostic.Message
	text: [256]u8
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], position = position, messages = messages[:], text = text[:]}
	descent_expect(&state, .Identifier, "identifier")
	testing.expect(t, state.capacity_exceeded)
}

@(test)
descent_expect_reports_token_and_advances :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, "package main\nvalue :: (1; 2)\n", &fixture) {return}
	position := 0
	for token, i in fixture.tokens[:fixture.input.token_count] {
		if token.kind == .Semicolon && !token.synthetic {position = i; break}
	}
	messages: [2]diagnostic.Message
	text: [128]u8
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], position = position, messages = messages[:], text = text[:]}
	descent_expect(&state, .Close_Paren, ")")
	testing.expect_value(t, state.message_count, 1)
	testing.expect_value(t, messages[0].message, "Syntax Error: Expected ')', got ';'")
	testing.expect_value(t, messages[0].primary.start, fixture.tokens[position].span.start)
	testing.expect_value(t, messages[0].primary.end, messages[0].primary.start)
	testing.expect_value(t, state.position, position + 1)
	testing.expect(t, !state.halted && !state.capacity_exceeded)
}

@(test)
descent_expect_eof_stops_and_capacity_is_atomic :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, "package main\n", &fixture) {return}
	messages: [1]diagnostic.Message
	text: [128]u8
	eof := fixture.input.token_count - 1
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], position = eof, messages = messages[:], text = text[:]}
	descent_expect(&state, .Close_Paren, ")")
	testing.expect(t, state.halted)
	testing.expect_value(t, state.position, eof)
	testing.expect_value(t, messages[0].message, "Syntax Error: Expected ')', got 'EOF'")
	messages[0].code = "sentinel"
	state = Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], position = eof, messages = messages[:], text = text[:2]}
	descent_expect(&state, .Close_Paren, ")")
	testing.expect(t, state.capacity_exceeded)
	testing.expect_value(t, state.message_count, 0)
	testing.expect_value(t, state.text_count, 0)
	testing.expect_value(t, messages[0].code, "sentinel")
}

@(test)
descent_separator_reports_previous_end_and_recovers :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, "package main\nmain :: proc() { a := 1 b := 2 }\n", &fixture) {return}
	current := 0
	for token, i in fixture.tokens[:fixture.input.token_count] {
		if token.kind == .Integer && i + 1 < fixture.input.token_count && fixture.tokens[i + 1].kind == .Identifier {
			current = i + 1
			break
		}
	}
	messages: [1]diagnostic.Message
	text: [128]u8
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], position = current, previous = current - 1, messages = messages[:], text = text[:]}
	descent_separator(&state)
	testing.expect_value(t, state.message_count, 1)
	testing.expect_value(t, messages[0].message, "Syntax Error: Expected ';', got identifier")
	testing.expect_value(t, messages[0].code, "PAR150")
	testing.expect_value(t, messages[0].primary, fixture.tokens[current - 1].span)
	testing.expect_value(t, fixture.tokens[state.position].kind, .Semicolon)
}

@(test)
descent_recovery_advances_after_repeated_stops :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, "package main\nif condition {}\n", &fixture) {return}
	position := 0
	for token, i in fixture.tokens[:fixture.input.token_count] {
		if token.kind == .Kw_If {position = i; break}
	}
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], position = position}
	for _ in 0..<7 {
		descent_next_statement(&state)
		testing.expect_value(t, state.position, position)
	}
	descent_next_statement(&state)
	testing.expect(t, state.position > position)
	testing.expect_value(t, fixture.tokens[state.position].kind, .Semicolon)
}

@(test)
descent_expression_retains_operator_precedence :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, "package p\nx :: 1 + 2 * 3\n", &fixture) {return}
	messages: [8]diagnostic.Message
	text: [1024]u8
	nodes: [32]Descent_Node
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = text[:], nodes = nodes[:]}
	for state.tokens[state.position].kind != .Integer && state.tokens[state.position].kind != .EOF {state.position += 1}
	root := descent_expression(&state, 1)
	if !testing.expect(t, root != 0 && !state.capacity_exceeded) {return}
	top := state.nodes[root - 1]
	left := state.nodes[top.first - 1]
	operator := state.nodes[left.next - 1]
	right := state.nodes[operator.next - 1]
	testing.expect_value(t, top.kind, syntax.Kind.Binary_Expression)
	testing.expect_value(t, left.kind, syntax.Kind.Literal_Expression)
	testing.expect_value(t, state.tokens[operator.start].kind, .Add)
	testing.expect_value(t, right.kind, syntax.Kind.Binary_Expression)
	testing.expect_value(t, state.tokens[state.nodes[state.nodes[right.first - 1].next - 1].start].kind, .Multiply)
	testing.expect_value(t, state.message_count, 0)
	children := [?]int{root}
	file := descent_node(&state, .File, 0, len(state.tokens), children[:])
	output: [32]syntax.Node
	stack: [32]Descent_Write_Frame
	count, ok := descent_write_nodes(&state, file, output[:], stack[:])
	if !testing.expect(t, ok) {return}
	tree, tree_error := syntax.create_tree(fixture.snapshot, state.tokens, output[:count], context.allocator)
	defer syntax.destroy_tree(&tree)
	testing.expect_value(t, tree_error, syntax.Error.None)
	_, short_stack_ok := descent_write_nodes(&state, file, output[:], stack[:1])
	_, short_output_ok := descent_write_nodes(&state, file, output[:1], stack[:])
	testing.expect(t, !short_stack_ok && !short_output_ok)
}

@(test)
descent_expression_groups_across_newlines :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, "package p\nx :: (\n-2\n* 3\n)\n", &fixture) {return}
	messages: [8]diagnostic.Message
	text: [1024]u8
	nodes: [32]Descent_Node
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = text[:], nodes = nodes[:]}
	for state.tokens[state.position].kind != .Open_Paren && state.tokens[state.position].kind != .EOF {state.position += 1}
	root := descent_expression(&state, 1)
	if !testing.expect(t, root != 0 && !state.capacity_exceeded) {return}
	group := state.nodes[root - 1]
	product := state.nodes[group.first - 1]
	negative := state.nodes[product.first - 1]
	testing.expect_value(t, group.kind, syntax.Kind.Parenthesized_Expression)
	testing.expect_value(t, product.kind, syntax.Kind.Binary_Expression)
	testing.expect_value(t, negative.kind, syntax.Kind.Unary_Expression)
	testing.expect_value(t, state.tokens[state.position].kind, .Semicolon)
	testing.expect_value(t, state.message_count, 0)
}

@(test)
descent_expression_retains_postfix_chain :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, "package p\nx :: f(1, item = g(2), ..args)[1:2].field^ or_return\n", &fixture) {return}
	messages: [8]diagnostic.Message
	text: [1024]u8
	nodes: [64]Descent_Node
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = text[:], nodes = nodes[:]}
	for state.tokens[state.position].kind != .Colon && state.tokens[state.position].kind != .EOF {state.position += 1}
	descent_advance(&state)
	descent_advance(&state)
	root := descent_expression(&state, 1)
	if !testing.expect(t, root != 0 && !state.capacity_exceeded) {return}
	current := root
	kinds := [?]syntax.Kind{.Or_Return_Expression, .Dereference_Expression, .Selector_Expression, .Slice_Expression, .Call_Expression}
	for kind in kinds {
		node := state.nodes[current - 1]
		testing.expect_value(t, node.kind, kind)
		current = node.first
	}
	testing.expect_value(t, state.message_count, 0)
	children := [?]int{root}
	file := descent_node(&state, .File, 0, len(state.tokens), children[:])
	output: [64]syntax.Node
	stack: [64]Descent_Write_Frame
	count, ok := descent_write_nodes(&state, file, output[:], stack[:])
	if !testing.expect(t, ok) {return}
	tree, tree_error := syntax.create_tree(fixture.snapshot, state.tokens, output[:count], context.allocator)
	defer syntax.destroy_tree(&tree)
	testing.expect_value(t, tree_error, syntax.Error.None)
}

@(test)
descent_selector_failure_advances :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, "package p\nx :: f.)\n", &fixture) {return}
	messages: [8]diagnostic.Message
	text: [1024]u8
	nodes: [32]Descent_Node
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = text[:], nodes = nodes[:]}
	for state.tokens[state.position].kind != .Colon && state.tokens[state.position].kind != .EOF {state.position += 1}
	descent_advance(&state)
	descent_advance(&state)
	root := descent_expression(&state, 1)
	testing.expect(t, root != 0)
	testing.expect_value(t, state.message_count, 1)
	testing.expect_value(t, messages[0].message, "Syntax Error: Expected a selector")
	testing.expect_value(t, state.tokens[state.position].kind, .Semicolon)
}

@(test)
descent_conditional_and_assertion_expressions :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, "package p\nx :: a.(int) if b else c or_else d.?\n", &fixture) {return}
	messages: [8]diagnostic.Message
	text: [1024]u8
	nodes: [64]Descent_Node
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = text[:], nodes = nodes[:]}
	for state.tokens[state.position].kind != .Colon && state.tokens[state.position].kind != .EOF {state.position += 1}
	descent_advance(&state)
	descent_advance(&state)
	root := descent_expression(&state, 1)
	if !testing.expect(t, root != 0 && !state.capacity_exceeded) {return}
	node := state.nodes[root - 1]
	first := state.nodes[node.first - 1]
	testing.expect_value(t, node.kind, syntax.Kind.Conditional_Expression)
	testing.expect_value(t, first.kind, syntax.Kind.Type_Assertion_Expression)
	testing.expect_value(t, state.message_count, 0)
	children := [?]int{root}
	file := descent_node(&state, .File, 0, len(state.tokens), children[:])
	output: [64]syntax.Node
	stack: [64]Descent_Write_Frame
	count, ok := descent_write_nodes(&state, file, output[:], stack[:])
	if !testing.expect(t, ok) {return}
	tree, tree_error := syntax.create_tree(fixture.snapshot, state.tokens, output[:count], context.allocator)
	defer syntax.destroy_tree(&tree)
	testing.expect_value(t, tree_error, syntax.Error.None)
}

@(test)
descent_file_retains_header_import_and_declaration :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, "package p\nimport foo \"bar\"\nx :: 1 + 2\n", &fixture) {return}
	messages: [8]diagnostic.Message
	text: [1024]u8
	nodes: [64]Descent_Node
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = text[:], nodes = nodes[:]}
	root := descent_file(&state)
	if !testing.expect(t, root != 0 && !state.capacity_exceeded) {return}
	testing.expect_value(t, state.message_count, 0)
	output: [64]syntax.Node
	stack: [64]Descent_Write_Frame
	count, ok := descent_write_nodes(&state, root, output[:], stack[:])
	if !testing.expect(t, ok) {return}
	tree, tree_error := syntax.create_tree(fixture.snapshot, state.tokens, output[:count], context.allocator)
	defer syntax.destroy_tree(&tree)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	package_id, _ := syntax.first_child(tree, 1)
	import_id, _ := syntax.next_sibling(tree, package_id)
	decl_id, _ := syntax.next_sibling(tree, import_id)
	package_node, _ := syntax.node(tree, package_id)
	import_node, _ := syntax.node(tree, import_id)
	decl_node, _ := syntax.node(tree, decl_id)
	testing.expect_value(t, package_node.kind, syntax.Kind.Package_Clause)
	testing.expect_value(t, import_node.kind, syntax.Kind.Import_Declaration)
	testing.expect_value(t, decl_node.kind, syntax.Kind.Value_Declaration)
}

@(test)
descent_header_stops_before_file_statements :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, "package : main\nx :: 1\n", &fixture) {return}
	messages: [8]diagnostic.Message
	text: [1024]u8
	nodes: [32]Descent_Node
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = text[:], nodes = nodes[:]}
	root := descent_file(&state)
	testing.expect(t, root != 0)
	testing.expect_value(t, state.message_count, 2)
	testing.expect_value(t, messages[0].message, "Syntax Error: Expected 'identifier' after package, got ':'")
	testing.expect_value(t, messages[1].message, "Syntax Error: Expected ';', got identifier")
}

@(test)
descent_file_preserves_header_and_parameter_failures :: proc(t: ^testing.T) {
	Example :: struct {text, code, message: string}
	examples := [?]Example{
		{"x :: 1\n", "PAR002", "Syntax Error: Expected a package declaration at the beginning of the file"},
		{"package : main\n", "PAR003", "Syntax Error: Expected 'identifier' after package, got ':'"},
		{"package p\nx :: proc( {\n", "PAR147", "Syntax Error: Expected a type, got '{'"},
		{"package p\nforeign {when false {#unroll for i in 0..<3 {_=i}}}\n", "PAR147", "Syntax Error: You cannot use a block statement in the file scope"},
	}
	for example in examples {
		fixture: Outline_Fixture
		if !make_outline(t, example.text, &fixture) {continue}
		messages: [8]diagnostic.Message
		text: [1024]u8
		nodes: [128]Descent_Node
		state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = text[:], nodes = nodes[:]}
		_ = descent_file(&state)
		if testing.expect(t, state.message_count > 0) {
			testing.expect_value(t, messages[0].code, example.code)
			testing.expect_value(t, messages[0].message, example.message)
		}
		source.destroy_snapshot(&fixture.snapshot)
	}
}

@(test)
descent_foreign_conditional_assignment_uses_enclosing_procedure_scope :: proc(t: ^testing.T) {
	for text in ([?]string{
		"package p\nf :: proc() { foreign { when false { #unroll for i in 0..<3 { _ = i } } } }\n",
		"package p\nf :: proc() { foreign { when false { #bounds_check #unroll for i in 0..<3 { _ = i } } } }\n",
	}) {
		fixture: Outline_Fixture
		if !make_outline(t, text, &fixture) {continue}
		messages: [8]diagnostic.Message
		message_text: [1024]u8
		nodes: [128]Descent_Node
		state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = message_text[:], nodes = nodes[:]}
		_ = descent_file(&state)
		testing.expect_value(t, state.message_count, 0)
		source.destroy_snapshot(&fixture.snapshot)
	}
}

@(test)
descent_labels_preserve_expression_names_for_checking :: proc(t: ^testing.T) {
	Example :: struct {text: string, kind: syntax.Kind}
	for example in ([?]Example{
		{"package p\nf :: proc() { (exit): for {} }\n", .Parenthesized_Expression},
		{"package p\nf :: proc() { 1: for {} }\n", .Literal_Expression},
		{"package p\nf :: proc() { thing.exit: for {} }\n", .Selector_Expression},
	}) {
		fixture: Outline_Fixture
		if !make_outline(t, example.text, &fixture) {continue}
		messages: [8]diagnostic.Message
		message_text: [1024]u8
		nodes: [128]Descent_Node
		state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = message_text[:], nodes = nodes[:]}
		_ = descent_file(&state)
		testing.expect_value(t, state.message_count, 0)
		found := false
		for node in state.nodes[:state.node_count] {
			if node.kind != .Label_Declaration || node.first == 0 {continue}
			testing.expect_value(t, state.nodes[node.first - 1].kind, example.kind)
			found = true
		}
		testing.expect(t, found)
		source.destroy_snapshot(&fixture.snapshot)
	}
}

@(test)
descent_foreign_statement_span_respects_line_boundaries :: proc(t: ^testing.T) {
	Example :: struct {body: string, width: u64}
	examples := [?]Example{
		{"package main\nmain :: proc() {\nforeign {\nif true {}\n}\n}\n", 10},
		{"package main\nmain :: proc() {\nforeign {\nif true {\n}\n}\n}\n", 1},
	}
	for example in examples {
		fixture: Outline_Fixture
		if !make_outline(t, example.body, &fixture) {continue}
		messages: [8]diagnostic.Message
		text: [1024]u8
		nodes: [128]Descent_Node
		state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = text[:], nodes = nodes[:]}
		_ = descent_file(&state)
		if testing.expect_value(t, state.message_count, 1) {
			testing.expect_value(t, messages[0].message, "Syntax Error: Foreign blocks only allow procedure and variable declarations")
			start := u64(len("package main\nmain :: proc() {\nforeign {\n"))
			testing.expect_value(t, messages[0].primary.start, start)
			testing.expect_value(t, messages[0].primary.end, start + example.width)
		}
		source.destroy_snapshot(&fixture.snapshot)
	}
}

@(test)
descent_file_retains_procedure_and_types :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, "package p\nf :: proc(a: int, b: ^int) -> int { x := a + 1; return x }\ny: map[string][]int\n", &fixture) {return}
	messages: [8]diagnostic.Message
	text: [1024]u8
	nodes: [128]Descent_Node
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = text[:], nodes = nodes[:]}
	root := descent_file(&state)
	if !testing.expect(t, root != 0 && !state.capacity_exceeded) {return}
	testing.expect_value(t, state.message_count, 0)
	output: [128]syntax.Node
	stack: [128]Descent_Write_Frame
	count, ok := descent_write_nodes(&state, root, output[:], stack[:])
	if !testing.expect(t, ok) {return}
	tree, tree_error := syntax.create_tree(fixture.snapshot, state.tokens, output[:count], context.allocator)
	defer syntax.destroy_tree(&tree)
	testing.expect_value(t, tree_error, syntax.Error.None)
}

@(test)
descent_procedure_reports_newline_separator :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, "package p\nf :: proc(\na: int\nb: int\n) {}\n", &fixture) {return}
	messages: [8]diagnostic.Message
	text: [1024]u8
	nodes: [128]Descent_Node
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = text[:], nodes = nodes[:]}
	root := descent_file(&state)
	testing.expect(t, root != 0 && !state.capacity_exceeded)
	testing.expect_value(t, state.message_count, 1)
	testing.expect_value(t, messages[0].message, "Syntax Error: Expected a comma, got a newline")
}

@(test)
descent_file_retains_control_statements :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	text := "package p\nf :: proc(n: int) { if n > 0 { _ = n } else { _ = 0 }; for i in 0..<n { _ = i }; switch n { case 0: return; case: _ = n } }\n"
	if !make_outline(t, text, &fixture) {return}
	messages: [8]diagnostic.Message
	message_text: [2048]u8
	nodes: [256]Descent_Node
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = message_text[:], nodes = nodes[:]}
	root := descent_file(&state)
	if !testing.expect(t, root != 0 && !state.capacity_exceeded) {return}
	testing.expect_value(t, state.message_count, 0)
	output: [256]syntax.Node
	stack: [256]Descent_Write_Frame
	count, ok := descent_write_nodes(&state, root, output[:], stack[:])
	if !testing.expect(t, ok) {return}
	tree, tree_error := syntax.create_tree(fixture.snapshot, state.tokens, output[:count], context.allocator)
	defer syntax.destroy_tree(&tree)
	testing.expect_value(t, tree_error, syntax.Error.None)
}

@(test)
descent_missing_value_reports_operand :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, "package p\nx ::\n", &fixture) {return}
	messages: [8]diagnostic.Message
	text: [1024]u8
	nodes: [64]Descent_Node
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = text[:], nodes = nodes[:]}
	_ = descent_file(&state)
	testing.expect_value(t, state.message_count, 1)
	testing.expect_value(t, messages[0].message, "Syntax Error: Expected an operand")
}

@(test)
descent_do_block_reports_whole_block :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	text := "package p\nf :: proc() { if true do { _ = 1 } }\n"
	if !make_outline(t, text, &fixture) {return}
	messages: [8]diagnostic.Message
	message_text: [1024]u8
	nodes: [128]Descent_Node
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = message_text[:], nodes = nodes[:]}
	_ = descent_file(&state)
	testing.expect_value(t, state.message_count, 1)
	testing.expect_value(t, messages[0].message, "Syntax Error: Expected a normal statement rather than a block statement")
	view, _ := source.view(fixture.snapshot)
	testing.expect_value(t, view.text[int(messages[0].primary.start):int(messages[0].primary.end)], "{ _ = 1 }")
}

@(test)
descent_file_retains_aggregates_and_literals :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	text := "package p\nA :: struct { a: int, b: [3]int }\nU :: union { int, string }\nE :: enum { One, Two = 1 }\nf :: proc() { x := A{a = 1, b = {1, 2, 3}}; _ = x }\n"
	if !make_outline(t, text, &fixture) {return}
	messages: [8]diagnostic.Message
	message_text: [2048]u8
	nodes: [256]Descent_Node
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = message_text[:], nodes = nodes[:]}
	root := descent_file(&state)
	if !testing.expect(t, root != 0 && !state.capacity_exceeded) {return}
	testing.expect_value(t, state.message_count, 0)
	output: [256]syntax.Node
	stack: [256]Descent_Write_Frame
	count, ok := descent_write_nodes(&state, root, output[:], stack[:])
	if !testing.expect(t, ok) {return}
	tree, tree_error := syntax.create_tree(fixture.snapshot, state.tokens, output[:count], context.allocator)
	defer syntax.destroy_tree(&tree)
	testing.expect_value(t, tree_error, syntax.Error.None)
}

@(test)
descent_file_retains_directives_attributes_and_generics :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	text := "package p\n@(private=\"file\") x :: 1\nf :: proc($T: typeid, a: T) -> T { #bounds_check if true { return cast(T)a }; return a }\ng :: proc{f}\n"
	if !make_outline(t, text, &fixture) {return}
	messages: [8]diagnostic.Message
	message_text: [2048]u8
	nodes: [256]Descent_Node
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = message_text[:], nodes = nodes[:]}
	root := descent_file(&state)
	if !testing.expect(t, root != 0 && !state.capacity_exceeded) {return}
	testing.expect_value(t, state.message_count, 0)
	output: [256]syntax.Node
	stack: [256]Descent_Write_Frame
	count, ok := descent_write_nodes(&state, root, output[:], stack[:])
	if !testing.expect(t, ok) {return}
	tree, tree_error := syntax.create_tree(fixture.snapshot, state.tokens, output[:count], context.allocator)
	defer syntax.destroy_tree(&tree)
	testing.expect_value(t, tree_error, syntax.Error.None)
}

@(test)
descent_file_retains_foreign_declarations_and_labels :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	text := "package p\nforeign import c \"system:c\"\nforeign c { puts :: proc(s: cstring) -> i32 --- }\nThing :: struct { a: int }\nf :: proc() { t: Thing; using t; a = 1; outer: for { break outer } }\n"
	if !make_outline(t, text, &fixture) {return}
	messages: [8]diagnostic.Message
	message_text: [2048]u8
	nodes: [256]Descent_Node
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = message_text[:], nodes = nodes[:]}
	root := descent_file(&state)
	if !testing.expect(t, root != 0 && !state.capacity_exceeded) {return}
	testing.expect_value(t, state.message_count, 0)
	output: [256]syntax.Node
	stack: [256]Descent_Write_Frame
	count, ok := descent_write_nodes(&state, root, output[:], stack[:])
	if !testing.expect(t, ok) {return}
	tree, tree_error := syntax.create_tree(fixture.snapshot, state.tokens, output[:count], context.allocator)
	defer syntax.destroy_tree(&tree)
	testing.expect_value(t, tree_error, syntax.Error.None)
}

@(test)
descent_type_keeps_incomplete_unary_type_for_checking :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, "package p\nf :: proc(*) {}\n", &fixture) {return}
	messages: [8]diagnostic.Message
	message_text: [2048]u8
	nodes: [128]Descent_Node
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = message_text[:], nodes = nodes[:]}
	root := descent_file(&state)
	testing.expect(t, root != 0 && !state.capacity_exceeded)
	testing.expect_value(t, state.message_count, 0)
}

@(test)
descent_file_retains_switch_headers :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	text := "package p\nf :: proc(v: any) { switch value in v { case int: _ = value; case: } ; switch n := 1; n { case 1: }; for n := 1; x in v { _ = x } }\n"
	if !make_outline(t, text, &fixture) {return}
	messages: [8]diagnostic.Message
	message_text: [2048]u8
	nodes: [256]Descent_Node
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = message_text[:], nodes = nodes[:]}
	root := descent_file(&state)
	if !testing.expect(t, root != 0 && !state.capacity_exceeded) {return}
	testing.expect_value(t, state.message_count, 0)
	output: [256]syntax.Node
	stack: [256]Descent_Write_Frame
	count, ok := descent_write_nodes(&state, root, output[:], stack[:])
	if !testing.expect(t, ok) {return}
	tree, tree_error := syntax.create_tree(fixture.snapshot, state.tokens, output[:count], context.allocator)
	defer syntax.destroy_tree(&tree)
	testing.expect_value(t, tree_error, syntax.Error.None)
	type_switches, switches, range_loops := 0, 0, 0
	for node in output[:count] {
		if node.kind == .Type_Switch_Statement {type_switches += 1}
		if node.kind == .Switch_Statement {switches += 1}
		if node.kind == .Range_For_Statement {range_loops += 1}
	}
	testing.expect_value(t, type_switches, 1)
	testing.expect_value(t, switches, 1)
	testing.expect_value(t, range_loops, 1)
}

@(test)
descent_recovers_missing_for_binding_before_parsing_range :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	text := "package p\nf :: proc() { for in 0..<1 {} for n := 1; x in 0..<n {} }\n"
	if !make_outline(t, text, &fixture) {return}
	if !testing.expect_value(t, fixture.result.diagnostic_count, 1) {return}
	testing.expect_value(t, fixture.messages[0].message, "Syntax Error: Prefer 'for _ in' over 'for in'")
	testing.expect_value(t, fixture.messages[0].primary.start, u64(28))
	loops := 0
	for node in fixture.nodes[:fixture.result.node_count] {
		if node.kind == .Range_For_Statement {loops += 1}
	}
	testing.expect_value(t, loops, 2)
}

@(test)
descent_file_retains_parameter_prefixes_and_variadics :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	text := "package p\nf :: proc(using p: ^Thing, #any_int x: int, xs: ..int) { #unroll(2) for i in 0..<4 { _ = i } }\ng :: proc($T: typeid/int, x: T) {}\n"
	if !make_outline(t, text, &fixture) {return}
	messages: [8]diagnostic.Message
	message_text: [2048]u8
	nodes: [256]Descent_Node
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = message_text[:], nodes = nodes[:]}
	root := descent_file(&state)
	if !testing.expect(t, root != 0 && !state.capacity_exceeded) {return}
	testing.expect_value(t, state.message_count, 0)
	output: [256]syntax.Node
	stack: [256]Descent_Write_Frame
	count, ok := descent_write_nodes(&state, root, output[:], stack[:])
	if !testing.expect(t, ok) {return}
	tree, tree_error := syntax.create_tree(fixture.snapshot, state.tokens, output[:count], context.allocator)
	defer syntax.destroy_tree(&tree)
	testing.expect_value(t, tree_error, syntax.Error.None)
}

@(test)
descent_reports_policy_and_type_name_findings :: proc(t: ^testing.T) {
	Example :: struct {text, message, span: string}
	for example in ([?]Example{
		{"package p\nf :: proc() { #bounds_check #bounds_check {} }\n", "Syntax Error: #bounds_check has been applied multiple times", ""},
		{"package p\nf :: proc() { #partial #partial switch 1 {} }\n", "Syntax Error: #partial already applied to a switch statement", ""},
		{"package p\nf :: proc($_: int) {}\n", "Syntax Error: Invalid polymorphic type definition with a blank identifier", "_"},
		{"package p\nf :: proc($N, M: int) {}\n", "Syntax Error: Mixture of polymorphic and non-polymorphic identifiers", "M"},
		{"package p\nf :: proc() { _ = ++x }\n", "Syntax Error: Unary '++' operator is not supported", ""},
	}) {
		fixture: Outline_Fixture
		if make_outline(t, example.text, &fixture) {
			messages: [8]diagnostic.Message
			message_text: [2048]u8
			nodes: [128]Descent_Node
			state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = message_text[:], nodes = nodes[:]}
			_ = descent_file(&state)
			if testing.expect_value(t, state.message_count, 1) {
				testing.expect_value(t, messages[0].message, example.message)
				view, _ := source.view(fixture.snapshot)
				testing.expect_value(t, view.text[int(messages[0].primary.start):int(messages[0].primary.end)], example.span)
			}
		}
		source.destroy_snapshot(&fixture.snapshot)
	}
}

@(test)
descent_checks_when_declarations_and_attribute_attachments :: proc(t: ^testing.T) {
	Example :: struct {text, message, span: string}
	for example in ([?]Example{
		{"package p\nwhen true { x }\n", "Syntax Error: Only declarations are allowed at file scope, got expression statement", "x"},
		{"package p\n@cold when true {}\n", "Syntax Error: Expected a value or foreign declaration after an attribute, got when statement", "when true {}"},
		{"package p\nf :: proc() { @(cold); }\n", "Syntax Error: Expected a value or foreign declaration after an attribute, got empty statement", ";"},
	}) {
		fixture: Outline_Fixture
		if make_outline(t, example.text, &fixture) {
			messages: [8]diagnostic.Message
			message_text: [2048]u8
			nodes: [128]Descent_Node
			state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = message_text[:], nodes = nodes[:]}
			_ = descent_file(&state)
			if testing.expect_value(t, state.message_count, 1) {
				testing.expect_value(t, messages[0].message, example.message)
				view, _ := source.view(fixture.snapshot)
				testing.expect_value(t, view.text[int(messages[0].primary.start):int(messages[0].primary.end)], example.span)
			}
		}
		source.destroy_snapshot(&fixture.snapshot)
	}
}

@(test)
descent_type_rejects_non_type_operands :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, "package p\nT :: union {!}\n", &fixture) {return}
	messages: [8]diagnostic.Message
	message_text: [2048]u8
	nodes: [128]Descent_Node
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = message_text[:], nodes = nodes[:]}
	_ = descent_file(&state)
	testing.expect_value(t, state.message_count, 1)
	testing.expect_value(t, messages[0].message, "Syntax Error: Expected a type, got '!'")
}

@(test)
descent_type_directives_check_operand_shape :: proc(t: ^testing.T) {
	Example :: struct {text, message: string}
	for example in ([?]Example{
		{"package p\nT :: #simd []int\n", ""},
		{"package p\nT :: #simd int\n", "Syntax Error: Expected a fixed array type after #simd, got identifier"},
		{"package p\nf :: proc() { _ = #partial 1 }\n", "Syntax Error: Expected a compound literal after #partial, got basic literal"},
	}) {
		fixture: Outline_Fixture
		if make_outline(t, example.text, &fixture) {
			messages: [8]diagnostic.Message
			message_text: [2048]u8
			nodes: [128]Descent_Node
			state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = message_text[:], nodes = nodes[:]}
			_ = descent_file(&state)
			if example.message == "" {
				testing.expect_value(t, state.message_count, 0)
			} else if testing.expect_value(t, state.message_count, 1) {
				testing.expect_value(t, messages[0].message, example.message)
			}
		}
		source.destroy_snapshot(&fixture.snapshot)
	}
}

@(test)
descent_retains_file_using_declaration :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, "package p\nusing value: int\n", &fixture) {return}
	messages: [8]diagnostic.Message
	message_text: [2048]u8
	nodes: [128]Descent_Node
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = message_text[:], nodes = nodes[:]}
	root := descent_file(&state)
	if !testing.expect(t, root != 0 && !state.capacity_exceeded) {return}
	testing.expect_value(t, state.message_count, 0)
	output: [128]syntax.Node
	stack: [128]Descent_Write_Frame
	count, ok := descent_write_nodes(&state, root, output[:], stack[:])
	if !testing.expect(t, ok) {return}
	tree, tree_error := syntax.create_tree(fixture.snapshot, state.tokens, output[:count], context.allocator)
	defer syntax.destroy_tree(&tree)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	pkg, _ := syntax.first_child(tree, 1)
	decl, _ := syntax.next_sibling(tree, pkg)
	node, _ := syntax.node(tree, decl)
	testing.expect_value(t, node.kind, syntax.Kind.Value_Declaration)
	prefix, _ := syntax.first_child(tree, decl)
	prefix_node, _ := syntax.node(tree, prefix)
	testing.expect_value(t, prefix_node.kind, syntax.Kind.Operator)
}

@(test)
descent_procedure_type_does_not_consume_a_body :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, "package p\nf: proc() {}\n", &fixture) {return}
	messages: [8]diagnostic.Message
	message_text: [2048]u8
	nodes: [128]Descent_Node
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = message_text[:], nodes = nodes[:]}
	_ = descent_file(&state)
	testing.expect_value(t, state.message_count, 1)
	testing.expect_value(t, messages[0].message, "Syntax Error: Expected ';', got {")
}

@(test)
descent_reports_required_expression_and_aggregate_opening :: proc(t: ^testing.T) {
	Example :: struct {text, message: string}
	for example in ([?]Example{
		{"package p\nf :: proc() {switch == n {}}\n", "Syntax Error: Expected an operand"},
		{"package p\nT :: struct name {}\n", "Syntax Error: Expected '{' after struct, got 'identifier'"},
		{"package p\nT :: union name {}\n", "Syntax Error: Expected '{' after union, got 'identifier'"},
	}) {
		fixture: Outline_Fixture
		if make_outline(t, example.text, &fixture) {
			messages: [8]diagnostic.Message
			message_text: [2048]u8
			nodes: [128]Descent_Node
			state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = message_text[:], nodes = nodes[:]}
			_ = descent_file(&state)
			if testing.expect(t, state.message_count > 0) {
				testing.expect_value(t, messages[0].message, example.message)
			}
		}
		source.destroy_snapshot(&fixture.snapshot)
	}
}

@(test)
descent_accepts_multiline_constraints_and_diverging_results :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	text := "package p\n#assert(true)\nT :: struct($X: typeid)\nwhere size_of(X) > 0 {\nvalue: X,\n}\nf :: proc(x: int) -> !\nwhere x > 0\n{ for {} }\n"
	if !make_outline(t, text, &fixture) {return}
	messages: [8]diagnostic.Message
	message_text: [2048]u8
	nodes: [256]Descent_Node
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = message_text[:], nodes = nodes[:]}
	root := descent_file(&state)
	if !testing.expect(t, root != 0 && !state.capacity_exceeded) {return}
	testing.expect_value(t, state.message_count, 0)
	output: [256]syntax.Node
	stack: [256]Descent_Write_Frame
	count, ok := descent_write_nodes(&state, root, output[:], stack[:])
	if !testing.expect(t, ok) {return}
	tree, tree_error := syntax.create_tree(fixture.snapshot, state.tokens, output[:count], context.allocator)
	defer syntax.destroy_tree(&tree)
	testing.expect_value(t, tree_error, syntax.Error.None)
}

@(test)
descent_accepts_nested_membership_and_prefixed_aggregates :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	text := "package p\nT :: struct #align(align_of(uint)) {#subtype impl: ^Inner}\nf :: proc() {\nvalues := #sparse[Flag]int{.A = 1}\nfor 1 == 1 && (0 in {0, 1}) {return 0,}\n}\n"
	if !make_outline(t, text, &fixture) {return}
	messages: [8]diagnostic.Message
	message_text: [2048]u8
	nodes: [256]Descent_Node
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = message_text[:], nodes = nodes[:]}
	root := descent_file(&state)
	if !testing.expect(t, root != 0 && !state.capacity_exceeded) {return}
	testing.expect_value(t, state.message_count, 0)
	output: [256]syntax.Node
	stack: [256]Descent_Write_Frame
	count, ok := descent_write_nodes(&state, root, output[:], stack[:])
	if !testing.expect(t, ok) {return}
	tree, tree_error := syntax.create_tree(fixture.snapshot, state.tokens, output[:count], context.allocator)
	defer syntax.destroy_tree(&tree)
	testing.expect_value(t, tree_error, syntax.Error.None)
}

@(test)
descent_accepts_assembly_specs_instructions_and_groups :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	text := "package p\nf :: asm(a: int) -> (y: int) [a = %rax, #clobber %rbx, #volatile] {\n mov %rax, [a + %rcx*2]:int\n .done:\n ret\n}\ng :: asm { f where true }\n"
	if !make_outline(t, text, &fixture) {return}
	messages: [8]diagnostic.Message
	message_text: [2048]u8
	nodes: [256]Descent_Node
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = message_text[:], nodes = nodes[:]}
	root := descent_file(&state)
	if !testing.expect(t, root != 0 && !state.capacity_exceeded) {return}
	testing.expect_value(t, state.message_count, 0)
	output: [256]syntax.Node
	stack: [256]Descent_Write_Frame
	count, ok := descent_write_nodes(&state, root, output[:], stack[:])
	if !testing.expect(t, ok) {return}
	tree, tree_error := syntax.create_tree(fixture.snapshot, state.tokens, output[:count], context.allocator)
	defer syntax.destroy_tree(&tree)
	testing.expect_value(t, tree_error, syntax.Error.None)
}

@(test)
descent_reports_invalid_assembly_syntax :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	text := "package p\nf :: asm() [a] {}\ng :: asm() [#bad] {}\nh :: asm() { @ }\ni :: asm() { mov = }\nj :: asm {}\nk :: asm(x := 3) {}\n"
	if !make_outline(t, text, &fixture) {return}
	messages: [8]diagnostic.Message
	message_text: [2048]u8
	nodes: [256]Descent_Node
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = message_text[:], nodes = nodes[:]}
	_ = descent_file(&state)
	expected := [?]string{
		"Syntax Error: An asm specification must specify at least either a type or a value if the value is not tied",
		"Syntax Error: Expected #clobber, #preserve, #volatile, #align_stack, or #pure, got 'bad'",
		"Syntax Error: Expected an asm instruction, got '@'",
		"Syntax Error: Invalid asm operand, found '='",
		"Syntax Error: Expected a least 1 argument in an asm group",
		"Syntax Error: Default parameters are only allowed for procedures",
	}
	if testing.expect_value(t, state.message_count, len(expected)) {
		for message, index in expected {testing.expect_value(t, messages[index].message, message)}
	}
}

@(test)
descent_stops_at_nonadvancing_file_scope_statements :: proc(t: ^testing.T) {
	Example :: struct {text, message: string}
	for example in ([?]Example{
		{"package p\nx\nif true {}\n?\n", "Syntax Error: You cannot use an if statement in the file scope"},
		{"package p\nx\nfor {}\n?\n", "Syntax Error: You cannot use a for statement in the file scope"},
		{"package p\nx\nswitch {}\n?\n", "Syntax Error: You cannot use a switch statement in the file scope"},
		{"package p\nx\ndefer f()\n?\n", "Syntax Error: You cannot use a defer statement in the file scope"},
		{"package p\nx\n{}\n?\n", "Syntax Error: You cannot use a block statement in the file scope"},
	}) {
		fixture: Outline_Fixture
		if make_outline(t, example.text, &fixture) {
			messages: [8]diagnostic.Message
			message_text: [2048]u8
			nodes: [128]Descent_Node
			state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = message_text[:], nodes = nodes[:]}
			_ = descent_file(&state)
			if testing.expect_value(t, state.message_count, 1) {testing.expect_value(t, messages[0].message, example.message)}
			testing.expect(t, state.halted)
		}
		source.destroy_snapshot(&fixture.snapshot)
	}
}

@(test)
descent_recovers_declaration_terminators :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	text := "package p\nf :: proc() x: int) -> int { return 1 }\n"
	if !make_outline(t, text, &fixture) {return}
	messages: [8]diagnostic.Message
	message_text: [2048]u8
	nodes: [128]Descent_Node
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = message_text[:], nodes = nodes[:]}
	_ = descent_file(&state)
	expected := [?]string{
		"Syntax Error: Expected ';', got identifier",
		"Syntax Error: Expected ';', got return",
		"Syntax Error: You cannot use a return statement in the file scope",
		"Syntax Error: Expected a statement, got '}'",
		"Syntax Error: Only declarations are allowed at file scope, got expression statement",
	}
	if testing.expect_value(t, state.message_count, len(expected)) {
		for message, index in expected {testing.expect_value(t, messages[index].message, message)}
	}
}

@(test)
descent_reports_control_and_late_tag_errors :: proc(t: ^testing.T) {
	Example :: struct {text, message: string}
	for example in ([?]Example{
		{"package p\nf :: proc() { if x := 1 {} }\n", "Syntax Error: Expected 'boolean expression', found a simple statement."},
		{"package p\n#+foo\nx :: 1\n", "Syntax Error: Lines starting with #+ (file tags) are only allowed before the package line."},
		{"package p\nf :: proc() { else {} }\n", "Syntax Error: 'else' unattached to an 'if' statement"},
	}) {
		fixture: Outline_Fixture
		if make_outline(t, example.text, &fixture) {
			messages: [8]diagnostic.Message
			message_text: [2048]u8
			nodes: [128]Descent_Node
			state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = message_text[:], nodes = nodes[:]}
			_ = descent_file(&state)
			if testing.expect_value(t, state.message_count, 1) {testing.expect_value(t, messages[0].message, example.message)}
		}
		source.destroy_snapshot(&fixture.snapshot)
	}
}

@(test)
descent_checks_field_prefixes :: proc(t: ^testing.T) {
	Example :: struct {text, message: string}
	for example in ([?]Example{
		{"package p\nf :: proc(#no_alias #no_alias p: ^int) {}\n", "Syntax Error: Multiple '#no_alias' in this field list"},
		{"package p\nf :: proc(using a, b: int) {}\n", "Syntax Error: Cannot apply 'using' to more than one of the same type"},
		{"package p\nT :: struct(#no_alias N: int) {}\n", "Syntax Error: '#no_alias' is not allowed within this field list"},
		{"package p\nf :: proc(#unknown p: int) {}\n", "Syntax Error: Unknown prefix kind '#unknown'"},
	}) {
		fixture: Outline_Fixture
		if make_outline(t, example.text, &fixture) {
			messages: [8]diagnostic.Message
			message_text: [2048]u8
			nodes: [128]Descent_Node
			state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = message_text[:], nodes = nodes[:]}
			_ = descent_file(&state)
			if testing.expect_value(t, state.message_count, 1) {testing.expect_value(t, messages[0].message, example.message)}
		}
		source.destroy_snapshot(&fixture.snapshot)
	}
}

@(private="package")
descent_test_decode_convention :: proc(snapshot: source.Snapshot, token: lexer.Token, output: []u8) -> (int, bool) {
	spelling, error := lexer.spelling(snapshot, token)
	if error != .None {return 0, false}
	value := "odin" if spelling == "\"alias\"" else "bad"
	return copy(output, value), true
}

@(test)
descent_uses_injected_decoded_calling_conventions :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	text := "package p\nf :: proc \"alias\"() {}\ng :: proc \"bad\"() {}\n"
	if !make_outline(t, text, &fixture) {return}
	raw: [128]lexer.Token
	lex_messages: [8]diagnostic.Message
	lexed, error := lexer.scan(fixture.snapshot, raw[:], lex_messages[:])
	if !testing.expect_value(t, error, lexer.Error.None) {return}
	messages: [8]diagnostic.Message
	message_text: [2048]u8
	nodes: [128]Descent_Node
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], raw = raw[:lexed.token_count], decode_text = descent_test_decode_convention, messages = messages[:], text = message_text[:], nodes = nodes[:]}
	_ = descent_file(&state)
	if testing.expect_value(t, state.message_count, 1) {
		testing.expect_value(t, messages[0].message, "Syntax Error: Unknown procedure calling convention: '\"bad\"'")
	}
}

@(test)
descent_checks_call_policy_operands_and_expression_checks :: proc(t: ^testing.T) {
	Example :: struct {text, message: string}
	for example in ([?]Example{
		{"package p\nf :: proc() { #force_inline\n}\n", "Syntax Error: Expected an operand"},
		{"package p\nf :: proc() { _ = #force_inline 1 }\n", "Syntax Error: force_inline must be followed by a procedure literal or call, got basic literal"},
		{"package p\nf :: proc() { _ = #must_tail proc() {} }\n", "Syntax Error: '#must_call' can only be applied to a procedure call, not the procedure literal"},
		{"package p\nf :: proc() { _ = #force_inline #force_no_inline f() }\n", "Syntax Error: Cannot apply both '#force_inline' and '#force_no_inline' to a procedure call"},
		{"package p\nf :: proc() { _ = #bounds_check 1+2 }\n", "Syntax Error: #bounds_check may only be applied to the following statements: '{}', 'if', 'when', 'for', 'switch', 'return', 'defer', assignment, variable declaration"},
	}) {
		fixture: Outline_Fixture
		if make_outline(t, example.text, &fixture) {
			messages: [8]diagnostic.Message
			message_text: [2048]u8
			nodes: [128]Descent_Node
			state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = message_text[:], nodes = nodes[:]}
			_ = descent_file(&state)
			found := false
			for message in messages[:state.message_count] {
				if message.message == example.message {found = true}
			}
			testing.expectf(t, found, "missing %q for %q", example.message, example.text)
		}
		source.destroy_snapshot(&fixture.snapshot)
	}
}

@(test)
descent_checks_type_tags_and_field_tags :: proc(t: ^testing.T) {
	Example :: struct {text, message: string}
	for example in ([?]Example{
		{"package p\nf :: proc() #unknown {}\n", "Syntax Error: Unknown procedure type tag #unknown"},
		{"package p\nf :: proc() #bounds_check #bounds_check {}\n", "Syntax Error: Procedure tag already used: bounds_check"},
		{"package p\nf :: proc() #bounds_check #no_bounds_check {}\n", "Syntax Error: You cannot apply both #bounds_check and #no_bounds_check to a procedure"},
		{"package p\nf :: proc() #bounds_check\n", "Syntax Error: A procedure type cannot have suffix tags"},
		{"package p\nf :: proc() where true\n", "Syntax Error: 'where' clauses are not allowed on procedure types"},
		{"package p\nf :: proc(x: int `tag`)\n", "Syntax Error: Field tags are only allowed within structures"},
		{"package p\nT :: struct #unknown {}\n", "Syntax Error: Invalid struct tag '#unknown'"},
		{"package p\nT :: struct #min_field_align(1) #field_align(2) {}\n", "Syntax Error: Duplicate struct tag '#field_align'"},
		{"package p\nT :: union #no_nil #shared_nil {}\n", "Syntax Error: #shared_nil and #no_nil cannot be applied together"},
	}) {
		fixture: Outline_Fixture
		if make_outline(t, example.text, &fixture) {
			messages: [8]diagnostic.Message
			message_text: [2048]u8
			nodes: [128]Descent_Node
			state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = message_text[:], nodes = nodes[:]}
			_ = descent_file(&state)
			found := false
			for message in messages[:state.message_count] {
				if message.message == example.message {found = true}
			}
			testing.expectf(t, found, "missing %q for %q", example.message, example.text)
		}
		source.destroy_snapshot(&fixture.snapshot)
	}
}

@(test)
descent_checks_statement_operands_and_separators :: proc(t: ^testing.T) {
	Example :: struct {text, message: string}
	for example in ([?]Example{
		{"package p\nf :: proc() { a, b }\n", "Syntax Error: Expected 1 expression"},
		{"package p\nf :: proc() { if x := 1\nx > 0 {} }\n", "Syntax Error: Expected ';', got newline"},
		{"package p\nf :: proc() { a { } }\n", "Syntax Error: Expected ';', got {"},
		{"package p\nf :: proc() { f(..a, ..b) }\n", "Syntax Error: Positional arguments are not allowed after '..'"},
		{"package p\nf :: proc() { for a, b in values {} ; f(T{1}) }\n", ""},
	}) {
		fixture: Outline_Fixture
		if make_outline(t, example.text, &fixture) {
			messages: [8]diagnostic.Message
			message_text: [2048]u8
			nodes: [128]Descent_Node
			state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = message_text[:], nodes = nodes[:]}
			_ = descent_file(&state)
			found := state.message_count == 0 && example.message == ""
			for message in messages[:state.message_count] {
				if message.message == example.message {found = true}
			}
			testing.expectf(t, found, "missing %q for %q", example.message, example.text)
		}
		source.destroy_snapshot(&fixture.snapshot)
	}
}

@(test)
descent_checks_field_list_modes_and_type_separators :: proc(t: ^testing.T) {
	Example :: struct {text, message: string}
	for example in ([?]Example{
		{"package p\nT :: struct {x: int, string}\n", "Syntax Error: Expected ':' after field list, got '}'"},
		{"package p\nT :: struct {using A, B}\n", "Syntax Error: Cannot apply 'using' to more than one of the same type"},
		{"package p\nT :: bit_set[0..<8, u16]\n", "Syntax Error: Expected a semicolon, got a ,"},
		{"package p\nT :: struct {A, B}\nf :: proc(int, string) {}\n", ""},
	}) {
		fixture: Outline_Fixture
		if make_outline(t, example.text, &fixture) {
			messages: [8]diagnostic.Message
			message_text: [2048]u8
			nodes: [128]Descent_Node
			state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = message_text[:], nodes = nodes[:]}
			_ = descent_file(&state)
			found := state.message_count == 0 && example.message == ""
			for message in messages[:state.message_count] {
				if message.message == example.message {found = true}
			}
			testing.expectf(t, found, "missing %q for %q", example.message, example.text)
		}
		source.destroy_snapshot(&fixture.snapshot)
	}
}

@(test)
descent_recovers_postfix_and_nested_defer :: proc(t: ^testing.T) {
	Example :: struct {text, message: string}
	for example in ([?]Example{
		{"package p\nf :: proc() { defer #bounds_check return }\n", "Syntax Error: You cannot defer a return statement"},
		{"package p\nf :: proc(T: typeid/int) {}\n", "Syntax Error: Specialization of typeid is not allowed without polymorphic names"},
		{"package p\nf :: proc() { g() {} }\n", ""},
	}) {
		fixture: Outline_Fixture
		if make_outline(t, example.text, &fixture) {
			messages: [8]diagnostic.Message
			message_text: [2048]u8
			nodes: [128]Descent_Node
			state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = message_text[:], nodes = nodes[:]}
			_ = descent_file(&state)
			found := state.message_count == 0 && example.message == ""
			for message in messages[:state.message_count] {
				if message.message == example.message {found = true}
			}
			testing.expectf(t, found, "missing %q for %q", example.message, example.text)
		}
		source.destroy_snapshot(&fixture.snapshot)
	}
}

@(test)
descent_accepts_directed_types_in_local_declarations :: proc(t: ^testing.T) {
	fixture: Outline_Fixture
	defer source.destroy_snapshot(&fixture.snapshot)
	if !make_outline(t, "package p\nf :: proc() { a: #simd[4]u8; b: #soa[dynamic]int }\n", &fixture) {return}
	messages: [8]diagnostic.Message
	text: [1024]u8
	nodes: [128]Descent_Node
	state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = text[:], nodes = nodes[:]}
	_ = descent_file(&state)
	testing.expect_value(t, state.message_count, 0)
}

@(test)
descent_recovers_bad_operands_and_later_field_names :: proc(t: ^testing.T) {
	Example :: struct {text, message: string}
	for example in ([?]Example{
		{"package p\nf :: proc() { x := if true {1} else {2} }\n", "Syntax Error: Expected an operand"},
		{"package p\nf :: proc(x: int, a, #const b: int) {}\n", "Syntax Error: Expected 'identifier', got '#'"},
		{"package p\nforeign { #bounds_check X :: 1 }\n", "Syntax Error: #bounds_check may only be applied to a variable declaration, and not a constant value declaration"},
	}) {
		fixture: Outline_Fixture
		if make_outline(t, example.text, &fixture) {
			messages: [8]diagnostic.Message
			message_text: [2048]u8
			nodes: [128]Descent_Node
			state := Descent{snapshot = fixture.snapshot, tokens = fixture.tokens[:fixture.input.token_count], messages = messages[:], text = message_text[:], nodes = nodes[:]}
			_ = descent_file(&state)
			found := false
			for message in messages[:state.message_count] {
				if message.message == example.message {found = true}
			}
			testing.expectf(t, found, "missing %q for %q", example.message, example.text)
		}
		source.destroy_snapshot(&fixture.snapshot)
	}
}
