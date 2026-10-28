package driver

import "core:testing"

@(test)
bitwise_mixed_float_float :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\n a: f32\n b: f64\n _ = a & b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Mismatched types in binary expression 'a & b' : 'f32' vs 'f64'")
	testing.expect_value(t, c.messages[0].primary.start, u64(53))
	testing.expect_value(t, c.messages[0].primary.end, c.messages[0].primary.start)
}

@(test)
bitwise_mixed_float_int :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\n a: f32\n b: int\n _ = a | b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Mismatched types in binary expression 'a | b' : 'f32' vs 'int'")
	testing.expect_value(t, c.messages[0].primary.start, u64(53))
	testing.expect_value(t, c.messages[0].primary.end, c.messages[0].primary.start)
}

@(test)
bitwise_mixed_int_float :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\n a: int\n b: f64\n _ = a ~ b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Mismatched types in binary expression 'a ~ b' : 'int' vs 'f64'")
	testing.expect_value(t, c.messages[0].primary.start, u64(53))
	testing.expect_value(t, c.messages[0].primary.end, c.messages[0].primary.start)
}

@(test)
bitwise_mixed_float_int_and_not :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nmain :: proc() {\n a: f64\n b: int\n _ = a &~ b\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Mismatched types in binary expression 'a &~ b' : 'f64' vs 'int'")
	testing.expect_value(t, c.messages[0].primary.start, u64(53))
	testing.expect_value(t, c.messages[0].primary.end, c.messages[0].primary.start)
}
