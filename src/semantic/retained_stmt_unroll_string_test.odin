package semantic

import "core:testing"

// Reference: m3directive_unroll_string16 and m3directive_unroll_string16_depth.
@(test)
retained_unroll_string16_uses_code_units :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_expand_test_make(t, &f) {return}
	data := (^Retained_Checker_Data)(f.checker)
	string_type, _ := retained_typed_basic(f.artifact, .String16)
	rune_type, _ := retained_typed_basic(f.artifact, .Rune)
	exact, exact_error := retained_store_exact(data, 0, {kind = .String16, string_value = "\x3d\xd8\x42\xde"})
	if !testing.expect_value(t, exact_error, Error.None) {return}
	input := retained_builtin_test_input(&f)
	report: Uncovered_Report
	operand := Retained_Operand{mode = .Constant, type = string_type, exact = exact}
	value, count, error := retained_unroll_iterable(input, &report, operand, 0)
	testing.expect_value(t, error, Error.None)
	equal, equal_error := types_equal(f.artifact, value, rune_type)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
	testing.expect_value(t, count, i64(2))
	_, _, explicit := retained_unroll_iterable(input, &report, operand, 2)
	testing.expect_value(t, explicit, Error.Uncovered_Construct)
}
