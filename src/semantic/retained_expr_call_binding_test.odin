package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_call_named_binding, m3expr_variadic_named_binding, and
// m3expr_c_vararg_named_binding and m3expr_anyint_named_binding.
@(test)
retained_wrapped_named_call_reports_duplicate :: proc(t: ^testing.T) {
	for example in ([?]struct {variadic, unknown, missing, c_vararg, any_int: bool}{
		{false, false, false, false, false}, {true, false, false, false, false}, {true, true, false, false, false},
		{true, false, true, false, false}, {true, true, true, false, false},
		{true, false, false, true, false}, {true, true, false, true, false},
		{true, false, true, true, false}, {true, true, true, true, false},
		{false, false, false, false, true}, {false, true, false, false, true},
		{false, false, true, false, true}, {false, true, true, false, true},
	}) {
		retained_named_binding_example(t, example.variadic, example.unknown, example.missing, example.c_vararg, example.any_int)
	}
}

@(private="package")
retained_named_binding_example :: proc(t: ^testing.T, variadic, unknown, missing, c_vararg, any_int: bool) {
	f: Retained_Builtin_Test
	if !retained_builtin_test_make(t, &f, "f()", .Identifier) {retained_builtin_test_destroy(&f); return}
	defer retained_builtin_test_destroy(&f)
	syntax.destroy_tree(&f.tree)
	source.destroy_snapshot(&f.snapshot)
	f.snapshot, _ = source.create_snapshot(1, "input", "(f)(a=x,z=(y))" if unknown else "(f)(a=x,a=(y))", context.allocator)
	tokens := [?]syntax.Token{
		{kind = .Open_Paren, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 2}},
		{kind = .Close_Paren, span = {1, 2, 3}}, {kind = .Open_Paren, span = {1, 3, 4}},
		{kind = .Identifier, span = {1, 4, 5}}, {kind = .Assign, span = {1, 5, 6}},
		{kind = .Identifier, span = {1, 6, 7}}, {kind = .Comma, span = {1, 7, 8}},
		{kind = .Identifier, span = {1, 8, 9}}, {kind = .Assign, span = {1, 9, 10}},
		{kind = .Open_Paren, span = {1, 10, 11}}, {kind = .Identifier, span = {1, 11, 12}},
		{kind = .Close_Paren, span = {1, 12, 13}}, {kind = .Close_Paren, span = {1, 13, 14}},
		{kind = .EOF, span = {1, 14, 14}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 14}, tokens = {0, 15}},
		{kind = .Call_Expression, parent = 1, span = {1, 0, 14}, tokens = {0, 14}},
		{kind = .Parenthesized_Expression, parent = 2, span = {1, 0, 3}, tokens = {0, 3}},
		{kind = .Identifier_Expression, parent = 3, span = {1, 1, 2}, tokens = {1, 2}},
		{kind = .Argument_List, parent = 2, span = {1, 3, 14}, tokens = {3, 14}},
		{kind = .Named_Argument, parent = 5, span = {1, 4, 7}, tokens = {4, 7}},
		{kind = .Identifier_Expression, parent = 6, span = {1, 4, 5}, tokens = {4, 5}},
		{kind = .Operator, parent = 6, span = {1, 5, 6}, tokens = {5, 6}},
		{kind = .Identifier_Expression, parent = 6, span = {1, 6, 7}, tokens = {6, 7}},
		{kind = .Named_Argument, parent = 5, span = {1, 8, 13}, tokens = {8, 13}},
		{kind = .Identifier_Expression, parent = 10, span = {1, 8, 9}, tokens = {8, 9}},
		{kind = .Operator, parent = 10, span = {1, 9, 10}, tokens = {9, 10}},
		{kind = .Parenthesized_Expression, parent = 10, span = {1, 10, 13}, tokens = {10, 13}},
		{kind = .Identifier_Expression, parent = 13, span = {1, 11, 12}, tokens = {11, 12}},
	}
	tree, tree_error := syntax.create_tree(f.snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	f.tree = tree
	universe, _ := artifact_scope(f.artifact, 0, .Universe)
	f.scope, _ = artifact_scope(f.artifact, universe, .Package)
	params, _ := artifact_scope(f.artifact, f.scope, .Block)
	results, _ := artifact_scope(f.artifact, f.scope, .Block)
	testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
	integer, _ := retained_typed_basic(f.artifact, .Int)
	boolean, _ := retained_typed_basic(f.artifact, .Bool)
	argument_type := integer
	if variadic {argument_type, _ = artifact_slice(f.artifact, integer)}
	if missing {testing.expect_value(t, retained_proc_add(f.artifact, params, results, false, "n", integer, {}), Error.None)}
	testing.expect_value(t, retained_proc_add(f.artifact, params, results, false, "a", argument_type, {}, any_int), Error.None)
	testing.expect_value(t, retained_proc_add(f.artifact, params, results, true, "", integer, {}), Error.None)
	index := -1
	if variadic {index = 1 if missing else 0}
	procedure, _ := retained_proc_type(f.artifact, params, results, "cdecl" if c_vararg else "contextless", index, c_vararg)
	data := (^Retained_Checker_Data)(f.checker)
	_, _ = retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
	_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = argument_type})
	_, _ = retained_universe_add(data, "y", .Variable, {mode = .Variable, type = boolean})
	messages: [2]diagnostic.Message
	buffer: [192]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
	input := retained_builtin_test_input(&f)
	input.diagnostics = &sink
	report: Uncovered_Report
	value, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.Invalid if missing else Addressing_Mode.Value)
	if !missing {testing.expect_value(t, value.type, integer)}
	testing.expect_value(t, value.diverges, false)
	if testing.expect_value(t, sink.message_count, 2 if missing else 1) {
		if missing {
			testing.expect_value(t, messages[0].primary, source.Span{1, 0, 14})
			testing.expect_value(t, messages[0].message, "Parameter 'n' of type 'int' is missing in procedure call")
		}
		binding_index := 1 if missing else 0
		testing.expect_value(t, messages[binding_index].primary, source.Span{1, 8, 13})
		expected := "No parameter named 'z' for this procedure type" if unknown else "Duplicate parameter 'a' in procedure call"
		testing.expect_value(t, messages[binding_index].message, expected)
	}
	if missing {
		sink.messages = messages[:1]
		sink.message_count, sink.text_count = 0, 0
		_, exhausted := check_retained_expression(input, &report)
		testing.expect_value(t, exhausted, Error.Exhausted)
		testing.expect_value(t, sink.message_count, 0)
		testing.expect_value(t, sink.text_count, 0)
	}
}
