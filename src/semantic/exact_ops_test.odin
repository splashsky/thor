package semantic

import "core:testing"

@(private="package")
exact_test_int :: proc(text: string) -> Exact_Value {
	return Exact_Value{kind = .Integer, components = {Exact_Scalar{kind = .Integer, text = text}, {}, {}, {}}}
}

// Reference: m3exact_arithmetic and m3exact_bit_patterns.
@(test)
exact_integer_operations :: proc(t: ^testing.T) {
	for item in ([?]struct {op: Exact_Binary, a, b, want: string}{
		{.Add, "123456789012345678901234567890", "10", "123456789012345678901234567900"},
		{.Div, "-17", "5", "-3"},
		{.Rem, "-17", "5", "-2"},
		{.Modulo, "-17", "5", "3"},
		{.Shr, "-8", "1", "-4"},
		{.And_Not, "240", "51", "192"},
		{.Xor, "240", "51", "195"},
	}) {
		buffer: [256]u8
		value, error := exact_binary(item.op, exact_test_int(item.a), exact_test_int(item.b), {}, buffer[:], context.allocator)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.kind, Exact_Kind.Integer)
		testing.expect_value(t, value.components[0].text, item.want)
	}
	buffer: [64]u8
	value, error := exact_unary(.Complement, exact_test_int("1"), {size_bytes = 1}, buffer[:], context.allocator)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.components[0].text, "254")
	value, error = exact_unary(.Complement, exact_test_int("1"), {size_bytes = 1, signed = true}, buffer[:], context.allocator)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.components[0].text, "-2")
}

// Reference: m3exact_division_zero_trap, m3exact_division_zero_zero,
// m3exact_division_zero_self, m3exact_division_zero_all_bits,
// m3exact_shift_limit, and shift_negative_count.
@(test)
exact_integer_zero_and_shift_policies :: proc(t: ^testing.T) {
	buffer: [64]u8
	a, zero := exact_test_int("15"), exact_test_int("0")
	_, error := exact_binary(.Div, a, zero, {}, buffer[:], context.allocator)
	testing.expect_value(t, error, Error.Division_By_Zero)
	for item in ([?]struct {policy: Exact_Zero_Policy, div, rem: string}{
		{.Zero, "0", "15"},
		{.Self, "15", "0"},
		{.All_Bits, "-1", "15"},
	}) {
		div, div_error := exact_binary(.Div, a, zero, {zero_policy = item.policy}, buffer[:], context.allocator)
		testing.expect_value(t, div_error, Error.None)
		testing.expect_value(t, div.components[0].text, item.div)
		rem, rem_error := exact_binary(.Modulo, a, zero, {zero_policy = item.policy}, buffer[:], context.allocator)
		testing.expect_value(t, rem_error, Error.None)
		testing.expect_value(t, rem.components[0].text, item.rem)
	}
	_, error = exact_binary(.Shl, a, exact_test_int("1025"), {}, buffer[:], context.allocator)
	testing.expect_value(t, error, Error.Overflow)
	_, error = exact_binary(.Shr, a, exact_test_int("-1"), {}, buffer[:], context.allocator)
	testing.expect_value(t, error, Error.Negative_Shift)
}

// Reference: m3exact_arithmetic.
@(test)
exact_rational_boolean_and_string_operations :: proc(t: ^testing.T) {
	left := Exact_Value{kind = .Rational, components = {Exact_Scalar{kind = .Rational, text = "1/10"}, {}, {}, {}}}
	right := Exact_Value{kind = .Rational, components = {Exact_Scalar{kind = .Rational, text = "1/5"}, {}, {}, {}}}
	buffer: [128]u8
	sum, error := exact_binary(.Add, left, right, {}, buffer[:], context.allocator)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, sum.kind, Exact_Kind.Rational)
	testing.expect_value(t, sum.components[0].text, "3/10")
	boolean, boolean_error := exact_binary(.Logical_And, {kind = .Bool, boolean = true}, {kind = .Bool}, {}, nil, context.allocator)
	testing.expect_value(t, boolean_error, Error.None)
	testing.expect_value(t, boolean.boolean, false)
	text, text_error := exact_binary(.Add, {kind = .String, string_value = "a"}, {kind = .String, string_value = "b"}, {}, buffer[:], context.allocator)
	testing.expect_value(t, text_error, Error.None)
	testing.expect_value(t, text.string_value, "ab")
}

// Reference: m3exact_rational_precision.
@(test)
exact_rational_results_follow_precision_boundary :: proc(t: ^testing.T) {
	scratch := context.allocator
	denominator := make([]u8, 19733, scratch)
	defer delete(denominator, scratch)
	denominator[0], denominator[1], denominator[2] = '1', '/', '1'
	for i in 3..<len(denominator) {denominator[i] = '0'}
	value := Exact_Value{kind = .Rational, components = {Exact_Scalar{kind = .Rational, text = string(denominator)}, {}, {}, {}}}
	one := Exact_Value{kind = .Rational, components = {Exact_Scalar{kind = .Rational, text = "1"}, {}, {}, {}}}
	out := make([]u8, 19800, scratch)
	defer delete(out, scratch)
	result, error := exact_binary(.Mul, value, one, {}, out, scratch)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, result.kind, Exact_Kind.Float)
	testing.expect_value(t, result.components[0].float, f64(0))
	value.components[0].text = string(denominator[:19730])
	result, error = exact_binary(.Mul, value, one, {}, out, scratch)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, result.kind, Exact_Kind.Rational)
}
