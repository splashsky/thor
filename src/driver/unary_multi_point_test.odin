package driver

import "core:testing"

@(test)
unary_multi_point_neg :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nf :: proc() -> (int, int) { return 1, 2 }\nmain :: proc() {\n x := -f()\n _ = x\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 2)
	testing.expect_value(t, c.messages[1].message, "Operator '-' is not allowed with 'f()'")
	testing.expect_value(t, c.messages[1].primary.start, u64(78))
	testing.expect_value(t, c.messages[1].primary.end, c.messages[1].primary.start)
}

@(test)
unary_multi_point_pos :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nf :: proc() -> (int, int) { return 1, 2 }\nmain :: proc() {\n x := +f()\n _ = x\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 2)
	testing.expect_value(t, c.messages[1].message, "Operator '+' is not allowed with 'f()'")
	testing.expect_value(t, c.messages[1].primary.start, u64(78))
	testing.expect_value(t, c.messages[1].primary.end, c.messages[1].primary.start)
}

@(test)
unary_multi_point_not :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nf :: proc() -> (int, int) { return 1, 2 }\nmain :: proc() {\n x := !f()\n _ = x\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 2)
	testing.expect_value(t, c.messages[1].message, "Operator '!' is only allowed on boolean expressions")
	testing.expect_value(t, c.messages[1].primary.start, u64(78))
	testing.expect_value(t, c.messages[1].primary.end, c.messages[1].primary.start)
}

@(test)
unary_multi_point_complement :: proc(t: ^testing.T) {
	c: check_case
	r, ok := check_source(t, &c, "package main\nf :: proc() -> (int, int) { return 1, 2 }\nmain :: proc() {\n x := ~f()\n _ = x\n}\n")
	if !ok { return }
	testing.expect_value(t, r.diagnostics, 2)
	testing.expect_value(t, c.messages[1].message, "Operator '~' is only allowed with integers, booleans, or bit sets")
	testing.expect_value(t, c.messages[1].primary.start, u64(78))
	testing.expect_value(t, c.messages[1].primary.end, c.messages[1].primary.start)
}
