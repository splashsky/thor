package semantic

import "../syntax"
import "../source"
import "../target"
import "core:testing"

// Reference: m3expr_multi_return_calls.
@(test)
retained_procedure_call_unpacks_one_result_tuple :: proc(t: ^testing.T) {
	for example in ([?]struct {second_boolean, result, extra, covered, diverging, optional: bool}{
		{true, true, false, true, false, false},
		{true, false, false, true, false, false},
		{false, true, false, false, false, false},
		{true, true, true, false, false, false},
		{true, false, false, true, true, false},
		{true, true, false, false, false, true},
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
		testing.expect_value(t, retained_proc_add(f.artifact, params, results, false, "x", integer, {}), Error.None)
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
		testing.expect_value(t, retained_proc_add(f.artifact, inner_params, inner_results, true, "first", integer, {}), Error.None)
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
			testing.expect_value(t, value.mode, Addressing_Mode.Value if example.result else Addressing_Mode.No_Value)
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
