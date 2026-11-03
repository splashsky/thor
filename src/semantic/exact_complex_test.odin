package semantic

import "core:testing"

@(private="package")
exact_test_components :: proc(kind: Exact_Kind, parts: [4]string) -> Exact_Value {
	result := Exact_Value{kind = kind}
	for i in 0..<4 {
		result.components[i] = {kind = .Integer, text = parts[i]}
	}
	return result
}

// Reference: m3exact_complex_arithmetic.
@(test)
exact_complex_and_quaternion_arithmetic :: proc(t: ^testing.T) {
	left := exact_test_components(.Complex, {"1", "2", "0", "0"})
	right := exact_test_components(.Complex, {"3", "4", "0", "0"})
	buffer: [512]u8
	product, error := exact_binary(.Mul, left, right, {}, buffer[:], context.allocator)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, product.kind, Exact_Kind.Complex)
	testing.expect_value(t, product.components[0].text, "-5")
	testing.expect_value(t, product.components[1].text, "10")
	quotient, quotient_error := exact_binary(.Div, left, right, {}, buffer[:], context.allocator)
	testing.expect_value(t, quotient_error, Error.None)
	testing.expect_value(t, quotient.components[0].text, "11/25")
	testing.expect_value(t, quotient.components[1].text, "2/25")

	quaternion := exact_test_components(.Quaternion, {"1", "2", "3", "4"})
	unit, unit_error := exact_binary(.Div, quaternion, quaternion, {}, buffer[:], context.allocator)
	testing.expect_value(t, unit_error, Error.None)
	equal, equal_error := exact_compare(.Equal, unit, exact_test_int("1"), context.allocator)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect_value(t, equal, true)
}

// Reference: m3exact_complex_arithmetic.
@(test)
exact_complex_zero_divisor_and_invalid_components :: proc(t: ^testing.T) {
	buffer: [512]u8
	for kind in ([?]Exact_Kind{.Complex, .Quaternion}) {
		one := exact_test_components(kind, {"0", "1", "0", "0"})
		zero := exact_test_components(kind, {"0", "0", "0", "0"})
		result, error := exact_binary(.Div, one, zero, {}, buffer[:], context.allocator)
		testing.expect_value(t, error, Error.None)
		equal, equal_error := exact_compare(.Equal, result, exact_test_int("0"), context.allocator)
		testing.expect_value(t, equal_error, Error.None)
		testing.expect_value(t, equal, true)
	}
	invalid := exact_test_components(.Complex, {"0", "0", "0", "0"})
	invalid.components[1] = {}
	two_i := exact_test_components(.Complex, {"0", "2", "0", "0"})
	result, error := exact_binary(.Mul, invalid, two_i, {}, buffer[:], context.allocator)
	testing.expect_value(t, error, Error.None)
	equal, equal_error := exact_compare(.Not_Equal, result, result, context.allocator)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect_value(t, equal, true)
}
