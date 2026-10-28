package driver

import "core:testing"

@(test)
bitwise_nominal_distinct_int :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nA :: distinct int\nmain :: proc() {\na,b:A\n_ = a & b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
bitwise_nominal_distinct_float :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nA :: distinct f32\nmain :: proc() {\na,b:A\n_ = a & b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Operator '&' is only allowed with integers, booleans, or bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(60))
}

@(test)
bitwise_nominal_distinct_bool :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nA :: distinct bool\nmain :: proc() {\na,b:A\n_ = a & b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
bitwise_nominal_distinct_str :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nA :: distinct string\nmain :: proc() {\na,b:A\n_ = a & b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Operator '&' is only allowed with integers, booleans, or bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(63))
}

@(test)
bitwise_nominal_distinct_int_base :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nA :: distinct int\nmain :: proc() {\na:A\nb:int\n_ = a & b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Mismatched types in binary expression 'a & b' : 'A' vs 'int'")
	testing.expect_value(t, c.messages[0].primary.start, u64(64))
}

@(test)
bitwise_nominal_enum_literal :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nE :: enum {A,B}\nmain :: proc() {\n\n_ = E.A & E.B\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
bitwise_nominal_distinct_float_literal :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nA :: distinct f32\nmain :: proc() {\na:A\n_ = a & 1\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Operator '&' is only allowed with integers, booleans, or bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(58))
}

@(test)
bitwise_nominal_cstring_same :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\n\nmain :: proc() {\na,b:cstring\n_ = a & b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Operator '&' is only allowed with integers, booleans, or bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(49))
}

@(test)
bitwise_nominal_union_same :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nU :: union {int, bool}\nmain :: proc() {\na,b:U\n_ = a & b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Operator '&' is only allowed with integers, booleans, or bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(65))
}

@(test)
bitwise_nominal_int_untyped :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nA :: distinct int\nmain :: proc() {\na:A\n_ = a & 1\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
bitwise_nominal_bool_untyped :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nA :: distinct bool\nmain :: proc() {\na:A\n_ = a & true\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
bitwise_nominal_bool_andnot :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nA :: distinct bool\nmain :: proc() {\na:A\n_ = a &~ true\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Operator '&~' is only allowed with integers and bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(59))
}

@(test)
bitwise_nominal_set_untyped :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nA :: distinct bit_set[0..=3]\nmain :: proc() {\na:A\n_ = a & 1\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value '1' to 'A' from 'untyped integer'")
	testing.expect_value(t, c.messages[0].primary.start, u64(71))
}

@(test)
bitwise_nominal_enum_same :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nA :: distinct enum {A,B}\nmain :: proc() {\na:A\n_ = a & a\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
bitwise_nominal_int_result :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nA :: distinct int\nmain :: proc() {\na:A\nb := a & a\nc: A = b\n_ = c\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
bitwise_nominal_distinct_fold :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nA :: distinct int\nmain :: proc() {\nx: A: 7\nb :: x & 1.0\n#assert(b == 1)\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 0)
}

@(test)
bitwise_nominal_negative_fold :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\nx: i32: -2\nb :: x & 1.0\n#assert(b == 0)\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 0)
}
