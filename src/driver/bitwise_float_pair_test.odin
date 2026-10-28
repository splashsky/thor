package driver

import "core:testing"

@(test)
bitwise_float_pair_and :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\n a, b: f32\n _ = a & b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Operator '&' is only allowed with integers, booleans, or bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(48))
	testing.expect_value(t, c.messages[0].primary.end, c.messages[0].primary.start)
}

@(test)
bitwise_float_pair_or :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\n a, b: f64\n _ = a | b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Operator '|' is only allowed with integers, booleans, or bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(48))
	testing.expect_value(t, c.messages[0].primary.end, c.messages[0].primary.start)
}

@(test)
bitwise_float_pair_xor :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\n a, b: f32\n _ = a ~ b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Operator '~' is only allowed with integers, booleans, or bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(48))
	testing.expect_value(t, c.messages[0].primary.end, c.messages[0].primary.start)
}

@(test)
bitwise_float_pair_and_not :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\n a, b: f64\n _ = a &~ b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Operator '&~' is only allowed with integers and bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(48))
	testing.expect_value(t, c.messages[0].primary.end, c.messages[0].primary.start)
}
