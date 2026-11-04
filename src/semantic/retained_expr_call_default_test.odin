package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(private="package")
retained_call_test_default :: proc(f: ^Retained_Builtin_Test, symbol: Symbol_ID, type: Type_ID) -> Error {
	text := "1"
	snapshot, source_error := source.create_snapshot(1, "default", text, context.allocator)
	if source_error != .None {return .Invalid_Value}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{{kind = .Integer, span = {1, 0, 1}}, {kind = .EOF, span = {1, 1, 1}}}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 1}, tokens = {0, 2}},
		{kind = .Literal_Expression, parent = 1, span = {1, 0, 1}, tokens = {0, 1}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if tree_error != .None {return .Invalid_Value}
	defer syntax.destroy_tree(&tree)
	input := retained_builtin_test_input(f)
	input.snapshot, input.tree, input.node = snapshot, tree, 2
	input.number_reader = {user_data = &text, decode = retained_conditional_test_number}
	report: Uncovered_Report
	value, is_nil, error := retained_checked_parameter_default(input, type, &report)
	if error != .None {return error}
	return retained_record_parameter_default(input, symbol, value, is_nil, &report)
}

@(private="package")
retained_call_test_nil_default :: proc(f: ^Retained_Builtin_Test, symbol: Symbol_ID, type: Type_ID) -> Error {
	snapshot, _ := source.create_snapshot(1, "input", "nil", context.allocator)
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 3}}, {kind = .EOF, span = {1, 3, 3}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 3}, tokens = {0, 2}},
		{kind = .Identifier_Expression, parent = 1, span = {1, 0, 3}, tokens = {0, 1}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if tree_error != .None {return .Invalid_Value}
	defer syntax.destroy_tree(&tree)
	input := retained_builtin_test_input(f)
	input.snapshot, input.tree, input.node = snapshot, tree, 2
	report: Uncovered_Report
	value, is_nil, error := retained_checked_parameter_default(input, type, &report)
	if error != .None {return error}
	if !is_nil {return .Invalid_Value}
	return retained_record_parameter_default(input, symbol, value, is_nil, &report)
}

@(private="package")
retained_call_test_runtime_default :: proc(f: ^Retained_Builtin_Test, symbol: Symbol_ID, type: Type_ID) -> Error {
	snapshot, _ := source.create_snapshot(1, "input", "x", context.allocator)
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .EOF, span = {1, 1, 1}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 1}, tokens = {0, 2}},
		{kind = .Identifier_Expression, parent = 1, span = {1, 0, 1}, tokens = {0, 1}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if tree_error != .None {return .Invalid_Value}
	defer syntax.destroy_tree(&tree)
	input := retained_builtin_test_input(f)
	input.snapshot, input.tree, input.node = snapshot, tree, 2
	report: Uncovered_Report
	value, is_nil, error := retained_checked_parameter_default(input, type, &report)
	if error != .None {return error}
	if is_nil {return .Invalid_Value}
	return retained_record_parameter_default(input, symbol, value, false, &report)
}

