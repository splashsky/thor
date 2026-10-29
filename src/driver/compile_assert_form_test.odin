package driver

import "core:testing"

@(test)
compile_assert_empty_and_named_forms_report :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string}{
		{"package main\nmain :: proc() { #assert() }\n", "'#assert' expects either 1 or 2 arguments, got 0"},
		{"package main\nmain :: proc() { x := #assert(); _ = x }\n", "'#assert' expects either 1 or 2 arguments, got 0"},
		{"package main\nf :: proc() { #assert() }\nmain :: proc() {}\n", "'#assert' expects either 1 or 2 arguments, got 0"},
		{"package main\nmain :: proc() { if false { #assert() } }\n", "'#assert' expects either 1 or 2 arguments, got 0"},
		{"package main\nmain :: proc() { #assert(condition = true) }\n", "'field = value' calling is not allowed on built-in procedures"},
		{"package main\nmain :: proc() { #assert(condition = missing) }\n", "'field = value' calling is not allowed on built-in procedures"},
		{"package main\nmain :: proc() { #assert(condition = 1 / 0) }\n", "'field = value' calling is not allowed on built-in procedures"},
		{"package main\nmain :: proc() { #assert(condition = #assert(false)) }\n", "'field = value' calling is not allowed on built-in procedures"},
		{"package main\nmain :: proc() { #assert(a = true, b = false) }\n", "'field = value' calling is not allowed on built-in procedures"},
	}
	for item in cases {
		c: check_case
		result, ok := check_source(t, &c, item.text)
		if !ok {continue}
		testing.expect_value(t, result.error, Check_Error.None)
		testing.expect_value(t, result.diagnostics, 1)
		if result.diagnostics == 1 {
			testing.expect_value(t, c.messages[0].message, item.message)
			testing.expect_value(t, len(c.messages[0].notes), 0)
		}
	}
}

@(test)
compile_assert_invalid_forms_after_return :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string}{
		{"package main\nmain :: proc() { return; #assert() }\n", "'#assert' expects either 1 or 2 arguments, got 0"},
		{"package main\nmain :: proc() { return; #assert(condition = true) }\n", "'field = value' calling is not allowed on built-in procedures"},
	}
	for item in cases {
		c: check_case
		result, ok := check_source(t, &c, item.text)
		if !ok {continue}
		testing.expect_value(t, result.error, Check_Error.None)
		testing.expect_value(t, result.diagnostics, 2)
		if result.diagnostics == 2 {
			testing.expect_value(t, c.messages[0].message, "Statements after this 'return' are never executed")
			testing.expect_value(t, c.messages[1].message, item.message)
		}
	}
}

@(test)
compile_assert_invalid_forms_skip_inactive_when :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() { when false { #assert(); #assert(a = true) } }\n")
	if !ok {return}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}
