package driver

import "core:testing"

@(test)
basic_assert_value_requires_call :: proc(t: ^testing.T) {
	cases := [?]struct {text: string, offset: u64}{
		{"package main\nmain :: proc() { _ = #assert }\n", 34},
		{"package main\nmain :: proc() { _ = (#assert) }\n", 35},
		{"package main\nbad :: #assert\nmain :: proc() {}\n", 20},
		{"package main\nmain :: proc() { if #assert {} }\n", 33},
		{"package main\nf :: proc(a: bool = #assert) {}\nmain :: proc() {}\n", 33},
		{"package main\nmain :: proc() { _ = #assert && true }\n", 34},
		{"package main\nmain :: proc() { b := #assert; _ = b }\n", 35},
		{"package main\nmain :: proc() { _ = # assert }\n", 34},
	}
	for item in cases {
		c: check_case
		result, ok := check_source(t, &c, item.text)
		if !ok {continue}
		testing.expect_value(t, result.error, Check_Error.None)
		testing.expect_value(t, result.diagnostics, 1)
		if result.diagnostics == 1 {
			testing.expect_value(t, c.messages[0].message, "'#assert' must be used as a call")
			testing.expect_value(t, c.messages[0].primary.start, item.offset)
			testing.expect_value(t, c.messages[0].primary.end, item.offset + 1)
		}
	}
}

@(test)
basic_assert_call_is_not_bare_value :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() { #assert(true) }\n")
	if !ok {return}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}
