package semantic

import "../diagnostic"
import "../literal"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(private="package")
retained_slice_test_number :: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (literal.Number, bool, Error) {
	numbers := (^Retained_Binary_Test_Numbers)(user_data)
	return numbers.left if token.span.start == 2 else numbers.right, true, .None
}

// Reference: m3expr_slice_bounds.
@(test)
retained_slice_reports_literal_fixed_bounds :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	scope, _ := artifact_scope(artifact, universe, .Package)
	description := target.windows_amd64()
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
	integer, _ := retained_typed_basic(artifact, .Int)
	array, _ := artifact_array(artifact, integer, 3)
	slice, _ := artifact_slice(artifact, integer)
	runtime_string, _ := retained_typed_basic(artifact, .String)
	data := (^Retained_Checker_Data)(checker)
	_, binding_error := retained_universe_add(data, "a", .Variable, {mode = .Variable, type = array})
	if !testing.expect_value(t, binding_error, Error.None) {return}
	_, binding_error = retained_universe_add(data, "d", .Variable, {mode = .Value, type = slice})
	if !testing.expect_value(t, binding_error, Error.None) {return}
	_, binding_error = retained_universe_add(data, "t", .Variable, {mode = .Value, type = runtime_string})
	if !testing.expect_value(t, binding_error, Error.None) {return}
	string_type, _ := retained_untyped_basic(artifact, .String)
	exact, exact_error := retained_store_exact(data, 0, exact_string("xyz"))
	if !testing.expect_value(t, exact_error, Error.None) {return}
	_, string_error := retained_universe_add(data, "s", .Constant, {mode = .Constant, type = string_type, exact = exact})
	if !testing.expect_value(t, string_error, Error.None) {return}
	one, two, four, five := [?]u8{1}, [?]u8{2}, [?]u8{4}, [?]u8{5}
	for example in ([?]struct {
		text: string,
		left, right: []u8,
		count: int,
		first, second: string,
		first_span, second_span: source.Span,
	}{
		{"a[5:4]", five[:], four[:], 2, "Index '5' is out of bounds range 0..=3, got 5", "Index '4' is out of bounds range 0..=3, got 4", {1, 2, 3}, {1, 4, 5}},
		{"s[5:4]", five[:], four[:], 2, "Index '5' is out of bounds range 0..=3, got 5", "Index '4' is out of bounds range 0..=3, got 4", {1, 2, 3}, {1, 4, 5}},
		{"a[4:1]", four[:], one[:], 2, "Index '4' is out of bounds range 0..=3, got 4", "Invalid slice indices: [3 > 1]", {1, 2, 3}, {1, 5, 6}},
		{"a[2:1]", two[:], one[:], 1, "Invalid slice indices: [2 > 1]", "", {1, 5, 6}, {}},
		{"d[2:1]", two[:], one[:], 1, "Invalid slice indices: [2 > 1]", "", {1, 5, 6}, {}},
		{"t[2:1]", two[:], one[:], 1, "Invalid slice indices: [2 > 1]", "", {1, 5, 6}, {}},
		{"a[1:2]", one[:], two[:], 0, "", "", {}, {}},
	}) {
		snapshot, source_error := source.create_snapshot(1, "input", example.text, context.allocator)
		if !testing.expect_value(t, source_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Bracket, span = {1, 1, 2}},
			{kind = .Integer, span = {1, 2, 3}}, {kind = .Colon, span = {1, 3, 4}},
			{kind = .Integer, span = {1, 4, 5}}, {kind = .Close_Bracket, span = {1, 5, 6}},
			{kind = .EOF, span = {1, 6, 6}},
		}

		// Reference: m3expr_slice_bounds.
		@(test)
		retained_slice_reports_named_and_wrapped_bounds :: proc(t: ^testing.T) {
			artifact, artifact_error := create_artifact(context.allocator)
			if !testing.expect_value(t, artifact_error, Error.None) {return}
			defer destroy_artifact(&artifact)
			checker, checker_error := create_retained_checker(artifact, context.allocator)
			if !testing.expect_value(t, checker_error, Error.None) {return}
			defer destroy_retained_checker(&checker)
			universe, _ := artifact_scope(artifact, 0, .Universe)
			scope, _ := artifact_scope(artifact, universe, .Package)
			description := target.windows_amd64()
			if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
			integer, _ := retained_typed_basic(artifact, .Int)
			array, _ := artifact_array(artifact, integer, 3)
			data := (^Retained_Checker_Data)(checker)
			_, binding_error := retained_universe_add(data, "a", .Variable, {mode = .Variable, type = array})
			if !testing.expect_value(t, binding_error, Error.None) {return}
			for binding in ([?]struct {name, number: string}{{"k", "5"}, {"j", "1"}}) {
				exact, exact_error := retained_store_exact(data, 0, exact_test_int(binding.number))
				if !testing.expect_value(t, exact_error, Error.None) {return}
				_, add_error := retained_universe_add(data, binding.name, .Constant, {mode = .Constant, type = integer, exact = exact})
				if !testing.expect_value(t, add_error, Error.None) {return}
			}
			for wrapped in ([2]bool{false, true}) {
				text := "a[(k):(j)]" if wrapped else "a[k:j]"
				snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
				if !testing.expect_value(t, source_error, source.Error.None) {return}
				defer source.destroy_snapshot(&snapshot)
				bare_tokens := [?]syntax.Token{
					{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Bracket, span = {1, 1, 2}},
					{kind = .Identifier, span = {1, 2, 3}}, {kind = .Colon, span = {1, 3, 4}},
					{kind = .Identifier, span = {1, 4, 5}}, {kind = .Close_Bracket, span = {1, 5, 6}},
					{kind = .EOF, span = {1, 6, 6}},
				}
				bare_nodes := [?]syntax.Node{
					{kind = .File, span = {1, 0, 6}, tokens = {0, 7}},
					{kind = .Slice_Expression, parent = 1, span = {1, 0, 6}, tokens = {0, 6}},
					{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
					{kind = .Subscript, parent = 2, span = {1, 1, 6}, tokens = {1, 6}},
					{kind = .Identifier_Expression, parent = 4, span = {1, 2, 3}, tokens = {2, 3}},
					{kind = .Operator, parent = 4, span = {1, 3, 4}, tokens = {3, 4}},
					{kind = .Identifier_Expression, parent = 4, span = {1, 4, 5}, tokens = {4, 5}},
				}
				wrapped_tokens := [?]syntax.Token{
					{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Bracket, span = {1, 1, 2}},
					{kind = .Open_Paren, span = {1, 2, 3}}, {kind = .Identifier, span = {1, 3, 4}},
					{kind = .Close_Paren, span = {1, 4, 5}}, {kind = .Colon, span = {1, 5, 6}},
					{kind = .Open_Paren, span = {1, 6, 7}}, {kind = .Identifier, span = {1, 7, 8}},
					{kind = .Close_Paren, span = {1, 8, 9}}, {kind = .Close_Bracket, span = {1, 9, 10}},
					{kind = .EOF, span = {1, 10, 10}},
				}
				wrapped_nodes := [?]syntax.Node{
					{kind = .File, span = {1, 0, 10}, tokens = {0, 11}},
					{kind = .Slice_Expression, parent = 1, span = {1, 0, 10}, tokens = {0, 10}},
					{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
					{kind = .Subscript, parent = 2, span = {1, 1, 10}, tokens = {1, 10}},
					{kind = .Parenthesized_Expression, parent = 4, span = {1, 2, 5}, tokens = {2, 5}},
					{kind = .Identifier_Expression, parent = 5, span = {1, 3, 4}, tokens = {3, 4}},
					{kind = .Operator, parent = 4, span = {1, 5, 6}, tokens = {5, 6}},
					{kind = .Parenthesized_Expression, parent = 4, span = {1, 6, 9}, tokens = {6, 9}},
					{kind = .Identifier_Expression, parent = 8, span = {1, 7, 8}, tokens = {7, 8}},
				}
				tokens := wrapped_tokens[:] if wrapped else bare_tokens[:]
				nodes := wrapped_nodes[:] if wrapped else bare_nodes[:]
				tree, tree_error := syntax.create_tree(snapshot, tokens, nodes, context.allocator)
				if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
				defer syntax.destroy_tree(&tree)
				messages: [2]diagnostic.Message
				text_buffer: [256]u8
				sink := Retained_Diagnostic_Sink{messages = messages[:], text = text_buffer[:]}
				input := Retained_Check_Input{
					checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
					description = description, scratch = context.allocator, diagnostics = &sink,
				}
				report: Uncovered_Report
				_, error := check_retained_expression(input, &report)
				testing.expect_value(t, error, Error.Uncovered_Construct)
				if testing.expect_value(t, sink.message_count, 2) {
					testing.expect_value(t, messages[0].message, "Index '(k)' is out of bounds range 0..=3, got 5" if wrapped else "Index 'k' is out of bounds range 0..=3, got 5")
					testing.expect_value(t, messages[0].primary, source.Span{1, 2, 5} if wrapped else source.Span{1, 2, 3})
					testing.expect_value(t, messages[1].message, "Invalid slice indices: [3 > 1]")
					testing.expect_value(t, messages[1].primary, source.Span{1, 9, 10} if wrapped else source.Span{1, 5, 6})
				}
			}
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 6}, tokens = {0, 7}},
			{kind = .Slice_Expression, parent = 1, span = {1, 0, 6}, tokens = {0, 6}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Subscript, parent = 2, span = {1, 1, 6}, tokens = {1, 6}},
			{kind = .Literal_Expression, parent = 4, span = {1, 2, 3}, tokens = {2, 3}},
			{kind = .Operator, parent = 4, span = {1, 3, 4}, tokens = {3, 4}},
			{kind = .Literal_Expression, parent = 4, span = {1, 4, 5}, tokens = {4, 5}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		numbers := Retained_Binary_Test_Numbers{
			left = {kind = .Integer, base = 10, digits = example.left},
			right = {kind = .Integer, base = 10, digits = example.right},
		}
		messages: [2]diagnostic.Message
		text_buffer: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text_buffer[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator, diagnostics = &sink,
			number_reader = {user_data = &numbers, decode = retained_slice_test_number},
		}
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		if example.count == 0 {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, value.mode, Addressing_Mode.Value)
		} else {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		}
		if testing.expect_value(t, sink.message_count, example.count) && example.count > 0 {
			testing.expect_value(t, messages[0].message, example.first)
			testing.expect_value(t, messages[0].primary, example.first_span)
			if example.count > 1 {
				testing.expect_value(t, messages[1].message, example.second)
				testing.expect_value(t, messages[1].primary, example.second_span)
				sink.message_count, sink.text_count = 0, 0
				sink.messages = messages[:1]
				_, capacity_error := check_retained_expression(input, &report)
				testing.expect_value(t, capacity_error, Error.Exhausted)
				testing.expect_value(t, sink.message_count, 0)
				testing.expect_value(t, sink.text_count, 0)
			}
		}
	}
}
