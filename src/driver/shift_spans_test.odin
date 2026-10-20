package driver

import "core:testing"

// Binary-shift failures locate at the offending operand: count
// failures at the shift amount, left-hand failures at the left
// side, matching `odin check -file -json-errors`.

@(test)
shift_negative_count_at_amount :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\ny := 1 << -1\n_ = y\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Shift amount '-1' cannot be negative")
	testing.expect_value(t, c.messages[0].primary.start, u64(40))
	testing.expect_value(t, c.messages[0].primary.end, u64(42))
}

@(test)
shift_unsigned_count_at_amount :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx := -1\ny := 1 << x\n_ = y\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Shift amount 'x' must be an unsigned integer")
	testing.expect_value(t, c.messages[0].primary.start, u64(48))
	testing.expect_value(t, c.messages[0].primary.end, u64(49))
}

@(test)
shift_range_count_at_amount :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\ny := 1 << 2000\n_ = y\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Shift amount '2000' must be <= 1024")
	testing.expect_value(t, c.messages[0].primary.start, u64(40))
	testing.expect_value(t, c.messages[0].primary.end, u64(44))
}

@(test)
shift_string_side_at_side :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\ny := \"a\" << 1\n_ = y\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value '\"a\"' to 'untyped integer' from 'untyped string'")
	testing.expect_value(t, c.messages[0].primary.start, u64(35))
	testing.expect_value(t, c.messages[0].primary.end, u64(38))
}
