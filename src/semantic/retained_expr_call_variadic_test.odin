package semantic

import "../source"
import "../syntax"
import "../target"
import "../diagnostic"
import "core:testing"

@(test)
retained_call_with_nonfinal_variadic_fails_closed :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	if !retained_builtin_test_make(t, &f, "f()", .Identifier) {retained_builtin_test_destroy(&f); return}
	defer retained_builtin_test_destroy(&f)
	universe, _ := artifact_scope(f.artifact, 0, .Universe)
	f.scope, _ = artifact_scope(f.artifact, universe, .Package)
	testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
	integer, _ := retained_typed_basic(f.artifact, .Int)
	slice, _ := artifact_slice(f.artifact, integer)
	params, _ := artifact_scope(f.artifact, f.scope, .Block)
	results, _ := artifact_scope(f.artifact, f.scope, .Block)
	_ = retained_proc_add(f.artifact, params, results, false, "items", slice, {})
	_ = retained_proc_add(f.artifact, params, results, false, "tail", slice, {})
	tail := Symbol_ID(len((^Artifact_Data)(f.artifact).symbols))
	testing.expect_value(t, artifact_param_default_nil(f.artifact, tail, "nil"), Error.None)
	procedure, procedure_error := retained_proc_type(f.artifact, params, results, "contextless", 0)
	if !testing.expect_value(t, procedure_error, Error.None) {return}
	_, _ = retained_universe_add((^Retained_Checker_Data)(f.checker), "f", .Variable, {mode = .Value, type = procedure})
	report: Uncovered_Report
	_, error := check_retained_expression(retained_builtin_test_input(&f), &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
}

// Reference: m3expr_variadic_call and m3expr_nonfinal_variadic_basic.
@(test)
retained_variadic_call_checks_empty_and_positional_elements :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, literal, slice_argument, c_vararg, covered, trailing, stale: bool}{
		{"f()", false, false, false, true, false, false},
		{"f(x)", false, false, false, true, false, false},
		{"f(1)", true, false, false, true, false, false},
		{"f(x)", false, true, false, false, false, false},
		{"f()", false, false, true, true, false, false},
		{"f(x)", false, false, true, true, false, false},
		{"f()", false, false, false, true, true, false},
		{"f(x)", false, false, false, true, true, false},
		{"f(1)", true, false, false, true, true, false},
		{"f(x)", false, true, false, false, true, false},
		{"f()", false, false, false, false, true, true},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, example.text, .Integer if example.literal else .Identifier) {
			retained_builtin_test_destroy(&f)
			return
		}
		universe, _ := artifact_scope(f.artifact, 0, .Universe)
		f.scope, _ = artifact_scope(f.artifact, universe, .Package)
		testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
		integer, _ := retained_typed_basic(f.artifact, .Int)
		slice, _ := artifact_slice(f.artifact, integer)
		params, _ := artifact_scope(f.artifact, f.scope, .Block)
		results, _ := artifact_scope(f.artifact, f.scope, .Block)
		testing.expect_value(t, retained_proc_add(f.artifact, params, results, false, "items", slice, {}), Error.None)
		if example.trailing {
			testing.expect_value(t, retained_proc_add(f.artifact, params, results, false, "tail", integer, {}), Error.None)
			symbol := Symbol_ID(len((^Artifact_Data)(f.artifact).symbols))
			if example.stale {
				testing.expect_value(t, artifact_param_default(f.artifact, symbol, 0, ""), Error.None)
			} else {
				testing.expect_value(t, retained_call_test_default(&f, symbol, integer), Error.None)
			}
		}
		testing.expect_value(t, retained_proc_add(f.artifact, params, results, true, "", integer, {}), Error.None)
		convention := "cdecl" if example.c_vararg else "contextless"
		procedure, procedure_error := retained_proc_type(f.artifact, params, results, convention, 0, example.c_vararg)
		testing.expect_value(t, procedure_error, Error.None)
		data := (^Retained_Checker_Data)(f.checker)
		_, _ = retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
		_, _ = retained_universe_add(data, "x", .Variable, {
			mode = .Variable, type = slice if example.slice_argument else integer,
		})
		report: Uncovered_Report
		input := retained_builtin_test_input(&f)
		spelling := example.text
		input.number_reader = {user_data = &spelling, decode = retained_conditional_test_number}
		result, error := check_retained_expression(input, &report)
		if example.covered {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
			testing.expect_value(t, result.type, integer)
			if example.text == "f()" {
				_, _ = artifact_symbol(f.artifact, "stale", params, .Variable, integer, false, {})
				_, stale_error := check_retained_expression(input, &report)
				testing.expect_value(t, stale_error, Error.Uncovered_Construct)
			}
		} else {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3expr_variadic_call.
@(test)
retained_variadic_call_preserves_checked_divergence :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	if !retained_builtin_test_make(t, &f, "f()", .Identifier) {retained_builtin_test_destroy(&f); return}
	defer retained_builtin_test_destroy(&f)
	universe, _ := artifact_scope(f.artifact, 0, .Universe)
	f.scope, _ = artifact_scope(f.artifact, universe, .Package)
	testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
	integer, _ := retained_typed_basic(f.artifact, .Int)
	slice, _ := artifact_slice(f.artifact, integer)
	params, _ := artifact_scope(f.artifact, f.scope, .Block)
	results, _ := artifact_scope(f.artifact, f.scope, .Block)
	_ = retained_proc_add(f.artifact, params, results, false, "items", slice, {})
	procedure, _ := retained_proc_type(f.artifact, params, results, "contextless", 0, diverging = true)
	_, _ = retained_universe_add((^Retained_Checker_Data)(f.checker), "f", .Variable, {mode = .Value, type = procedure})
	report: Uncovered_Report
	result, error := check_retained_expression(retained_builtin_test_input(&f), &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, result.mode, Addressing_Mode.No_Value)
	testing.expect(t, result.diverges)
}

