package semantic

import "../source"
import "../syntax"
import "../target"
import "../diagnostic"
import "core:testing"

// Reference: m3expr_c_vararg_empty.
@(test)
retained_c_vararg_call_checks_fixed_arguments :: proc(t: ^testing.T) {
	for example in ([?]struct {wrapped, element, mismatch: bool}{
		{}, {wrapped = true}, {element = true}, {wrapped = true, element = true},
		{element = true, mismatch = true},
	}) {
		wrapped := example.wrapped
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, "f(x)", .Identifier) {retained_builtin_test_destroy(&f); return}
		if wrapped {
			syntax.destroy_tree(&f.tree)
			source.destroy_snapshot(&f.snapshot)
			f.snapshot, _ = source.create_snapshot(1, "input", "(f)((x))", context.allocator)
			tokens := [?]syntax.Token{
				{kind = .Open_Paren, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 2}},
				{kind = .Close_Paren, span = {1, 2, 3}}, {kind = .Open_Paren, span = {1, 3, 4}},
				{kind = .Open_Paren, span = {1, 4, 5}}, {kind = .Identifier, span = {1, 5, 6}},
				{kind = .Close_Paren, span = {1, 6, 7}}, {kind = .Close_Paren, span = {1, 7, 8}},
				{kind = .EOF, span = {1, 8, 8}},
			}

			nodes := [?]syntax.Node{
				{kind = .File, span = {1, 0, 8}, tokens = {0, 9}},
				{kind = .Call_Expression, parent = 1, span = {1, 0, 8}, tokens = {0, 8}},
				{kind = .Parenthesized_Expression, parent = 2, span = {1, 0, 3}, tokens = {0, 3}},
				{kind = .Identifier_Expression, parent = 3, span = {1, 1, 2}, tokens = {1, 2}},
				{kind = .Argument_List, parent = 2, span = {1, 3, 8}, tokens = {3, 8}},
				{kind = .Parenthesized_Expression, parent = 5, span = {1, 4, 7}, tokens = {4, 7}},
				{kind = .Identifier_Expression, parent = 6, span = {1, 5, 6}, tokens = {5, 6}},
			}
			f.tree, _ = syntax.create_tree(f.snapshot, tokens[:], nodes[:], context.allocator)
		}
		universe, _ := artifact_scope(f.artifact, 0, .Universe)
		f.scope, _ = artifact_scope(f.artifact, universe, .Package)
		testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
		integer, _ := retained_typed_basic(f.artifact, .Int)
		slice, _ := artifact_slice(f.artifact, integer)
		params, _ := artifact_scope(f.artifact, f.scope, .Block)
		results, _ := artifact_scope(f.artifact, f.scope, .Block)
		if !example.element {_ = retained_proc_add(f.artifact, params, results, false, "n", integer, {})}
		_ = retained_proc_add(f.artifact, params, results, false, "items", slice, {})
		_ = retained_proc_add(f.artifact, params, results, true, "", integer, {})
		procedure, _ := retained_proc_type(f.artifact, params, results, "cdecl", 0 if example.element else 1, true)
		data := (^Retained_Checker_Data)(f.checker)
		_, _ = retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
		argument := integer
		if example.mismatch {argument, _ = retained_typed_basic(f.artifact, .Bool)}
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = argument})
		report: Uncovered_Report
		result, error := check_retained_expression(retained_builtin_test_input(&f), &report)
		if example.mismatch {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		} else {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
			testing.expect_value(t, result.type, integer)
		}
		retained_builtin_test_destroy(&f)
	}

}

