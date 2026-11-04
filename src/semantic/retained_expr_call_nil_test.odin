package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_call_nil_arguments.
@(test)
retained_call_accepts_nil_for_proven_nilable_parameters :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: int, named, variadic, c_vararg: bool}{
		{0, false, false, false}, {0, true, false, false},
		{1, false, false, false}, {2, false, false, false}, {3, false, false, false},
		{4, false, false, false}, {5, false, false, false}, {0, false, true, false},
		{0, true, true, false}, {0, false, true, true},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, "f(nil)", .Identifier) {retained_builtin_test_destroy(&f); return}
		if example.named {
			syntax.destroy_tree(&f.tree)
			source.destroy_snapshot(&f.snapshot)
			f.snapshot, _ = source.create_snapshot(1, "input", "f(n=(nil))", context.allocator)
			tokens := [?]syntax.Token{
				{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
				{kind = .Identifier, span = {1, 2, 3}}, {kind = .Assign, span = {1, 3, 4}},
				{kind = .Open_Paren, span = {1, 4, 5}}, {kind = .Identifier, span = {1, 5, 8}},
				{kind = .Close_Paren, span = {1, 8, 9}}, {kind = .Close_Paren, span = {1, 9, 10}},
				{kind = .EOF, span = {1, 10, 10}},
			}
			nodes := [?]syntax.Node{
				{kind = .File, span = {1, 0, 10}, tokens = {0, 9}},
				{kind = .Call_Expression, parent = 1, span = {1, 0, 10}, tokens = {0, 8}},
				{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
				{kind = .Argument_List, parent = 2, span = {1, 1, 10}, tokens = {1, 8}},
				{kind = .Named_Argument, parent = 4, span = {1, 2, 9}, tokens = {2, 7}},
				{kind = .Identifier_Expression, parent = 5, span = {1, 2, 3}, tokens = {2, 3}},
				{kind = .Operator, parent = 5, span = {1, 3, 4}, tokens = {3, 4}},
				{kind = .Parenthesized_Expression, parent = 5, span = {1, 4, 9}, tokens = {4, 7}},
				{kind = .Identifier_Expression, parent = 8, span = {1, 5, 8}, tokens = {5, 6}},
			}
			f.tree, _ = syntax.create_tree(f.snapshot, tokens[:], nodes[:], context.allocator)
		}
		universe, _ := artifact_scope(f.artifact, 0, .Universe)
		f.scope, _ = artifact_scope(f.artifact, universe, .Package)
		testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
		integer, _ := retained_typed_basic(f.artifact, .Int)
		destination := integer
		switch example.kind {
		case 0: destination, _ = artifact_pointer(f.artifact, integer)
		case 1: destination, _ = artifact_slice(f.artifact, integer)
		case 2: destination, _ = artifact_map(f.artifact, integer, integer)
		case 3: destination, _ = retained_typed_basic(f.artifact, .Rawptr)
		case 4:
		case 5:
			unresolved, _ := artifact_reserve_named(f.artifact)
			destination, _ = artifact_pointer(f.artifact, unresolved)
		}
		params, _ := artifact_scope(f.artifact, f.scope, .Block)
		results, _ := artifact_scope(f.artifact, f.scope, .Block)
		parameter_type := destination
		if example.variadic {parameter_type, _ = artifact_slice(f.artifact, destination)}
		_ = retained_proc_add(f.artifact, params, results, false, "n", parameter_type, {})
		procedure, _ := retained_proc_type(f.artifact, params, results, "cdecl" if example.c_vararg else "contextless", 0 if example.variadic else -1, example.c_vararg)
		_, _ = retained_universe_add((^Retained_Checker_Data)(f.checker), "f", .Variable, {mode = .Value, type = procedure})
		report: Uncovered_Report
		result, error := check_retained_expression(retained_builtin_test_input(&f), &report)
		if example.kind >= 4 {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		} else {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, result.mode, Addressing_Mode.No_Value)
		}
		retained_builtin_test_destroy(&f)
	}
}