// Reference: m3expr_variadic_call.
@(test)
retained_variadic_call_checks_spread_slice_and_wrappers :: proc(t: ^testing.T) {
	for wrapped in ([2]bool{false, true}) {
		for slice_argument in ([2]bool{false, true}) {
			f: Retained_Builtin_Test
			if !retained_builtin_test_make(t, &f, "f()", .Identifier) {retained_builtin_test_destroy(&f); return}
			syntax.destroy_tree(&f.tree)
			source.destroy_snapshot(&f.snapshot)
			text := "(f)(..(x))" if wrapped else "f(..x)"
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
				{kind = .Open_Paren, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 2}},
				{kind = .Close_Paren, span = {1, 2, 3}}, {kind = .Open_Paren, span = {1, 3, 4}},
				{kind = .Range, span = {1, 4, 6}}, {kind = .Open_Paren, span = {1, 6, 7}},
				{kind = .Identifier, span = {1, 7, 8}}, {kind = .Close_Paren, span = {1, 8, 9}},
				{kind = .Close_Paren, span = {1, 9, 10}}, {kind = .EOF, span = {1, 10, 10}},
			}
			wrapped_nodes := [?]syntax.Node{
				{kind = .File, span = {1, 0, 10}, tokens = {0, 10}},
				{kind = .Call_Expression, parent = 1, span = {1, 0, 10}, tokens = {0, 9}},
				{kind = .Parenthesized_Expression, parent = 2, span = {1, 0, 3}, tokens = {0, 3}},
				{kind = .Identifier_Expression, parent = 3, span = {1, 1, 2}, tokens = {1, 2}},
				{kind = .Argument_List, parent = 2, span = {1, 3, 10}, tokens = {3, 9}},
				{kind = .Spread_Argument, parent = 5, span = {1, 4, 9}, tokens = {4, 8}},
				{kind = .Operator, parent = 6, span = {1, 4, 6}, tokens = {4, 5}},
				{kind = .Parenthesized_Expression, parent = 6, span = {1, 6, 9}, tokens = {5, 8}},
				{kind = .Identifier_Expression, parent = 8, span = {1, 7, 8}, tokens = {6, 7}},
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
			procedure, _ := retained_proc_type(f.artifact, params, results, "contextless", 0)
			data := (^Retained_Checker_Data)(f.checker)
			_, _ = retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
			_, _ = retained_universe_add(data, "x", .Variable, {
				mode = .Variable, type = slice if slice_argument else integer,
			})
			report: Uncovered_Report
			result, error := check_retained_expression(retained_builtin_test_input(&f), &report)
			if slice_argument {
				testing.expect_value(t, error, Error.None)
				testing.expect_value(t, result.mode, Addressing_Mode.No_Value)
			} else {
				testing.expect_value(t, error, Error.Uncovered_Construct)
			}
			retained_builtin_test_destroy(&f)
		}
	}

	// Reference: m3expr_variadic_call.
	@(test)
	retained_variadic_call_checks_fixed_and_repeated_elements :: proc(t: ^testing.T) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, "f()", .Identifier) {retained_builtin_test_destroy(&f); return}
		defer retained_builtin_test_destroy(&f)
		syntax.destroy_tree(&f.tree)
		source.destroy_snapshot(&f.snapshot)
		f.snapshot, _ = source.create_snapshot(1, "input", "f(a,x,x)", context.allocator)
		tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
			{kind = .Identifier, span = {1, 2, 3}}, {kind = .Comma, span = {1, 3, 4}},
			{kind = .Identifier, span = {1, 4, 5}}, {kind = .Comma, span = {1, 5, 6}},
			{kind = .Identifier, span = {1, 6, 7}}, {kind = .Close_Paren, span = {1, 7, 8}},
			{kind = .EOF, span = {1, 8, 8}},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 8}, tokens = {0, 9}},
			{kind = .Call_Expression, parent = 1, span = {1, 0, 8}, tokens = {0, 8}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Argument_List, parent = 2, span = {1, 1, 8}, tokens = {1, 8}},
			{kind = .Identifier_Expression, parent = 4, span = {1, 2, 3}, tokens = {2, 3}},
			{kind = .Identifier_Expression, parent = 4, span = {1, 4, 5}, tokens = {4, 5}},
			{kind = .Identifier_Expression, parent = 4, span = {1, 6, 7}, tokens = {6, 7}},
		}
		f.tree, _ = syntax.create_tree(f.snapshot, tokens[:], nodes[:], context.allocator)
		universe, _ := artifact_scope(f.artifact, 0, .Universe)
		f.scope, _ = artifact_scope(f.artifact, universe, .Package)
		testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
		integer, _ := retained_typed_basic(f.artifact, .Int)
		slice, _ := artifact_slice(f.artifact, integer)
		params, _ := artifact_scope(f.artifact, f.scope, .Block)
		results, _ := artifact_scope(f.artifact, f.scope, .Block)
		_ = retained_proc_add(f.artifact, params, results, false, "n", integer, {}, true)
		_ = retained_proc_add(f.artifact, params, results, false, "items", slice, {})
		procedure, _ := retained_proc_type(f.artifact, params, results, "contextless", 1)
		data := (^Retained_Checker_Data)(f.checker)
		_, _ = retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
		_, _ = retained_universe_add(data, "a", .Variable, {mode = .Variable, type = integer})
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = integer})
		report: Uncovered_Report
		result, error := check_retained_expression(retained_builtin_test_input(&f), &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, result.mode, Addressing_Mode.No_Value)
	}

	// Reference: m3expr_variadic_call.
	@(test)
	retained_variadic_named_argument_binds_slice :: proc(t: ^testing.T) {
		for example in ([?]struct {slice_argument, missing_fixed: bool}{
			{false, false}, {true, false}, {true, true},
		}) {
			f: Retained_Builtin_Test
			if !retained_builtin_test_make(t, &f, "f()", .Identifier) {retained_builtin_test_destroy(&f); return}
			syntax.destroy_tree(&f.tree)
			source.destroy_snapshot(&f.snapshot)
			f.snapshot, _ = source.create_snapshot(1, "input", "f(items=x)", context.allocator)
			tokens := [?]syntax.Token{
				{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
				{kind = .Identifier, span = {1, 2, 7}}, {kind = .Assign, span = {1, 7, 8}},
				{kind = .Identifier, span = {1, 8, 9}}, {kind = .Close_Paren, span = {1, 9, 10}},
				{kind = .EOF, span = {1, 10, 10}},
			}
			nodes := [?]syntax.Node{
				{kind = .File, span = {1, 0, 10}, tokens = {0, 7}},
				{kind = .Call_Expression, parent = 1, span = {1, 0, 10}, tokens = {0, 6}},
				{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
				{kind = .Argument_List, parent = 2, span = {1, 1, 10}, tokens = {1, 6}},
				{kind = .Named_Argument, parent = 4, span = {1, 2, 9}, tokens = {2, 5}},
				{kind = .Identifier_Expression, parent = 5, span = {1, 2, 7}, tokens = {2, 3}},
				{kind = .Operator, parent = 5, span = {1, 7, 8}, tokens = {3, 4}},
				{kind = .Identifier_Expression, parent = 5, span = {1, 8, 9}, tokens = {4, 5}},
			}
			f.tree, _ = syntax.create_tree(f.snapshot, tokens[:], nodes[:], context.allocator)
			universe, _ := artifact_scope(f.artifact, 0, .Universe)
			f.scope, _ = artifact_scope(f.artifact, universe, .Package)
			testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
			integer, _ := retained_typed_basic(f.artifact, .Int)
			slice, _ := artifact_slice(f.artifact, integer)
			params, _ := artifact_scope(f.artifact, f.scope, .Block)
			results, _ := artifact_scope(f.artifact, f.scope, .Block)
			if example.missing_fixed {_ = retained_proc_add(f.artifact, params, results, false, "n", integer, {})}
			_ = retained_proc_add(f.artifact, params, results, false, "items", slice, {})
			procedure, _ := retained_proc_type(f.artifact, params, results, "contextless", 1 if example.missing_fixed else 0)
			data := (^Retained_Checker_Data)(f.checker)
			_, _ = retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
			_, _ = retained_universe_add(data, "x", .Variable, {
				mode = .Variable, type = slice if example.slice_argument else integer,
			})
			report: Uncovered_Report
			messages: [1]diagnostic.Message
			text: [128]u8
			sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
			input := retained_builtin_test_input(&f)
			input.diagnostics = &sink
			result, error := check_retained_expression(input, &report)
			if example.missing_fixed {
				testing.expect_value(t, error, Error.None)
				testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
				if testing.expect_value(t, sink.message_count, 1) {
					testing.expect_value(t, messages[0].primary, source.Span{1, 0, 10})
					testing.expect_value(t, messages[0].message, "Parameter 'n' of type 'int' is missing in procedure call")
				}
				input.diagnostics = nil
				_, no_sink_error := check_retained_expression(input, &report)
				testing.expect_value(t, no_sink_error, Error.Uncovered_Construct)
			} else if example.slice_argument {
				testing.expect_value(t, error, Error.None)
				testing.expect_value(t, result.mode, Addressing_Mode.No_Value)
			} else {
				testing.expect_value(t, error, Error.Uncovered_Construct)
			}
			retained_builtin_test_destroy(&f)
		}
	}

	// Reference: m3expr_anyint_variadic_missing.
	@(test)
	retained_variadic_call_reports_missing_fixed_parameter :: proc(t: ^testing.T) {
		for example in ([?]struct {wrapped, c_vararg: bool}{
			{false, false}, {true, false}, {false, true}, {true, true},
		}) {
			wrapped := example.wrapped
			f: Retained_Builtin_Test
			if !retained_builtin_test_make(t, &f, "f()", .Identifier) {retained_builtin_test_destroy(&f); return}
			if wrapped {
				syntax.destroy_tree(&f.tree)
				source.destroy_snapshot(&f.snapshot)
				f.snapshot, _ = source.create_snapshot(1, "input", "(f)()", context.allocator)
				tokens := [?]syntax.Token{
					{kind = .Open_Paren, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 2}},
					{kind = .Close_Paren, span = {1, 2, 3}}, {kind = .Open_Paren, span = {1, 3, 4}},
					{kind = .Close_Paren, span = {1, 4, 5}}, {kind = .EOF, span = {1, 5, 5}},
				}
				nodes := [?]syntax.Node{
					{kind = .File, span = {1, 0, 5}, tokens = {0, 6}},
					{kind = .Call_Expression, parent = 1, span = {1, 0, 5}, tokens = {0, 5}},
					{kind = .Parenthesized_Expression, parent = 2, span = {1, 0, 3}, tokens = {0, 3}},
					{kind = .Identifier_Expression, parent = 3, span = {1, 1, 2}, tokens = {1, 2}},
					{kind = .Argument_List, parent = 2, span = {1, 3, 5}, tokens = {3, 5}},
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
			_ = retained_proc_add(f.artifact, params, results, false, "n", integer, {}, true)
			_ = retained_proc_add(f.artifact, params, results, false, "items", slice, {})
			convention := "cdecl" if example.c_vararg else "contextless"
			procedure, _ := retained_proc_type(f.artifact, params, results, convention, 1, example.c_vararg)
			_, _ = retained_universe_add((^Retained_Checker_Data)(f.checker), "f", .Variable, {mode = .Value, type = procedure})
			messages: [1]diagnostic.Message
			text: [128]u8
			sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
			input := retained_builtin_test_input(&f)
			input.diagnostics = &sink
			report: Uncovered_Report
			result, error := check_retained_expression(input, &report)
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].primary, source.Span{1, 0, 5} if wrapped else source.Span{1, 0, 3})
				testing.expect_value(t, messages[0].message, "Parameter 'n' of type 'int' is missing in procedure call")
			}
			retained_builtin_test_destroy(&f)
		}
	}

	// Reference: m3expr_variadic_call and m3expr_nonfinal_variadic_tuple.
	@(test)
	retained_variadic_call_expands_tuple_elements :: proc(t: ^testing.T) {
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
		slice, _ := artifact_slice(f.artifact, integer)
		params, _ := artifact_scope(f.artifact, f.scope, .Block)
		results, _ := artifact_scope(f.artifact, f.scope, .Block)
		_ = retained_proc_add(f.artifact, params, results, false, "n", integer, {})
		_ = retained_proc_add(f.artifact, params, results, false, "items", slice, {})
		testing.expect_value(t, retained_proc_add(f.artifact, params, results, false, "tail", integer, {}), Error.None)
		tail := Symbol_ID(len((^Artifact_Data)(f.artifact).symbols))
		testing.expect_value(t, retained_call_test_default(&f, tail, integer), Error.None)
		procedure, _ := retained_proc_type(f.artifact, params, results, "contextless", 1)
		inner_params, _ := artifact_scope(f.artifact, f.scope, .Block)
		inner_results, _ := artifact_scope(f.artifact, f.scope, .Block)
		for _ in 0..<3 {_ = retained_proc_add(f.artifact, inner_params, inner_results, true, "", integer, {})}
		inner, _ := retained_proc_type(f.artifact, inner_params, inner_results, "contextless")
		data := (^Retained_Checker_Data)(f.checker)
		_, _ = retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
		_, _ = retained_universe_add(data, "g", .Variable, {mode = .Value, type = inner})
		report: Uncovered_Report
		result, error := check_retained_expression(retained_builtin_test_input(&f), &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, result.mode, Addressing_Mode.No_Value)
	}
}
