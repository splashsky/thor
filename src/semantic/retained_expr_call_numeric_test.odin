package semantic

import "../target"
import "core:testing"

// Reference: m3expr_call_float_complex.
@(test)
retained_call_numeric_widths_match :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	if !retained_builtin_test_make(t, &f, "f(x)", .Identifier) {retained_builtin_test_destroy(&f); return}
	defer retained_builtin_test_destroy(&f)
	for example in ([?]struct {source, destination: target.Basic_Kind, matches: bool}{
		{.F16, .Complex32, true}, {.F16, .Quaternion64, true},
		{.F32, .Complex64, true}, {.F32, .Quaternion128, true},
		{.F64, .Complex128, true}, {.F64, .Quaternion256, true},
		{.F64, .Complex64, false}, {.F32, .Complex128, false},
		{.I32, .Complex64, false}, {.F32, .F64, false},
	}) {
		source, source_error := retained_typed_basic(f.artifact, example.source)
		destination, destination_error := retained_typed_basic(f.artifact, example.destination)
		if !testing.expect_value(t, source_error, Error.None) || !testing.expect_value(t, destination_error, Error.None) {return}
		matches, error := retained_fixed_call_argument_matches(retained_builtin_test_input(&f), {mode = .Value, type = source}, destination, false)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, matches, example.matches)
	}
}
