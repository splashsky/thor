package semantic

import "../syntax"
import "../source"
import "../target"
import "../diagnostic"
import "core:testing"

// Reference: m3expr_multi_return_calls.
@(test)
retained_procedure_call_unpacks_one_result_tuple :: proc(t: ^testing.T) {
	for example in ([?]struct {second_boolean, result, extra, covered, diverging, optional, different_first, any_int: bool}{
		{true, true, false, true, false, false, false, false},
		{true, false, false, true, false, false, false, false},
		{false, true, false, false, false, false, false, false},
		{true, true, true, false, false, false, false, false},
		{true, false, false, true, true, false, false, false},
		{true, true, false, true, false, true, false, false},
		{true, false, false, true, false, false, true, true},
		{true, false, false, false, false, false, true, false},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, "f()", .Identifier) {
			retained_builtin_test_destroy(&f)
			return
		}
		syntax.destroy_tree(&f.tree)
		source.destroy_snapshot(&f.snapshot)
		snapshot, snapshot_error := source.create_snapshot(1, "input", "f(g())", context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {
			retained_builtin_test_destroy(&f)
			return
		}
		f.snapshot = snapshot
		tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}},
			{kind = .Open_Paren, span = {1, 1, 2}, origin = 1},
			{kind = .Identifier, span = {1, 2, 3}, origin = 2},
			{kind = .Open_Paren, span = {1, 3, 4}, origin = 3},
			{kind = .Close_Paren, span = {1, 4, 5}, origin = 4},
			{kind = .Close_Paren, span = {1, 5, 6}, origin = 5},
			{kind = .EOF, span = {1, 6, 6}, origin = 6},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 6}, tokens = {0, 7}},
			{kind = .Call_Expression, parent = 1, span = {1, 0, 6}, tokens = {0, 6}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Argument_List, parent = 2, span = {1, 1, 6}, tokens = {1, 6}},
			{kind = .Call_Expression, parent = 4, span = {1, 2, 5}, tokens = {2, 5}},
			{kind = .Identifier_Expression, parent = 5, span = {1, 2, 3}, tokens = {2, 3}},
			{kind = .Argument_List, parent = 5, span = {1, 3, 5}, tokens = {3, 5}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {
			retained_builtin_test_destroy(&f)
			return
		}
		f.tree = tree
		universe, _ := artifact_scope(f.artifact, 0, .Universe)
		f.scope, _ = artifact_scope(f.artifact, universe, .Package)
		testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
		integer, _ := retained_typed_basic(f.artifact, .I32)
		boolean, _ := retained_typed_basic(f.artifact, .Bool)
		params, _ := artifact_scope(f.artifact, f.scope, .Block)
		results, _ := artifact_scope(f.artifact, f.scope, .Block)
		testing.expect_value(t, retained_proc_add(f.artifact, params, results, false, "x", integer, {}, example.any_int), Error.None)
		testing.expect_value(t, retained_proc_add(f.artifact, params, results, false, "y", boolean, {}), Error.None)
		if example.result {
			testing.expect_value(t, retained_proc_add(f.artifact, params, results, true, "", integer, {}), Error.None)
		}
		optional := Retained_Proc_Optional.None
		if example.optional {
			testing.expect_value(t, retained_proc_add(f.artifact, params, results, true, "", boolean, {}), Error.None)
			optional = .Boolean
		}
		procedure, _ := retained_proc_type(f.artifact, params, results, "contextless", diverging = example.diverging, optional = optional)
		inner_params, _ := artifact_scope(f.artifact, f.scope, .Block)
		inner_results, _ := artifact_scope(f.artifact, f.scope, .Block)
		first := integer
		if example.different_first {first, _ = retained_typed_basic(f.artifact, .I8)}
		testing.expect_value(t, retained_proc_add(f.artifact, inner_params, inner_results, true, "first", first, {}), Error.None)
		second := boolean if example.second_boolean else integer
		testing.expect_value(t, retained_proc_add(f.artifact, inner_params, inner_results, true, "second", second, {}), Error.None)
		if example.extra {
			testing.expect_value(t, retained_proc_add(f.artifact, inner_params, inner_results, true, "third", integer, {}), Error.None)
		}
		inner, _ := retained_proc_type(f.artifact, inner_params, inner_results, "contextless")
		data := (^Retained_Checker_Data)(f.checker)
		_, _ = retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
		_, _ = retained_universe_add(data, "g", .Variable, {mode = .Value, type = inner})
		input := retained_builtin_test_input(&f)
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		if example.covered {
			testing.expect_value(t, error, Error.None)
			mode := Addressing_Mode.Optional_Ok if example.optional else Addressing_Mode.Value if example.result else Addressing_Mode.No_Value
			testing.expect_value(t, value.mode, mode)
			testing.expect_value(t, value.diverges, example.diverging)
			if example.result {testing.expect_value(t, value.type, integer)}
		} else {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		}
		retained_builtin_test_destroy(&f)
	}
}

