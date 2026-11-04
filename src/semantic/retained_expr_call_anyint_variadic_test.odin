package semantic

import "../target"
import "core:testing"

// Reference: m3expr_anyint_variadic.
@(test)
retained_variadic_any_int_matches_only_proven_conversions :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, literal, different: bool}{
		{"f(x)", false, false}, {"f(1)", true, false}, {"f(x)", false, true},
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
		other, _ := retained_typed_basic(f.artifact, .I8)
		slice, _ := artifact_slice(f.artifact, integer)
		params, _ := artifact_scope(f.artifact, f.scope, .Block)
		results, _ := artifact_scope(f.artifact, f.scope, .Block)
		_ = retained_proc_add(f.artifact, params, results, false, "n", integer, {}, true)
		_ = retained_proc_add(f.artifact, params, results, false, "items", slice, {})
		procedure, _ := retained_proc_type(f.artifact, params, results, "contextless", 1)
		data := (^Retained_Checker_Data)(f.checker)
		_, _ = retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
		_, _ = retained_universe_add(data, "x", .Variable, {
			mode = .Variable, type = other if example.different else integer,
		})
		report: Uncovered_Report
		input := retained_builtin_test_input(&f)
		spelling := example.text
		input.number_reader = {user_data = &spelling, decode = retained_conditional_test_number}
		result, error := check_retained_expression(input, &report)
		if example.different {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		} else {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, result.mode, Addressing_Mode.No_Value)
		}
		retained_builtin_test_destroy(&f)
	}
}
