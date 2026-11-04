package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_c_vararg_named and m3expr_c_vararg_missing.
@(test)
retained_c_vararg_binds_named_parameters :: proc(t: ^testing.T) {
	for example in ([?]struct {fixed, missing, mismatch: bool}{
		{true, false, false}, {false, false, false},
		{false, true, false}, {false, false, true},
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
		if example.fixed {_ = retained_proc_add(f.artifact, params, results, false, "items", integer, {})}
		if example.missing {_ = retained_proc_add(f.artifact, params, results, false, "n", integer, {})}
		_ = retained_proc_add(f.artifact, params, results, false, "rest" if example.fixed else "items", slice, {})
		procedure, _ := retained_proc_type(f.artifact, params, results, "cdecl", 1 if example.fixed || example.missing else 0, true)
		data := (^Retained_Checker_Data)(f.checker)
		_, _ = retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
		_, _ = retained_universe_add(data, "x", .Variable, {
			mode = .Variable, type = integer if example.fixed || example.mismatch else slice,
		})
		messages: [1]diagnostic.Message
		text: [128]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := retained_builtin_test_input(&f)
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_expression(input, &report)
		if example.mismatch {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		} else if example.missing {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].primary, source.Span{1, 0, 10})
				testing.expect_value(t, messages[0].message, "Parameter 'n' of type 'int' is missing in procedure call")
			}
		} else {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, result.mode, Addressing_Mode.No_Value)
			testing.expect_value(t, sink.message_count, 0)
		}
		retained_builtin_test_destroy(&f)
	}
}
