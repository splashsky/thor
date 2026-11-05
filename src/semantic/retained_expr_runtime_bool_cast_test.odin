package semantic

import "../target"
import "core:testing"

// Reference: m3numeric_boolean_cast and m3numeric_boolean_cast_wrapped.
@(test)
retained_casts_runtime_untyped_boolean_to_integer :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	if !retained_builtin_test_make(t, &f, "f(x)", .Identifier) {retained_builtin_test_destroy(&f); return}
	defer retained_builtin_test_destroy(&f)
	from, _ := retained_untyped_basic(f.artifact, .Bool)
	input := retained_builtin_test_input(&f)
	report: Uncovered_Report
	for kind in ([?]target.Basic_Kind{.I32, .I128, .U128}) {
		to, _ := retained_typed_basic(f.artifact, kind)
		converted, error := retained_cast_value(input, &report, {mode = .Value, type = from}, to, false)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, converted.mode, Addressing_Mode.Value)
		testing.expect_value(t, converted.type, to)
	}
}
