package driver

import "core:testing"

// Fixed-array element-wise arithmetic: same-shape `+ - * / %`
// and convertible untyped scalars conclude, bitwise operators
// take integer arrays, and typed outsiders mismatch in the
// generic binary style. Slices keep the numeric-only shape.

@(test)
array_add_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx: [3]int = {1, 2, 3}\ny: [3]int = {4, 5, 6}\nz := x + y\nw := x - y\nv := x * y\nu := x / y\nm := x % y\n_, _, _, _, _ = z, w, v, u, m\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
array_scalar_broadcast_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx: [3]int = {1, 2, 3}\ny := x + 1\nz := 2 * x\n_, _ = y, z\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
array_add_mismatch_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx: [3]int = {1, 2, 3}\ny: [2]int = {1, 2}\nz := x + y\n_ = z\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Mismatched types in binary expression 'x + y' : '[3]int' vs '[2]int'")
	testing.expect_value(t, c.messages[0].primary.start, u64(78))
	testing.expect_value(t, c.messages[0].primary.end, u64(78))
}

@(test)
array_typed_scalar_mismatch_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx: [3]int = {1, 2, 3}\ni: i32 = 1\ny := x + i\n_ = y\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Mismatched types in binary expression 'x + i' : '[3]int' vs 'i32'")
	testing.expect_value(t, c.messages[0].primary.start, u64(70))
	testing.expect_value(t, c.messages[0].primary.end, u64(70))
}

@(test)
array_bitwise_int_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx: [3]int = {1, 2, 3}\ny: [3]int = {4, 5, 6}\nz := x & y\nw := x & 1\n_, _ = z, w\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
array_bitwise_float_rejects :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx: [3]f32 = {1, 2, 3}\ny := x & [3]f32{1, 2, 3}\n_ = y\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Operator '&' is only allowed with integers, booleans, or bit sets")
}

@(test)
array_unary_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx: [3]int = {1, 2, 3}\ny := -x\nz := +x\nw := ~x\n_, _, _ = y, z, w\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
array_eq_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx: [3]int = {1, 2, 3}\nok := x == [3]int{1, 2, 3}\nsame := x == 2\n_, _ = ok, same\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
array_compound_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx: [3]int = {1, 2, 3}\ny: [3]int = {4, 5, 6}\nx += y\nx *= 2\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
array_compound_mismatch_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx: [3]int = {1, 2, 3}\ny: [2]int = {1, 2}\nx += y\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Mismatched types in binary expression 'x += y' : '[3]int' vs '[2]int'")
}

@(test)
array_slice_arithmetic_rejects :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx: []int = {1, 2, 3}\ny := x + x\n_ = y\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Operator '+' is only allowed with numeric expressions")
}