// Reference: m3expr_c_vararg_spread and m3expr_c_vararg_spread_wrapped.
@(test)
retained_c_vararg_reports_checked_spread :: proc(t: ^testing.T) {
	for wrapped in ([2]bool{false, true}) {
		for mismatch in ([2]bool{false, true}) {
			f: Retained_Builtin_Test
			if !retained_builtin_test_make(t, &f, "f()", .Identifier) {retained_builtin_test_destroy(&f); return}
			syntax.destroy_tree(&f.tree)
			source.destroy_snapshot(&f.snapshot)
			text := "f(..(x))" if wrapped else "f(..x)"
			f.snapshot, _ = source.create_snapshot(1, "input", text, context.allocator)
			bare_tokens := [?]syntax.Token{
				{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
				{kind = .Range, span = {1, 2, 4}}, {kind = .Identifier, span = {1, 4, 5}},
				{kind = .Close_Paren, span = {1, 5, 6}}, {kind = .EOF, span = {1, 6, 6}},
			}
			bare_nodes := [?]syntax.Node{
				{kind = .File, span = {1, 0, 6}, tokens = {0, 6}},
				{kind = .Call_Expression, parent = 1, span = {1, 0, 6}, tokens = {0, 5}},
				{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
				{kind = .Argument_List, parent = 2, span = {1, 1, 6}, tokens = {1, 5}},
				{kind = .Spread_Argument, parent = 4, span = {1, 2, 5}, tokens = {2, 4}},
				{kind = .Operator, parent = 5, span = {1, 2, 4}, tokens = {2, 3}},
				{kind = .Identifier_Expression, parent = 5, span = {1, 4, 5}, tokens = {3, 4}},
			}
			wrapped_tokens := [?]syntax.Token{
				{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
				{kind = .Range, span = {1, 2, 4}}, {kind = .Open_Paren, span = {1, 4, 5}},
				{kind = .Identifier, span = {1, 5, 6}}, {kind = .Close_Paren, span = {1, 6, 7}},
				{kind = .Close_Paren, span = {1, 7, 8}}, {kind = .EOF, span = {1, 8, 8}},
			}
			wrapped_nodes := [?]syntax.Node{
				{kind = .File, span = {1, 0, 8}, tokens = {0, 8}},
				{kind = .Call_Expression, parent = 1, span = {1, 0, 8}, tokens = {0, 7}},
				{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
				{kind = .Argument_List, parent = 2, span = {1, 1, 8}, tokens = {1, 7}},
				{kind = .Spread_Argument, parent = 4, span = {1, 2, 7}, tokens = {2, 6}},
				{kind = .Operator, parent = 5, span = {1, 2, 4}, tokens = {2, 3}},
				{kind = .Parenthesized_Expression, parent = 5, span = {1, 4, 7}, tokens = {3, 6}},
				{kind = .Identifier_Expression, parent = 7, span = {1, 5, 6}, tokens = {4, 5}},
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
			_ = retained_proc_add(f.artifact, params, results, false, "items", slice, {})
			procedure, _ := retained_proc_type(f.artifact, params, results, "cdecl", 0, true)
			data := (^Retained_Checker_Data)(f.checker)
			_, _ = retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
			_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = integer if mismatch else slice})
			messages: [2]diagnostic.Message
			labels: [2]diagnostic.Label
			text_buffer: [256]u8
			sink := Retained_Diagnostic_Sink{messages = messages[:], labels = labels[:], text = text_buffer[:]}
			input := retained_builtin_test_input(&f)
			input.diagnostics = &sink
			report: Uncovered_Report
			value, error := check_retained_expression(input, &report)
			if mismatch {
				testing.expect_value(t, error, Error.Uncovered_Construct)
				testing.expect_value(t, sink.message_count, 0)
			} else {
				testing.expect_value(t, error, Error.None)
				testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
				testing.expect_value(t, sink.message_count, 1)
				if sink.message_count == 1 {
					testing.expect_value(t, messages[0].primary, source.Span{1, 2, 2})
					testing.expect_value(t, messages[0].message, "Cannot use '..' in call to a '#c_vararg' variadic procedure: 'f'")
				}
				input.diagnostics = nil
				_, no_sink_error := check_retained_expression(input, &report)
				testing.expect_value(t, no_sink_error, Error.Uncovered_Construct)
			}
			retained_builtin_test_destroy(&f)
		}
	}
}

// Reference: m3expr_c_vararg_values and m3expr_call_pointer_rawptr.
@(test)
retained_c_vararg_expands_tuple :: proc(t: ^testing.T) {
	for pointer_args in ([2]bool{false, true}) {retained_c_vararg_tuple_example(t, pointer_args)}
}

@(private="package")
retained_c_vararg_tuple_example :: proc(t: ^testing.T, pointer_args: bool) {
	f: Retained_Builtin_Test
	if !retained_builtin_test_make(t, &f, "f()", .Identifier) {retained_builtin_test_destroy(&f); return}
	defer retained_builtin_test_destroy(&f)
	syntax.destroy_tree(&f.tree)
	source.destroy_snapshot(&f.snapshot)
	f.snapshot, _ = source.create_snapshot(1, "input", "f(g())", context.allocator)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
		{kind = .Identifier, span = {1, 2, 3}}, {kind = .Open_Paren, span = {1, 3, 4}},
		{kind = .Close_Paren, span = {1, 4, 5}}, {kind = .Close_Paren, span = {1, 5, 6}},
		{kind = .EOF, span = {1, 6, 6}},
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
	f.tree, _ = syntax.create_tree(f.snapshot, tokens[:], nodes[:], context.allocator)
	universe, _ := artifact_scope(f.artifact, 0, .Universe)
	f.scope, _ = artifact_scope(f.artifact, universe, .Package)
	testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
	integer, _ := retained_typed_basic(f.artifact, .Int)
	parameter_type, result_type := integer, integer
	if pointer_args {
		parameter_type, _ = retained_typed_basic(f.artifact, .Rawptr)
		result_type, _ = artifact_pointer(f.artifact, integer)
	}
	slice, _ := artifact_slice(f.artifact, parameter_type)
	params, _ := artifact_scope(f.artifact, f.scope, .Block)
	results, _ := artifact_scope(f.artifact, f.scope, .Block)
	_ = retained_proc_add(f.artifact, params, results, false, "n", parameter_type, {})
	_ = retained_proc_add(f.artifact, params, results, false, "items", slice, {})
	procedure, _ := retained_proc_type(f.artifact, params, results, "cdecl", 1, true)
	inner_params, _ := artifact_scope(f.artifact, f.scope, .Block)
	inner_results, _ := artifact_scope(f.artifact, f.scope, .Block)
	for _ in 0..<3 {_ = retained_proc_add(f.artifact, inner_params, inner_results, true, "", result_type, {})}
	inner, _ := retained_proc_type(f.artifact, inner_params, inner_results, "contextless")
	data := (^Retained_Checker_Data)(f.checker)
	_, _ = retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
	_, _ = retained_universe_add(data, "g", .Variable, {mode = .Value, type = inner})
	report: Uncovered_Report
	result, error := check_retained_expression(retained_builtin_test_input(&f), &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, result.mode, Addressing_Mode.No_Value)
}
