package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_variadic_named_conflict.
@(test)
retained_variadic_named_conflict_reports_call_and_invalid_result :: proc(t: ^testing.T) {
	for wrapped in ([2]bool{false, true}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, "f()", .Identifier) {retained_builtin_test_destroy(&f); return}
		syntax.destroy_tree(&f.tree)
		source.destroy_snapshot(&f.snapshot)
		f.snapshot, _ = source.create_snapshot(1, "input", "(f)((x),a=(y))" if wrapped else "f(x,a=y)", context.allocator)
		bare_tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
			{kind = .Identifier, span = {1, 2, 3}}, {kind = .Comma, span = {1, 3, 4}},
			{kind = .Identifier, span = {1, 4, 5}}, {kind = .Assign, span = {1, 5, 6}},
			{kind = .Identifier, span = {1, 6, 7}}, {kind = .Close_Paren, span = {1, 7, 8}},
			{kind = .EOF, span = {1, 8, 8}},
		}
		bare_nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 8}, tokens = {0, 9}},
			{kind = .Call_Expression, parent = 1, span = {1, 0, 8}, tokens = {0, 8}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Argument_List, parent = 2, span = {1, 1, 8}, tokens = {1, 8}},
			{kind = .Identifier_Expression, parent = 4, span = {1, 2, 3}, tokens = {2, 3}},
			{kind = .Named_Argument, parent = 4, span = {1, 4, 7}, tokens = {4, 7}},
			{kind = .Identifier_Expression, parent = 6, span = {1, 4, 5}, tokens = {4, 5}},
			{kind = .Operator, parent = 6, span = {1, 5, 6}, tokens = {5, 6}},
			{kind = .Identifier_Expression, parent = 6, span = {1, 6, 7}, tokens = {6, 7}},
		}
		wrapped_tokens := [?]syntax.Token{
			{kind = .Open_Paren, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 2}},
			{kind = .Close_Paren, span = {1, 2, 3}}, {kind = .Open_Paren, span = {1, 3, 4}},
			{kind = .Open_Paren, span = {1, 4, 5}}, {kind = .Identifier, span = {1, 5, 6}},
			{kind = .Close_Paren, span = {1, 6, 7}}, {kind = .Comma, span = {1, 7, 8}},
			{kind = .Identifier, span = {1, 8, 9}}, {kind = .Assign, span = {1, 9, 10}},
			{kind = .Open_Paren, span = {1, 10, 11}}, {kind = .Identifier, span = {1, 11, 12}},
			{kind = .Close_Paren, span = {1, 12, 13}}, {kind = .Close_Paren, span = {1, 13, 14}},
			{kind = .EOF, span = {1, 14, 14}},
		}
		wrapped_nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 14}, tokens = {0, 15}},
			{kind = .Call_Expression, parent = 1, span = {1, 0, 14}, tokens = {0, 14}},
			{kind = .Parenthesized_Expression, parent = 2, span = {1, 0, 3}, tokens = {0, 3}},
			{kind = .Identifier_Expression, parent = 3, span = {1, 1, 2}, tokens = {1, 2}},
			{kind = .Argument_List, parent = 2, span = {1, 3, 14}, tokens = {3, 14}},
			{kind = .Parenthesized_Expression, parent = 5, span = {1, 4, 7}, tokens = {4, 7}},
			{kind = .Identifier_Expression, parent = 6, span = {1, 5, 6}, tokens = {5, 6}},
			{kind = .Named_Argument, parent = 5, span = {1, 8, 13}, tokens = {8, 13}},
			{kind = .Identifier_Expression, parent = 8, span = {1, 8, 9}, tokens = {8, 9}},
			{kind = .Operator, parent = 8, span = {1, 9, 10}, tokens = {9, 10}},
			{kind = .Parenthesized_Expression, parent = 8, span = {1, 10, 13}, tokens = {10, 13}},
			{kind = .Identifier_Expression, parent = 11, span = {1, 11, 12}, tokens = {11, 12}},
		}
		f.tree, _ = syntax.create_tree(f.snapshot, wrapped_tokens[:] if wrapped else bare_tokens[:],
		                                wrapped_nodes[:] if wrapped else bare_nodes[:], context.allocator)
		universe, _ := artifact_scope(f.artifact, 0, .Universe)
		f.scope, _ = artifact_scope(f.artifact, universe, .Package)
		testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
		integer, _ := retained_typed_basic(f.artifact, .Int)
		slice, _ := artifact_slice(f.artifact, integer)
		params, _ := artifact_scope(f.artifact, f.scope, .Block)
		results, _ := artifact_scope(f.artifact, f.scope, .Block)
		_ = retained_proc_add(f.artifact, params, results, false, "a", slice, {})
		_ = retained_proc_add(f.artifact, params, results, true, "", integer, {})
		procedure, _ := retained_proc_type(f.artifact, params, results, "contextless", 0)
		data := (^Retained_Checker_Data)(f.checker)
		_, _ = retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = integer})
		_, _ = retained_universe_add(data, "y", .Variable, {mode = .Variable, type = slice})
		messages: [1]diagnostic.Message
		buffer: [192]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
		input := retained_builtin_test_input(&f)
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].primary, source.Span{1, 0, 14} if wrapped else source.Span{1, 0, 8})
			testing.expect_value(t, messages[0].message, "Variadic parameters already handled with a named argument 'a' in procedure call")
		}
		input.diagnostics = nil
		_, no_sink_error := check_retained_expression(input, &report)
		testing.expect_value(t, no_sink_error, Error.Uncovered_Construct)
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3expr_variadic_named_conflict.
@(test)
retained_variadic_spread_named_conflict_rolls_back_findings :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	if !retained_builtin_test_make(t, &f, "f()", .Identifier) {retained_builtin_test_destroy(&f); return}
	defer retained_builtin_test_destroy(&f)
	syntax.destroy_tree(&f.tree)
	source.destroy_snapshot(&f.snapshot)
	f.snapshot, _ = source.create_snapshot(1, "input", "f(..x,a=x,a=x)", context.allocator)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
		{kind = .Range, span = {1, 2, 4}}, {kind = .Identifier, span = {1, 4, 5}},
		{kind = .Comma, span = {1, 5, 6}}, {kind = .Identifier, span = {1, 6, 7}},
		{kind = .Assign, span = {1, 7, 8}}, {kind = .Identifier, span = {1, 8, 9}},
		{kind = .Comma, span = {1, 9, 10}}, {kind = .Identifier, span = {1, 10, 11}},
		{kind = .Assign, span = {1, 11, 12}}, {kind = .Identifier, span = {1, 12, 13}},
		{kind = .Close_Paren, span = {1, 13, 14}}, {kind = .EOF, span = {1, 14, 14}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 14}, tokens = {0, 14}},
		{kind = .Call_Expression, parent = 1, span = {1, 0, 14}, tokens = {0, 13}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Argument_List, parent = 2, span = {1, 1, 14}, tokens = {1, 13}},
		{kind = .Spread_Argument, parent = 4, span = {1, 2, 5}, tokens = {2, 4}},
		{kind = .Operator, parent = 5, span = {1, 2, 4}, tokens = {2, 3}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 4, 5}, tokens = {3, 4}},
		{kind = .Named_Argument, parent = 4, span = {1, 6, 9}, tokens = {5, 8}},
		{kind = .Identifier_Expression, parent = 8, span = {1, 6, 7}, tokens = {5, 6}},
		{kind = .Operator, parent = 8, span = {1, 7, 8}, tokens = {6, 7}},
		{kind = .Identifier_Expression, parent = 8, span = {1, 8, 9}, tokens = {7, 8}},
		{kind = .Named_Argument, parent = 4, span = {1, 10, 13}, tokens = {9, 12}},
		{kind = .Identifier_Expression, parent = 12, span = {1, 10, 11}, tokens = {9, 10}},
		{kind = .Operator, parent = 12, span = {1, 11, 12}, tokens = {10, 11}},
		{kind = .Identifier_Expression, parent = 12, span = {1, 12, 13}, tokens = {11, 12}},
	}
	f.tree, _ = syntax.create_tree(f.snapshot, tokens[:], nodes[:], context.allocator)
	universe, _ := artifact_scope(f.artifact, 0, .Universe)
	f.scope, _ = artifact_scope(f.artifact, universe, .Package)
	testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
	integer, _ := retained_typed_basic(f.artifact, .Int)
	slice, _ := artifact_slice(f.artifact, integer)
	params, _ := artifact_scope(f.artifact, f.scope, .Block)
	results, _ := artifact_scope(f.artifact, f.scope, .Block)
	_ = retained_proc_add(f.artifact, params, results, false, "a", slice, {})
	procedure, _ := retained_proc_type(f.artifact, params, results, "contextless", 0)
	data := (^Retained_Checker_Data)(f.checker)
	_, _ = retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
	_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = slice})
	messages: [2]diagnostic.Message
	buffer: [192]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
	input := retained_builtin_test_input(&f)
	input.diagnostics = &sink
	report: Uncovered_Report
	result, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
	if testing.expect_value(t, sink.message_count, 2) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 0, 14})
		testing.expect_value(t, messages[0].message, "Variadic parameters already handled with a named argument 'a' in procedure call")
		testing.expect_value(t, messages[1].primary, source.Span{1, 10, 13})
		testing.expect_value(t, messages[1].message, "Duplicate parameter 'a' in procedure call")
	}
	sink.messages = messages[:1]
	sink.message_count, sink.text_count = 0, 0
	_, exhausted := check_retained_expression(input, &report)
	testing.expect_value(t, exhausted, Error.Exhausted)
	testing.expect_value(t, sink.message_count, 0)
	testing.expect_value(t, sink.text_count, 0)
}
