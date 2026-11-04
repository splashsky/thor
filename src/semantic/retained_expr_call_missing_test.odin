package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_call_missing and m3expr_anyint_named_binding.
@(test)
retained_empty_calls_report_missing_parameter :: proc(t: ^testing.T) {
	for example in ([?]struct {name: string, kind: target.Basic_Kind, sink, default, second, wrapped, pointer, any_int: bool, message: string}{
		{"value", .Int, true, false, false, false, false, false, "Parameter 'value' of type 'int' is missing in procedure call"},
		{"", .Int, true, false, false, false, false, false, "Parameter '_' of type 'int' is missing in procedure call"},
		{"value", .Int, true, false, true, false, false, false, "Parameter 'value' of type 'int' is missing in procedure call"},
		{"value", .Bool, true, false, false, false, false, false, "Parameter 'value' of type 'bool' is missing in procedure call"},
		{"value", .Bool, true, false, false, true, false, false, "Parameter 'value' of type 'bool' is missing in procedure call"},
		{"value", .Int, true, false, false, false, true, false, "Parameter 'value' of type '^int' is missing in procedure call"},
		{"value", .Int, false, false, false, false, false, false, ""},
		{"value", .Int, true, true, false, false, false, false, ""},
		{"value", .Int, true, false, false, false, false, true, "Parameter 'value' of type 'int' is missing in procedure call"},
		{"value", .Int, true, false, false, true, false, true, "Parameter 'value' of type 'int' is missing in procedure call"},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, "f()", .Identifier) {
			retained_builtin_test_destroy(&f)
			return
		}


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
			tree, tree_error := syntax.create_tree(f.snapshot, tokens[:], nodes[:], context.allocator)
			if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
			f.tree = tree
		}
		universe, _ := artifact_scope(f.artifact, 0, .Universe)
		f.scope, _ = artifact_scope(f.artifact, universe, .Package)
		params, _ := artifact_scope(f.artifact, f.scope, .Block)
		results, _ := artifact_scope(f.artifact, f.scope, .Block)
		testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
		integer, _ := retained_typed_basic(f.artifact, example.kind)
		if example.pointer {integer, _ = artifact_pointer(f.artifact, integer)}
		testing.expect_value(t, retained_proc_add(f.artifact, params, results, false, example.name, integer, {}, example.any_int), Error.None)
		if example.default {
			data := (^Artifact_Data)(f.artifact)
			testing.expect_value(t, artifact_param_default(f.artifact, Symbol_ID(len(data.symbols)), 0, ""), Error.None)
		}
		if example.second {
			testing.expect_value(t, retained_proc_add(f.artifact, params, results, false, "other", integer, {}), Error.None)
		}
		procedure, procedure_error := retained_proc_type(f.artifact, params, results, "contextless")
		testing.expect_value(t, procedure_error, Error.None)
		_, add_error := retained_universe_add((^Retained_Checker_Data)(f.checker), "f", .Variable, {mode = .Value, type = procedure})
		testing.expect_value(t, add_error, Error.None)
		messages: [2]diagnostic.Message
		text: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := retained_builtin_test_input(&f)
		if example.sink {input.diagnostics = &sink}
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		if len(example.message) > 0 {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
			testing.expect_value(t, sink.message_count, 1)
			testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
			testing.expect_value(t, messages[0].primary, source.Span{1, 0, 5} if example.wrapped else source.Span{1, 0, 3})
			testing.expect_value(t, messages[0].message, example.message)
		} else {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			testing.expect_value(t, sink.message_count, 0)
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3expr_call_partial.
@(test)
retained_partial_calls_report_first_missing_parameter :: proc(t: ^testing.T) {
	for mismatch in ([2]bool{false, true}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, "f(x)", .Identifier) {retained_builtin_test_destroy(&f); return}
		universe, _ := artifact_scope(f.artifact, 0, .Universe)
		f.scope, _ = artifact_scope(f.artifact, universe, .Package)
		params, _ := artifact_scope(f.artifact, f.scope, .Block)
		results, _ := artifact_scope(f.artifact, f.scope, .Block)
		testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
		integer, _ := retained_typed_basic(f.artifact, .Int)
		boolean, _ := retained_typed_basic(f.artifact, .Bool)
		testing.expect_value(t, retained_proc_add(f.artifact, params, results, false, "a", integer, {}), Error.None)
		testing.expect_value(t, retained_proc_add(f.artifact, params, results, false, "b", integer, {}), Error.None)
		procedure, _ := retained_proc_type(f.artifact, params, results, "contextless")
		data := (^Retained_Checker_Data)(f.checker)
		_, _ = retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = boolean if mismatch else integer})
		messages: [1]diagnostic.Message
		text: [192]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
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
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].primary, source.Span{1, 0, 4})
				testing.expect_value(t, messages[0].message, "Parameter 'b' of type 'int' is missing in procedure call")
			}


		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3expr_call_named_partial.
