package driver

import "core:testing"

@(test)
return_zero_bool_suggests_false :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string}{
		{"package main\nf :: proc() -> bool { return 0 }\nmain :: proc() {}\n", "Cannot convert '0' to 'bool' from 'untyped integer', got 0 - Did you want 'false'?"},
		{"package main\nf :: proc() -> b32 { return 0.0 }\nmain :: proc() {}\n", "Cannot convert '0.0' to 'b32' from 'untyped float', got 0 - Did you want 'false'?"},
		{"package main\nFlag :: distinct bool\nf :: proc() -> Flag { return 0 }\nmain :: proc() {}\n", "Cannot convert '0' to 'Flag' from 'untyped integer', got 0 - Did you want 'false'?"},
		{"package main\nf :: proc() -> bool { return 1 }\nmain :: proc() {}\n", "Cannot convert '1' to 'bool' from 'untyped integer', got 1"},
	}
	for item in cases {
		c: check_case
		result, ok := check_source(t, &c, item.text)
		if !ok {continue}
		testing.expect_value(t, result.error, Check_Error.None)
		testing.expect(t, result.diagnostics == 1, item.text)
		if result.diagnostics == 1 {testing.expect_value(t, c.messages[0].message, item.message)}
	}
}

@(test)
return_zero_bool_multiple_results :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() -> (bool, bool) { return 0, 0 }\nmain :: proc() {}\n")
	if !ok {return}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	if result.diagnostics == 2 {
		message := "Cannot convert '0' to 'bool' from 'untyped integer', got 0 - Did you want 'false'?"
		testing.expect_value(t, c.messages[0].message, message)
		testing.expect_value(t, c.messages[1].message, message)
	}
}
