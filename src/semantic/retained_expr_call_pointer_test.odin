package semantic

import "../syntax"
import "../source"
import "../target"
import "core:testing"

// Reference: m3expr_call_pointer_rawptr, m3expr_call_pointer_multipointer, m3expr_call_float_complex.
@(test)
retained_call_accepts_proven_conversions :: proc(t: ^testing.T) {
	for example in ([?]struct {named, variadic, c_vararg, multipointer, wrong, cross, reverse, wrapped, mismatch, numeric: bool}{
		{}, {named = true}, {variadic = true}, {c_vararg = true, variadic = true},
		{multipointer = true}, {wrong = true},
		{cross = true}, {cross = true, reverse = true}, {cross = true, named = true, wrapped = true},
		{cross = true, variadic = true}, {cross = true, mismatch = true},
		{numeric = true}, {numeric = true, named = true, wrapped = true},
		{numeric = true, variadic = true}, {numeric = true, mismatch = true},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, "f(x)", .Identifier) {retained_builtin_test_destroy(&f); return}
		if example.named {
			syntax.destroy_tree(&f.tree)
			source.destroy_snapshot(&f.snapshot)
			f.snapshot, _ = source.create_snapshot(1, "input", "f(n=x)", context.allocator)
			tokens := [?]syntax.Token{
				{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
				{kind = .Identifier, span = {1, 2, 3}}, {kind = .Assign, span = {1, 3, 4}},
				{kind = .Identifier, span = {1, 4, 5}}, {kind = .Close_Paren, span = {1, 5, 6}},
				{kind = .EOF, span = {1, 6, 6}},
			}
			nodes := [?]syntax.Node{
				{kind = .File, span = {1, 0, 6}, tokens = {0, 7}},
				{kind = .Call_Expression, parent = 1, span = {1, 0, 6}, tokens = {0, 6}},
				{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
				{kind = .Argument_List, parent = 2, span = {1, 1, 6}, tokens = {1, 6}},
				{kind = .Named_Argument, parent = 4, span = {1, 2, 5}, tokens = {2, 5}},
				{kind = .Identifier_Expression, parent = 5, span = {1, 2, 3}, tokens = {2, 3}},
				{kind = .Operator, parent = 5, span = {1, 3, 4}, tokens = {3, 4}},
				{kind = .Identifier_Expression, parent = 5, span = {1, 4, 5}, tokens = {4, 5}},
			}
			f.tree, _ = syntax.create_tree(f.snapshot, tokens[:], nodes[:], context.allocator)
		}
		universe, _ := artifact_scope(f.artifact, 0, .Universe)
		f.scope, _ = artifact_scope(f.artifact, universe, .Package)
		testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
		integer, _ := retained_typed_basic(f.artifact, .Int)
		rawptr, _ := retained_typed_basic(f.artifact, .Rawptr)
		pointer, _ := artifact_pointer(f.artifact, integer)
		if example.multipointer {pointer, _ = artifact_multi_pointer(f.artifact, integer)}
		if example.wrong {pointer = integer}
		params, _ := artifact_scope(f.artifact, f.scope, .Block)
		results, _ := artifact_scope(f.artifact, f.scope, .Block)
		parameter_type := rawptr
		if example.cross {
			if example.reverse {
				pointer, _ = artifact_multi_pointer(f.artifact, integer)
				parameter_type, _ = artifact_pointer(f.artifact, integer)
			} else {
				element := integer
				if example.mismatch {element, _ = retained_typed_basic(f.artifact, .Bool)}
				parameter_type, _ = artifact_multi_pointer(f.artifact, element)
			}
			if example.wrapped {parameter_type, _ = artifact_distinct(f.artifact, parameter_type)}
		}
		if example.numeric {
			pointer, _ = retained_typed_basic(f.artifact, .F64 if example.mismatch else .F32)
			parameter_type, _ = retained_typed_basic(f.artifact, .Complex64)
			if example.wrapped {
				pointer, _ = artifact_distinct(f.artifact, pointer)
				parameter_type, _ = artifact_distinct(f.artifact, parameter_type)
			}
		}
		if example.variadic {parameter_type, _ = artifact_slice(f.artifact, parameter_type)}
		_ = retained_proc_add(f.artifact, params, results, false, "n", parameter_type, {})
		procedure, _ := retained_proc_type(f.artifact, params, results, "cdecl" if example.c_vararg else "contextless", 0 if example.variadic else -1, example.c_vararg)
		data := (^Retained_Checker_Data)(f.checker)
		_, _ = retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = pointer})
		report: Uncovered_Report
		result, error := check_retained_expression(retained_builtin_test_input(&f), &report)
		if example.wrong || example.mismatch {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		} else {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, result.mode, Addressing_Mode.No_Value)
		}
		retained_builtin_test_destroy(&f)
	}
}
