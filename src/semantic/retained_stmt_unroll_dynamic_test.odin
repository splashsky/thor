package semantic

import "core:testing"

// Reference: m3directive_unroll_dynamic and m3directive_unroll_dynamic_wrapped.
@(test)
retained_unroll_dynamic_values_require_explicit_amount :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_expand_test_make(t, &f) {return}
	element, _ := retained_typed_basic(f.artifact, .Int)
	dynamic_type, dynamic_error := retained_dynamic_array(f.artifact, element)
	fixed, fixed_error := retained_fixed_dynamic_array(f.artifact, element, 4)
	if !testing.expect_value(t, dynamic_error, Error.None) ||
	   !testing.expect_value(t, fixed_error, Error.None) {return}
	input := retained_builtin_test_input(&f)
	for type in ([?]Type_ID{dynamic_type, fixed}) {
		for mode in ([?]Addressing_Mode{.Value, .Variable}) {
			report: Uncovered_Report
			value, count, error := retained_unroll_iterable(input, &report, {mode = mode, type = type}, 3)
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, value, element)
			testing.expect_value(t, count, i64(3))
			_, _, missing := retained_unroll_iterable(input, &report, {mode = mode, type = type}, 0)
			testing.expect_value(t, missing, Error.Uncovered_Construct)
		}
	}
}