// Reference: m3expr_default_constant, m3expr_default_missing, m3expr_variadic_default, m3expr_default_nil, m3expr_default_runtime.
@(test)
retained_call_checks_proven_defaults :: proc(t: ^testing.T) {
	for example in ([?]struct {wrapped, missing, tombstone, changed, variadic, nil_default, runtime: bool}{
		{}, {wrapped = true}, {missing = true}, {wrapped = true, missing = true},
		{tombstone = true}, {changed = true},
		{variadic = true}, {wrapped = true, variadic = true},
		{missing = true, variadic = true}, {wrapped = true, missing = true, variadic = true},
		{tombstone = true, variadic = true}, {changed = true, variadic = true},
		{nil_default = true}, {wrapped = true, nil_default = true},
		{missing = true, nil_default = true}, {changed = true, nil_default = true},
		{variadic = true, nil_default = true}, {wrapped = true, variadic = true, nil_default = true},
		{runtime = true}, {wrapped = true, runtime = true}, {missing = true, runtime = true},
		{variadic = true, runtime = true}, {wrapped = true, variadic = true, runtime = true},
		{changed = true, runtime = true},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, "f()", .Identifier) {retained_builtin_test_destroy(&f); return}
		if example.wrapped {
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
		parameter_type := integer
		if example.nil_default {parameter_type, _ = artifact_pointer(f.artifact, integer)}
		if example.runtime {
			_, _ = retained_universe_add((^Retained_Checker_Data)(f.checker), "x", .Variable, {mode = .Variable, type = integer})
		}
		params, _ := artifact_scope(f.artifact, f.scope, .Block)
		results, _ := artifact_scope(f.artifact, f.scope, .Block)
		_ = retained_proc_add(f.artifact, params, results, false, "n", parameter_type, {})
		symbol := Symbol_ID(len((^Artifact_Data)(f.artifact).symbols))
		if example.tombstone {
			testing.expect_value(t, artifact_param_default(f.artifact, symbol, 0, ""), Error.None)
		} else {
			if example.nil_default {
				testing.expect_value(t, retained_call_test_nil_default(&f, symbol, parameter_type), Error.None)
			} else if example.runtime {
				testing.expect_value(t, retained_call_test_runtime_default(&f, symbol, parameter_type), Error.None)
			} else {
				testing.expect_value(t, retained_call_test_default(&f, symbol, integer), Error.None)
			}
		}
		if example.changed {
			other, _ := retained_typed_basic(f.artifact, .I8)
			if example.nil_default {other, _ = artifact_pointer(f.artifact, other)}
			testing.expect_value(t, artifact_assign_symbol_type(f.artifact, symbol, other), Error.None)
		}
		if example.missing {_ = retained_proc_add(f.artifact, params, results, false, "b", integer, {})}
		variadic_index := -1
		if example.variadic {
			slice, _ := artifact_slice(f.artifact, integer)
			variadic_index = 2 if example.missing else 1
			_ = retained_proc_add(f.artifact, params, results, false, "items", slice, {})
		}
		_ = retained_proc_add(f.artifact, params, results, true, "", integer, {})
		procedure, _ := retained_proc_type(f.artifact, params, results, "contextless", variadic_index)
		_, _ = retained_universe_add((^Retained_Checker_Data)(f.checker), "f", .Variable, {mode = .Value, type = procedure})
		messages: [1]diagnostic.Message
		text: [128]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := retained_builtin_test_input(&f)
		input.diagnostics = &sink
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		if example.tombstone || example.changed {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			testing.expect_value(t, sink.message_count, 0)
		} else if example.missing {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].primary, source.Span{1, 0, 5} if example.wrapped else source.Span{1, 0, 3})
				testing.expect_value(t, messages[0].message, "Parameter 'b' of type 'int' is missing in procedure call")
			}
		} else {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, value.mode, Addressing_Mode.Value)
			testing.expect_value(t, value.type, integer)
			testing.expect_value(t, sink.message_count, 0)
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3expr_default_named and m3expr_variadic_default.
@(test)
retained_named_call_uses_proven_earlier_default :: proc(t: ^testing.T) {
	for example in ([?]struct {wrapped, tombstone, variadic, bind_varargs: bool}{
		{false, false, false, false}, {true, false, false, false}, {false, true, false, false},
		{false, false, true, false}, {true, false, true, false}, {false, true, true, false},
		{false, false, true, true}, {true, false, true, true},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, "f()", .Identifier) {retained_builtin_test_destroy(&f); return}
		syntax.destroy_tree(&f.tree)
		source.destroy_snapshot(&f.snapshot)
		text := "(f)(b=(x))" if example.wrapped else "f(b=x)"
		f.snapshot, _ = source.create_snapshot(1, "input", text, context.allocator)
		bare_tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
			{kind = .Identifier, span = {1, 2, 3}}, {kind = .Assign, span = {1, 3, 4}},
			{kind = .Identifier, span = {1, 4, 5}}, {kind = .Close_Paren, span = {1, 5, 6}},
			{kind = .EOF, span = {1, 6, 6}},
		}
		bare_nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 6}, tokens = {0, 7}},
			{kind = .Call_Expression, parent = 1, span = {1, 0, 6}, tokens = {0, 6}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Argument_List, parent = 2, span = {1, 1, 6}, tokens = {1, 6}},
			{kind = .Named_Argument, parent = 4, span = {1, 2, 5}, tokens = {2, 5}},
			{kind = .Identifier_Expression, parent = 5, span = {1, 2, 3}, tokens = {2, 3}},
			{kind = .Operator, parent = 5, span = {1, 3, 4}, tokens = {3, 4}},
			{kind = .Identifier_Expression, parent = 5, span = {1, 4, 5}, tokens = {4, 5}},
		}
		wrapped_tokens := [?]syntax.Token{
			{kind = .Open_Paren, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 2}},
			{kind = .Close_Paren, span = {1, 2, 3}}, {kind = .Open_Paren, span = {1, 3, 4}},
			{kind = .Identifier, span = {1, 4, 5}}, {kind = .Assign, span = {1, 5, 6}},
			{kind = .Open_Paren, span = {1, 6, 7}}, {kind = .Identifier, span = {1, 7, 8}},
			{kind = .Close_Paren, span = {1, 8, 9}}, {kind = .Close_Paren, span = {1, 9, 10}},
			{kind = .EOF, span = {1, 10, 10}},
		}
		wrapped_nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 10}, tokens = {0, 11}},
			{kind = .Call_Expression, parent = 1, span = {1, 0, 10}, tokens = {0, 10}},
			{kind = .Parenthesized_Expression, parent = 2, span = {1, 0, 3}, tokens = {0, 3}},
			{kind = .Identifier_Expression, parent = 3, span = {1, 1, 2}, tokens = {1, 2}},
			{kind = .Argument_List, parent = 2, span = {1, 3, 10}, tokens = {3, 10}},
			{kind = .Named_Argument, parent = 5, span = {1, 4, 9}, tokens = {4, 9}},
			{kind = .Identifier_Expression, parent = 6, span = {1, 4, 5}, tokens = {4, 5}},
			{kind = .Operator, parent = 6, span = {1, 5, 6}, tokens = {5, 6}},
			{kind = .Parenthesized_Expression, parent = 6, span = {1, 6, 9}, tokens = {6, 9}},
			{kind = .Identifier_Expression, parent = 9, span = {1, 7, 8}, tokens = {7, 8}},
		}
		f.tree, _ = syntax.create_tree(f.snapshot, wrapped_tokens[:] if example.wrapped else bare_tokens[:],
		                                wrapped_nodes[:] if example.wrapped else bare_nodes[:], context.allocator)
		universe, _ := artifact_scope(f.artifact, 0, .Universe)
		f.scope, _ = artifact_scope(f.artifact, universe, .Package)
		testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
		integer, _ := retained_typed_basic(f.artifact, .Int)
		params, _ := artifact_scope(f.artifact, f.scope, .Block)
		results, _ := artifact_scope(f.artifact, f.scope, .Block)
		_ = retained_proc_add(f.artifact, params, results, false, "n", integer, {})
		symbol := Symbol_ID(len((^Artifact_Data)(f.artifact).symbols))
		if example.tombstone {
			_ = artifact_param_default(f.artifact, symbol, 0, "")
		} else {
			testing.expect_value(t, retained_call_test_default(&f, symbol, integer), Error.None)
		}
		argument_type := integer
		if example.bind_varargs {argument_type, _ = artifact_slice(f.artifact, integer)}
		_ = retained_proc_add(f.artifact, params, results, false, "b", argument_type, {})
		variadic_index := -1
		if example.variadic {
			if example.bind_varargs {
				variadic_index = 1
			} else {
				slice, _ := artifact_slice(f.artifact, integer)
				_ = retained_proc_add(f.artifact, params, results, false, "items", slice, {})
				variadic_index = 2
			}
		}
		_ = retained_proc_add(f.artifact, params, results, true, "", integer, {})
		procedure, _ := retained_proc_type(f.artifact, params, results, "contextless", variadic_index)
		data := (^Retained_Checker_Data)(f.checker)
		_, _ = retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = argument_type})
		report: Uncovered_Report
		value, error := check_retained_expression(retained_builtin_test_input(&f), &report)
		if example.tombstone {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		} else {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, value.mode, Addressing_Mode.Value)
			testing.expect_value(t, value.type, integer)
		}
		retained_builtin_test_destroy(&f)
	}
}