@(test)
retained_named_partial_calls_report_first_unbound_parameter :: proc(t: ^testing.T) {
	for example in ([?]struct {text, missing: string, form, parameter_count: int}{
		{"f(b=x)", "a", 0, 3}, {"(f)(b=(x))", "a", 1, 3}, {"f(x,c=y)", "b", 2, 3},
		{"f(z=x)", "", 0, 3}, {"f(z=x)", "unknown", 0, 0}, {"(f)(z=(x))", "unknown", 1, 0},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, "f()", .Identifier) {retained_builtin_test_destroy(&f); return}
		syntax.destroy_tree(&f.tree)
		source.destroy_snapshot(&f.snapshot)
		f.snapshot, _ = source.create_snapshot(1, "input", example.text, context.allocator)
		tokens: [11]syntax.Token
		nodes: [9]syntax.Node
		token_count, node_count := 0, 0
		switch example.form {
		case 0:
			tokens = [11]syntax.Token{
				{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
				{kind = .Identifier, span = {1, 2, 3}}, {kind = .Assign, span = {1, 3, 4}},
				{kind = .Identifier, span = {1, 4, 5}}, {kind = .Close_Paren, span = {1, 5, 6}},
				{kind = .EOF, span = {1, 6, 6}}, {}, {}, {}, {},
			}
			nodes = [9]syntax.Node{
				{kind = .File, span = {1, 0, 6}, tokens = {0, 7}},
				{kind = .Call_Expression, parent = 1, span = {1, 0, 6}, tokens = {0, 6}},
				{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
				{kind = .Argument_List, parent = 2, span = {1, 1, 6}, tokens = {1, 6}},
				{kind = .Named_Argument, parent = 4, span = {1, 2, 5}, tokens = {2, 5}},
				{kind = .Identifier_Expression, parent = 5, span = {1, 2, 3}, tokens = {2, 3}},
				{kind = .Operator, parent = 5, span = {1, 3, 4}, tokens = {3, 4}},
				{kind = .Identifier_Expression, parent = 5, span = {1, 4, 5}, tokens = {4, 5}}, {},
			}
			token_count, node_count = 7, 8
		case 1:
			tokens = [11]syntax.Token{
				{kind = .Open_Paren, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 2}},
				{kind = .Close_Paren, span = {1, 2, 3}}, {kind = .Open_Paren, span = {1, 3, 4}},
				{kind = .Identifier, span = {1, 4, 5}}, {kind = .Assign, span = {1, 5, 6}},
				{kind = .Open_Paren, span = {1, 6, 7}}, {kind = .Identifier, span = {1, 7, 8}},
				{kind = .Close_Paren, span = {1, 8, 9}}, {kind = .Close_Paren, span = {1, 9, 10}},
				{kind = .EOF, span = {1, 10, 10}},
			}
			nodes = [9]syntax.Node{
				{kind = .File, span = {1, 0, 10}, tokens = {0, 11}},
				{kind = .Call_Expression, parent = 1, span = {1, 0, 10}, tokens = {0, 10}},
				{kind = .Parenthesized_Expression, parent = 2, span = {1, 0, 3}, tokens = {0, 3}},
				{kind = .Identifier_Expression, parent = 3, span = {1, 1, 2}, tokens = {1, 2}},
				{kind = .Argument_List, parent = 2, span = {1, 3, 10}, tokens = {3, 10}},
				{kind = .Named_Argument, parent = 5, span = {1, 4, 9}, tokens = {4, 9}},
				{kind = .Identifier_Expression, parent = 6, span = {1, 4, 5}, tokens = {4, 5}},
				{kind = .Operator, parent = 6, span = {1, 5, 6}, tokens = {5, 6}},
				{kind = .Parenthesized_Expression, parent = 6, span = {1, 6, 9}, tokens = {6, 9}},
			}
			token_count, node_count = 11, 9
		case 2:
			tokens = [11]syntax.Token{
				{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
				{kind = .Identifier, span = {1, 2, 3}}, {kind = .Comma, span = {1, 3, 4}},
				{kind = .Identifier, span = {1, 4, 5}}, {kind = .Assign, span = {1, 5, 6}},
				{kind = .Identifier, span = {1, 6, 7}}, {kind = .Close_Paren, span = {1, 7, 8}},
				{kind = .EOF, span = {1, 8, 8}}, {}, {},
			}
			nodes = [9]syntax.Node{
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
			token_count, node_count = 9, 9
		}
		tree_error: syntax.Error
		if example.form == 1 {
			wrapped_nodes: [10]syntax.Node
			copy(wrapped_nodes[:], nodes[:])
			wrapped_nodes[9] = {kind = .Identifier_Expression, parent = 9, span = {1, 7, 8}, tokens = {7, 8}}
			f.tree, tree_error = syntax.create_tree(f.snapshot, tokens[:token_count], wrapped_nodes[:], context.allocator)
		} else {
			f.tree, tree_error = syntax.create_tree(f.snapshot, tokens[:token_count], nodes[:node_count], context.allocator)
		}
		if !testing.expect_value(t, tree_error, syntax.Error.None) {retained_builtin_test_destroy(&f); return}
		universe, _ := artifact_scope(f.artifact, 0, .Universe)
		f.scope, _ = artifact_scope(f.artifact, universe, .Package)
		params, _ := artifact_scope(f.artifact, f.scope, .Block)
		results, _ := artifact_scope(f.artifact, f.scope, .Block)
		testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
		integer, _ := retained_typed_basic(f.artifact, .Int)
		for name, index in ([3]string{"a", "b", "c"}) {
			if index >= example.parameter_count {break}
			testing.expect_value(t, retained_proc_add(f.artifact, params, results, false, name, integer, {}), Error.None)
		}
		procedure, _ := retained_proc_type(f.artifact, params, results, "contextless")
		data := (^Retained_Checker_Data)(f.checker)
		_, _ = retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
		for name in ([2]string{"x", "y"}) {
			_, _ = retained_universe_add(data, name, .Variable, {mode = .Value, type = integer})
		}
		messages: [1]diagnostic.Message
		buffer: [192]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
		input := retained_builtin_test_input(&f)
		input.diagnostics = &sink
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		if example.missing == "" {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			testing.expect_value(t, sink.message_count, 0)
			retained_builtin_test_destroy(&f)
			continue
		}
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.mode, Addressing_Mode.No_Value if example.missing == "unknown" else Addressing_Mode.Invalid)
		if testing.expect_value(t, sink.message_count, 1) {
			if example.missing == "unknown" {
				testing.expect_value(t, messages[0].primary, source.Span{1, 4, 9} if example.form == 1 else source.Span{1, 2, 5})
				testing.expect_value(t, messages[0].message, "No parameter named 'z' for this procedure type")
			} else if example.missing == "a" {
				testing.expect_value(t, messages[0].primary, source.Span{1, 0, u64(len(example.text))})
				testing.expect_value(t, messages[0].message, "Parameter 'a' of type 'int' is missing in procedure call")
			} else {
				testing.expect_value(t, messages[0].primary, source.Span{1, 0, u64(len(example.text))})
				testing.expect_value(t, messages[0].message, "Parameter 'b' of type 'int' is missing in procedure call")
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
