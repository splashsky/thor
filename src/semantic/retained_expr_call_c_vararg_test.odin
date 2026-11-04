package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_c_vararg_empty.
@(test)
retained_c_vararg_call_checks_fixed_arguments :: proc(t: ^testing.T) {
	for wrapped in ([2]bool{false, true}) {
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
		_ = retained_proc_add(f.artifact, params, results, false, "n", integer, {})
		_ = retained_proc_add(f.artifact, params, results, false, "items", slice, {})
		_ = retained_proc_add(f.artifact, params, results, true, "", integer, {})
		procedure, _ := retained_proc_type(f.artifact, params, results, "cdecl", 1, true)
		data := (^Retained_Checker_Data)(f.checker)
		_, _ = retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = integer})
		report: Uncovered_Report
		result, error := check_retained_expression(retained_builtin_test_input(&f), &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, result.mode, Addressing_Mode.Value)
		testing.expect_value(t, result.type, integer)
		retained_builtin_test_destroy(&f)
	}
}
