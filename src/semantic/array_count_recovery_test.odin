package semantic

import "../diagnostic"
import "../source"
import "core:testing"

@(test)
recovery_array_counts_preserve_bounds_and_findings :: proc(t: ^testing.T) {
	messages: [2]diagnostic.Message
	labels: [2]diagnostic.Label
	text: [512]u8
	span := source.Span{1, 4, 6}
	for input, expected in ([?]string{"0", "268435455"}) {
		count, found, err := check_recovery_array_count(input, span, context.allocator, messages[:], labels[:], text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, found, 0)
		testing.expect_value(t, count, u64(0) if expected == 0 else u64(268435455))
	}
	for input in ([?]string{"-1", "-18446744073709551616"}) {
		_, found, err := check_recovery_array_count(input, span, context.allocator, messages[:], labels[:], text[:])
		testing.expect_value(t, err, Error.Negative_Count)
		testing.expect_value(t, found, 1)
		testing.expect_value(t, messages[0].primary, span)
	}
	_, found, err := check_recovery_array_count("268435456", span, context.allocator, messages[:], labels[:], text[:])
	testing.expect_value(t, err, Error.Overflow)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, messages[0].message, "Array count too large, 268435456")
	_, _, invalid := check_recovery_array_count("1/2", span, context.allocator, messages[:], labels[:], text[:])
	testing.expect_value(t, invalid, Error.Invalid_Value)
	_, _, exhausted := check_recovery_array_count("-1", span, context.allocator, messages[:0], labels[:], text[:])
	testing.expect_value(t, exhausted, Error.Exhausted)
}

@(test)
recovery_array_non_integer_names_runtime_values :: proc(t: ^testing.T) {
	messages: [2]diagnostic.Message
	labels: [2]diagnostic.Label
	text: [256]u8
	span := source.Span{1, 2, 3}
	count, err := check_recovery_array_non_integer("", span, messages[:], labels[:], text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, messages[0].message, "Array count must be a constant integer")
	count, err = check_recovery_array_non_integer("n + 1", span, messages[:], labels[:], text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, messages[0].message, "Array count must be a constant integer, got n + 1")
	_, exhausted := check_recovery_array_non_integer("n", span, messages[:0], labels[:], text[:])
	testing.expect_value(t, exhausted, Error.Exhausted)
}
