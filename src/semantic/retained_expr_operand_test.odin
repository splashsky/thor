package semantic

import "core:testing"

// Reference: m3expr_zero_division_policy.
@(test)
retained_integer_division_policy_controls_exact_folding :: proc(t: ^testing.T) {
	for example in ([?]struct {mode: Integer_Division_By_Zero, quotient, remainder: string}{
		{.Zero, "0", "5"},
		{.Self, "5", "0"},
		{.All_Bits, "-1", "5"},
	}) {
		policy, policy_error := retained_integer_zero_policy(Check_Options{integer_division_by_zero = example.mode})
		if !testing.expect_value(t, policy_error, Error.None) {return}
		buffer: [32]u8
		for operation in ([?]Exact_Binary{.Div, .Rem, .Modulo}) {
			value, error := exact_binary(operation, exact_test_int("5"), exact_test_int("0"), {zero_policy = policy}, buffer[:], context.allocator)
			if !testing.expect_value(t, error, Error.None) {return}
			expected := example.quotient if operation == .Div else example.remainder
			testing.expect_value(t, value.components[0].text, expected)
		}
	}
	for mode in ([?]Integer_Division_By_Zero{.Unspecified, .Trap}) {
		policy, policy_error := retained_integer_zero_policy(Check_Options{integer_division_by_zero = mode})
		if !testing.expect_value(t, policy_error, Error.None) {return}
		buffer: [32]u8
		_, error := exact_binary(.Div, exact_test_int("5"), exact_test_int("0"), {zero_policy = policy}, buffer[:], context.allocator)
		testing.expect_value(t, error, Error.Division_By_Zero)
	}
}
