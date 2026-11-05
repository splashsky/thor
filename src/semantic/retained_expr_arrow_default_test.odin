package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_arrow_default_argument and m3expr_arrow_default_argument_wrapped.
@(test)
retained_arrow_call_requires_proven_parameter_defaults :: proc(t: ^testing.T) {
	for proven in ([?]bool{false, true}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, "f()", .Identifier) {
			retained_builtin_test_destroy(&f)
			return
		}
		syntax.destroy_tree(&f.tree)
		source.destroy_snapshot(&f.snapshot)
		f.snapshot, _ = source.create_snapshot(1, "input", "p->m()", context.allocator)
		tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}}, {kind = .Arrow, span = {1, 1, 3}},
			{kind = .Identifier, span = {1, 3, 4}}, {kind = .Open_Paren, span = {1, 4, 5}},
			{kind = .Close_Paren, span = {1, 5, 6}}, {kind = .EOF, span = {1, 6, 6}},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 6}, tokens = {0, 6}},
			{kind = .Call_Expression, parent = 1, span = {1, 0, 6}, tokens = {0, 5}},
			{kind = .Selector_Expression, parent = 2, span = {1, 0, 4}, tokens = {0, 3}},
			{kind = .Identifier_Expression, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Operator, parent = 3, span = {1, 1, 3}, tokens = {1, 2}},
			{kind = .Name, parent = 3, span = {1, 3, 4}, tokens = {2, 3}},
			{kind = .Argument_List, parent = 2, span = {1, 4, 6}, tokens = {3, 5}},
		}
		tree, tree_error := syntax.create_tree(f.snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {retained_builtin_test_destroy(&f); return}
		f.tree = tree
		universe, _ := artifact_scope(f.artifact, 0, .Universe)
		f.scope, _ = artifact_scope(f.artifact, universe, .Package)
		params, _ := artifact_scope(f.artifact, f.scope, .Block)
		results, _ := artifact_scope(f.artifact, f.scope, .Block)
		members, _ := artifact_scope(f.artifact, f.scope, .Block)
		testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
		integer, _ := retained_typed_basic(f.artifact, .Int)
		named, _ := artifact_reserve_named(f.artifact)
		pointer, _ := artifact_pointer(f.artifact, named)
		_ = retained_proc_add(f.artifact, params, results, false, "self", pointer, {})
		_ = retained_proc_add(f.artifact, params, results, false, "v", integer, {})
		_ = retained_proc_add(f.artifact, params, results, true, "", integer, {})
		parameter, lookup_error := lookup_name(f.artifact, params, "v")
		testing.expect_value(t, lookup_error, Error.None)
		if proven {
			testing.expect_value(t, retained_call_test_default(&f, parameter, integer), Error.None)
		} else {
			constant, constant_error := artifact_constant_integer(f.artifact, integer, "1")
			testing.expect_value(t, constant_error, Error.None)
			testing.expect_value(t, artifact_param_default(f.artifact, parameter, constant, "1"), Error.None)
		}
		procedure, _ := retained_proc_type(f.artifact, params, results, "contextless")
		_, _ = artifact_symbol(f.artifact, "m", members, .Variable, procedure, false, {})
		structure, _ := retained_struct_type(f.artifact, members)
		testing.expect_value(t, artifact_complete_named(f.artifact, named, structure), Error.None)
		_, binding_error := retained_universe_add((^Retained_Checker_Data)(f.checker), "p", .Variable, {mode = .Value, type = pointer})
		testing.expect_value(t, binding_error, Error.None)
		report: Uncovered_Report
		value, error := check_retained_expression(retained_builtin_test_input(&f), &report)
		if proven {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, value.mode, Addressing_Mode.Value)
			testing.expect_value(t, value.type, integer)
		} else {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		}
		retained_builtin_test_destroy(&f)
	}
}