@(test)
retained_builtin_callee_requires_resolved_alias_identity :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	if !retained_builtin_test_make(t, &f, "f()", .Identifier) {
		retained_builtin_test_destroy(&f)
		return
	}


	defer retained_builtin_test_destroy(&f)
	input := retained_builtin_test_input(&f)
	report: Uncovered_Report
	callee := Retained_Operand{mode = .Builtin, builtin = Builtin_ID(Builtin_Kind.Expand_Values)}
	testing.expect_value(t, retained_check_builtin_callee(input, &report, callee, 4), Error.Uncovered_Construct)
	callee.builtin = Builtin_ID(Builtin_Kind.Len)
	testing.expect_value(t, retained_check_builtin_callee(input, &report, callee, 4), Error.None)
}

// Reference: m3expr_call_partial.
@(test)
retained_partial_calls_expand_tuple_before_reporting_missing :: proc(t: ^testing.T) {
	for wrapped in ([2]bool{false, true}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, "f()", .Identifier) {retained_builtin_test_destroy(&f); return}
		syntax.destroy_tree(&f.tree)
		source.destroy_snapshot(&f.snapshot)
		text := "(f)((g()))" if wrapped else "f(g())"
		f.snapshot, _ = source.create_snapshot(1, "input", text, context.allocator)
		bare_tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
			{kind = .Identifier, span = {1, 2, 3}}, {kind = .Open_Paren, span = {1, 3, 4}},
			{kind = .Close_Paren, span = {1, 4, 5}}, {kind = .Close_Paren, span = {1, 5, 6}},
			{kind = .EOF, span = {1, 6, 6}},
		}


		bare_nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 6}, tokens = {0, 7}},
			{kind = .Call_Expression, parent = 1, span = {1, 0, 6}, tokens = {0, 6}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Argument_List, parent = 2, span = {1, 1, 6}, tokens = {1, 6}},
			{kind = .Call_Expression, parent = 4, span = {1, 2, 5}, tokens = {2, 5}},
			{kind = .Identifier_Expression, parent = 5, span = {1, 2, 3}, tokens = {2, 3}},
			{kind = .Argument_List, parent = 5, span = {1, 3, 5}, tokens = {3, 5}},
		}
		wrapped_tokens := [?]syntax.Token{
			{kind = .Open_Paren, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 2}},
			{kind = .Close_Paren, span = {1, 2, 3}}, {kind = .Open_Paren, span = {1, 3, 4}},
			{kind = .Open_Paren, span = {1, 4, 5}}, {kind = .Identifier, span = {1, 5, 6}},
			{kind = .Open_Paren, span = {1, 6, 7}}, {kind = .Close_Paren, span = {1, 7, 8}},
			{kind = .Close_Paren, span = {1, 8, 9}}, {kind = .Close_Paren, span = {1, 9, 10}},
			{kind = .EOF, span = {1, 10, 10}},
		}
		wrapped_nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 10}, tokens = {0, 11}},
			{kind = .Call_Expression, parent = 1, span = {1, 0, 10}, tokens = {0, 10}},
			{kind = .Parenthesized_Expression, parent = 2, span = {1, 0, 3}, tokens = {0, 3}},
			{kind = .Identifier_Expression, parent = 3, span = {1, 1, 2}, tokens = {1, 2}},
			{kind = .Argument_List, parent = 2, span = {1, 3, 10}, tokens = {3, 10}},
			{kind = .Parenthesized_Expression, parent = 5, span = {1, 4, 9}, tokens = {4, 9}},
			{kind = .Call_Expression, parent = 6, span = {1, 5, 8}, tokens = {5, 8}},
			{kind = .Identifier_Expression, parent = 7, span = {1, 5, 6}, tokens = {5, 6}},
			{kind = .Argument_List, parent = 7, span = {1, 6, 8}, tokens = {6, 8}},
		}
		tokens := wrapped_tokens[:] if wrapped else bare_tokens[:]
		nodes := wrapped_nodes[:] if wrapped else bare_nodes[:]
		tree, tree_error := syntax.create_tree(f.snapshot, tokens, nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {retained_builtin_test_destroy(&f); return}
		f.tree = tree
		universe, _ := artifact_scope(f.artifact, 0, .Universe)
		f.scope, _ = artifact_scope(f.artifact, universe, .Package)
		testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
		integer, _ := retained_typed_basic(f.artifact, .Int)
		params, _ := artifact_scope(f.artifact, f.scope, .Block)
		results, _ := artifact_scope(f.artifact, f.scope, .Block)
		for name in ([3]string{"a", "b", "c"}) {
			testing.expect_value(t, retained_proc_add(f.artifact, params, results, false, name, integer, {}), Error.None)
		}
		procedure, _ := retained_proc_type(f.artifact, params, results, "contextless")
		inner_params, _ := artifact_scope(f.artifact, f.scope, .Block)
		inner_results, _ := artifact_scope(f.artifact, f.scope, .Block)
		for _ in 0..<2 {
			testing.expect_value(t, retained_proc_add(f.artifact, inner_params, inner_results, true, "", integer, {}), Error.None)
		}
		inner, _ := retained_proc_type(f.artifact, inner_params, inner_results, "contextless")
		data := (^Retained_Checker_Data)(f.checker)
		_, _ = retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
		_, _ = retained_universe_add(data, "g", .Variable, {mode = .Value, type = inner})
		messages: [1]diagnostic.Message
		buffer: [192]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
		input := retained_builtin_test_input(&f)
		input.diagnostics = &sink
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].primary, source.Span{1, 0, 10} if wrapped else source.Span{1, 0, 6})
			testing.expect_value(t, messages[0].message, "Parameter 'c' of type 'int' is missing in procedure call")
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3expr_call_partial.
@(test)
retained_call_expands_tuple_after_positional_value :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	if !retained_builtin_test_make(t, &f, "f()", .Identifier) {retained_builtin_test_destroy(&f); return}
	defer retained_builtin_test_destroy(&f)
	syntax.destroy_tree(&f.tree)
	source.destroy_snapshot(&f.snapshot)
	f.snapshot, _ = source.create_snapshot(1, "input", "f(x,g())", context.allocator)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
		{kind = .Identifier, span = {1, 2, 3}}, {kind = .Comma, span = {1, 3, 4}},
		{kind = .Identifier, span = {1, 4, 5}}, {kind = .Open_Paren, span = {1, 5, 6}},
		{kind = .Close_Paren, span = {1, 6, 7}}, {kind = .Close_Paren, span = {1, 7, 8}},
		{kind = .EOF, span = {1, 8, 8}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 8}, tokens = {0, 9}},
		{kind = .Call_Expression, parent = 1, span = {1, 0, 8}, tokens = {0, 8}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Argument_List, parent = 2, span = {1, 1, 8}, tokens = {1, 8}},
		{kind = .Identifier_Expression, parent = 4, span = {1, 2, 3}, tokens = {2, 3}},
		{kind = .Call_Expression, parent = 4, span = {1, 4, 7}, tokens = {4, 7}},
		{kind = .Identifier_Expression, parent = 6, span = {1, 4, 5}, tokens = {4, 5}},
		{kind = .Argument_List, parent = 6, span = {1, 5, 7}, tokens = {5, 7}},
	}
	tree, tree_error := syntax.create_tree(f.snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	f.tree = tree
	universe, _ := artifact_scope(f.artifact, 0, .Universe)
	f.scope, _ = artifact_scope(f.artifact, universe, .Package)
	testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
	integer, _ := retained_typed_basic(f.artifact, .Int)
	params, _ := artifact_scope(f.artifact, f.scope, .Block)
	results, _ := artifact_scope(f.artifact, f.scope, .Block)
	for name in ([3]string{"a", "b", "c"}) {
		testing.expect_value(t, retained_proc_add(f.artifact, params, results, false, name, integer, {}), Error.None)
	}
	procedure, _ := retained_proc_type(f.artifact, params, results, "contextless")
	inner_params, _ := artifact_scope(f.artifact, f.scope, .Block)
	inner_results, _ := artifact_scope(f.artifact, f.scope, .Block)
	for _ in 0..<2 {
		testing.expect_value(t, retained_proc_add(f.artifact, inner_params, inner_results, true, "", integer, {}), Error.None)
	}
	inner, _ := retained_proc_type(f.artifact, inner_params, inner_results, "contextless")
	data := (^Retained_Checker_Data)(f.checker)
	_, _ = retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
	_, _ = retained_universe_add(data, "g", .Variable, {mode = .Value, type = inner})
	_, _ = retained_universe_add(data, "x", .Variable, {mode = .Value, type = integer})
	report: Uncovered_Report
	value, error := check_retained_expression(retained_builtin_test_input(&f), &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.No_Value)
}
