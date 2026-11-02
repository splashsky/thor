package semantic

import "core:mem"
import "core:testing"

import "../diagnostic"

@(test)
constant_modulo_uses_floored_divisor_sign_and_rejects_nonconstants :: proc(t: ^testing.T) {
	artifact, error := create_artifact(context.allocator)
	if !testing.expect_value(t, error, Error.None) {return}
	defer destroy_artifact(&artifact)
	cases := [?]struct {a, b, result: string}{
		{"7", "3", "1"},
		{"-7", "3", "2"},
		{"7", "-3", "-2"},
		{"-7", "-3", "-1"},
	}
	for item in cases {
		a, _ := artifact_constant_integer(artifact, 0, item.a)
		b, _ := artifact_constant_integer(artifact, 0, item.b)
		messages: [4]diagnostic.Message
		labels: [4]diagnostic.Label
		text: [512]u8
		result, handled, count, err := check_constant_modulo(artifact, {constant = a}, {constant = b}, {1, 2, 3}, context.allocator, messages[:], labels[:], text[:])
		testing.expect(t, handled)
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, count, 0)
		value, value_error := constant_text(artifact, result.constant)
		testing.expect_value(t, value_error, Error.None)
		testing.expect_value(t, value, item.result)
	}
	zero, _ := artifact_constant_integer(artifact, 0, "0")
	one, _ := artifact_constant_integer(artifact, 0, "1")
	messages: [4]diagnostic.Message
	labels: [4]diagnostic.Label
	text: [512]u8
	_, handled, count, zero_error := check_constant_modulo(artifact, {constant = one}, {constant = zero}, {1, 9, 10}, context.allocator, messages[:], labels[:], text[:])
	testing.expect(t, handled)
	testing.expect_value(t, zero_error, Error.None)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, messages[0].message, "Division by zero through '%%' not allowed")
	testing.expect_value(t, messages[0].primary.start, u64(9))
	testing.expect(t, reported_zero_divisor(messages[:count]))
	_, buffer_handled, _, buffer_error := check_constant_modulo(artifact, {constant = one}, {constant = zero}, {1, 9, 10}, context.allocator, nil, nil, nil)
	testing.expect(t, buffer_handled)
	testing.expect_value(t, buffer_error, Error.Exhausted)
	_, alloc_handled, _, alloc_error := check_constant_modulo(artifact, {constant = one}, {constant = one}, {1, 9, 10}, mem.nil_allocator(), messages[:], labels[:], text[:])
	testing.expect(t, alloc_handled)
	testing.expect_value(t, alloc_error, Error.Allocation_Failed)
	_, invalid_handled, _, invalid_allocator := check_constant_modulo(artifact, {constant = one}, {constant = one}, {1, 9, 10}, mem.Allocator{}, messages[:], labels[:], text[:])
	testing.expect(t, invalid_handled)
	testing.expect_value(t, invalid_allocator, Error.Invalid_Allocator)
	typed, _ := artifact_integer(artifact, true, 32)
	_, typed_handled, _, typed_error := check_constant_modulo(artifact, {type = typed, constant = one}, {constant = one}, {1, 9, 10}, context.allocator, messages[:], labels[:], text[:])
	testing.expect(t, !typed_handled)
	testing.expect_value(t, typed_error, Error.None)
}
